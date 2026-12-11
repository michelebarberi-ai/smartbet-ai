'use strict';
// W34A: execute the compiled isolated release in actual headless Chrome.
// No browser package installation, external test site, or network provider.
// CDP uses Chrome's private local pipe; credentials never appear in arguments.
const test=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs/promises');
const os=require('node:os');
const path=require('node:path');
const crypto=require('node:crypto');
const {spawn}=require('node:child_process');
const {createPreviewServer}=require('./preview_server');

function connect(child){
  let seq=0,buffer='',closed=false;
  const pending=new Map(),listeners=new Set();
  function fail(){
    closed=true;
    for(const p of pending.values()){clearTimeout(p.timer);p.reject(Error('Chrome CDP closed'));}
    pending.clear();
  }
  child.once('error',fail);child.once('exit',fail);
  child.stdio[3].on('error',fail);child.stdio[4].on('error',fail);
  child.stdio[4].setEncoding('utf8');
  child.stdio[4].on('data',chunk=>{
    buffer+=chunk;
    for(let i;(i=buffer.indexOf('\0'))>=0;){
      const raw=buffer.slice(0,i);buffer=buffer.slice(i+1);
      if(!raw)continue;
      let m;try{m=JSON.parse(raw);}catch(_){fail();return;}
      if(m.id!==undefined){
        const p=pending.get(m.id);if(!p)continue;
        pending.delete(m.id);clearTimeout(p.timer);
        if(m.error)p.reject(Error('CDP '+p.method+' failed: '+m.error.message));
        else p.resolve(m.result);
      }else for(const listen of listeners)listen(m);
    }
  });
  function send(method,params={},sessionId){
    if(closed)return Promise.reject(Error('Chrome CDP unavailable'));
    const id=++seq;
    return new Promise((resolve,reject)=>{
      const timer=setTimeout(()=>{pending.delete(id);reject(Error('CDP timeout: '+method));},15000);
      pending.set(id,{resolve,reject,timer,method});
      child.stdio[3].write(JSON.stringify({id,method,params,...(sessionId?{sessionId}:{})})+'\0');
    });
  }
  return {send,listen:fn=>{listeners.add(fn);return ()=>listeners.delete(fn);}};
}
async function until(check,label){
  const deadline=Date.now()+45000;
  while(Date.now()<deadline){
    const value=await check();
    if(value)return value;
    await new Promise(resolve=>setTimeout(resolve,250));
  }
  throw Error('Timed out: '+label);
}
test('W34A compiled protected release starts in Chrome at two viewport sizes', {timeout:140000},async t=>{
  const root=process.env.PREVIEW_SMOKE_ROOT,chrome=process.env.CHROME_EXECUTABLE;
  assert.ok(root&&path.isAbsolute(root),'Set absolute PREVIEW_SMOKE_ROOT');
  assert.ok(chrome&&path.isAbsolute(chrome),'Set absolute CHROME_EXECUTABLE');
  const profile=await fs.mkdtemp(path.join(os.tmpdir(),'goalvdline-chrome-'));
  const password=crypto.randomBytes(32).toString('hex');
  const server=createPreviewServer({root,password});
  await new Promise((resolve,reject)=>{server.once('error',reject);server.listen(0,'127.0.0.1',resolve);});
  const base='http://127.0.0.1:'+server.address().port;
  const child=spawn(chrome,['--headless=new','--no-sandbox','--disable-dev-shm-usage',
    '--disable-background-networking','--disable-component-update','--disable-sync',
    '--disable-extensions','--disable-default-apps','--no-first-run','--no-default-browser-check',
    '--no-proxy-server','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader',
    '--remote-debugging-pipe','--user-data-dir='+profile,'about:blank'],
    {stdio:['ignore','ignore','ignore','pipe','pipe']});
  const cdp=connect(child);
  t.after(async()=>{
    if(child.exitCode===null&&child.signalCode===null){
      const exited=new Promise(resolve=>child.once('exit',resolve));
      child.kill('SIGKILL');await exited;
    }
    server.closeAllConnections();await new Promise(resolve=>server.close(resolve));
    await fs.rm(profile,{recursive:true,force:true,maxRetries:3});
  });
  const errors=[],external=[],authFailures=[],responses=new Map();
  const {targetId}=await cdp.send('Target.createTarget',{url:'about:blank'});
  const {sessionId}=await cdp.send('Target.attachToTarget',{targetId,flatten:true});
  const send=(m,p)=>cdp.send(m,p,sessionId);
  let challenges=0;
  cdp.listen(m=>{
    if(m.sessionId!==sessionId)return;
    const p=m.params||{};
    const guard=promise=>promise.catch(e=>errors.push(e.message));
    if(m.method==='Fetch.requestPaused'){
      const url=p.request.url;
      if(url===base||url.startsWith(base+'/')||url.startsWith('data:')||url.startsWith('blob:'+base+'/')||url==='about:blank'){
        guard(send('Fetch.continueRequest',{requestId:p.requestId}));
      }else{
        external.push(url.split('?')[0]);
        guard(send('Fetch.failRequest',{requestId:p.requestId,errorReason:'BlockedByClient'}));
      }
    }else if(m.method==='Fetch.authRequired'){
      const challenge=p.authChallenge||{};
      if(challenge.source==='Server'&&challenge.origin===base&&challenge.scheme.toLowerCase()==='basic'&&challenges<8){
        challenges++;
        guard(send('Fetch.continueWithAuth',{requestId:p.requestId,authChallengeResponse:{
          response:'ProvideCredentials',username:'preview',password}}));
      }else{
        authFailures.push('Unexpected or repeated authentication challenge');
        guard(send('Fetch.continueWithAuth',{requestId:p.requestId,authChallengeResponse:{response:'CancelAuth'}}));
      }
    }else if(m.method==='Runtime.exceptionThrown'){
      errors.push(p.exceptionDetails?.text||'Unhandled browser exception');
    }else if(m.method==='Network.responseReceived'){
      responses.set(p.response.url,p.response.status);
    }
  });
  await send('Page.enable');await send('Runtime.enable');await send('Network.enable');
  await send('Accessibility.enable');
  await send('Fetch.enable',{handleAuthRequests:true,patterns:[{urlPattern:'*',requestStage:'Request'}]});
  assert.equal((await fetch(base)).status,401,'Anonymous document is protected');
  for(const [width,height] of [[1280,900],[390,844]]){
    await send('Emulation.setDeviceMetricsOverride',{width,height,deviceScaleFactor:1,mobile:false});
    const nav=await send('Page.navigate',{url:base+'/'});
    assert.ok(!nav.errorText,nav.errorText);
    await until(async()=>{
      if(errors.length||authFailures.length||external.length)
        throw Error('Browser startup failure: '+JSON.stringify({errors,authFailures,external}));
      const {nodes}=await send('Accessibility.getFullAXTree');
      const labels=nodes.filter(n=>!n.ignored).map(n=>n.name?.value||'').join(' ');
      return labels.includes('GoalVdLine Web')&&labels.includes('Tutte le sezioni')&&
        labels.includes('Prototipo senza collegamento ai dati reali');
    },'rendered Flutter dashboard at '+width);
    const {result}=await send('Runtime.evaluate',{expression:'({width:innerWidth,height:innerHeight,title:document.title})',returnByValue:true});
    assert.equal(result.value.width,width);
    assert.equal(result.value.height,height);
    assert.match(result.value.title,/GoalVdLine Web/);
    assert.equal(responses.get(base+'/'),200);
    assert.equal(responses.get(base+'/main.dart.js'),200);
    console.log('W34A rendered dashboard '+width+'x'+height+' through protected local release');
  }
  assert.ok(challenges>=1,'Browser used local Basic challenge');
  assert.deepEqual(errors,[]);
  assert.deepEqual(authFailures,[]);
  assert.deepEqual(external,[]);
});
