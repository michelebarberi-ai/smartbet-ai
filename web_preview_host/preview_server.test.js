'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs/promises');
const os=require('node:os');
const path=require('node:path');
const {createPreviewServer}=require('./preview_server');
test('W03 fail closed, protect every static resource, no API or writes',async t=>{
  const dir=await fs.mkdtemp(path.join(os.tmpdir(),'goalvdline-preview-'));
  const root=path.join(dir,'web');
  await fs.mkdir(root);
  await fs.writeFile(path.join(root,'index.html'),'private mock preview');
  await fs.writeFile(path.join(root,'main.dart.js'),'preview only');
  await fs.writeFile(path.join(dir,'outside.txt'),'outside');
  await fs.symlink(path.join(dir,'outside.txt'),path.join(root,'outside.txt'));
  t.after(()=>fs.rm(dir,{recursive:true,force:true}));
  assert.throws(()=>createPreviewServer({root,password:'short'}));
  const password='local-test-only-not-a-real-password-1234';
  let now=0;
  const server=createPreviewServer({root,password,clock:()=>now});
  await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
  t.after(()=>new Promise(resolve=>server.close(resolve)));
  const base='http://127.0.0.1:'+server.address().port;
  const headers={Authorization:'Basic '+Buffer.from('preview:'+password).toString('base64')};
  assert.equal((await fetch(base+'/')).status,401);
  assert.equal((await fetch(base+'/main.dart.js')).status,401);
  const page=await fetch(base+'/',{headers});
  assert.equal(page.status,200);
  assert.equal(await page.text(),'private mock preview');
  assert.equal(page.headers.get('cache-control'),'no-store');
  assert.match(page.headers.get('content-security-policy'),/connect-src 'self'/);
  assert.equal((await fetch(base+'/main.dart.js',{headers})).status,200);
  assert.equal((await fetch(base+'/main.dart.js',{headers,method:'HEAD'})).status,200);
  assert.equal((await fetch(base+'/outside.txt',{headers})).status,404);
  assert.notEqual((await fetch(base+'/%2e%2e%2foutside.txt',{headers})).status,200);
  assert.equal((await fetch(base+'/football/fixtures',{headers})).status,404);
  assert.equal((await fetch(base+'/_preview/admin/status',{headers})).status,404);
  assert.equal((await fetch(base+'/',{headers,method:'POST'})).status,405);
  for(let i=0;i<18;i++)assert.equal((await fetch(base+'/')).status,401);
  assert.equal((await fetch(base+'/')).status,429);
  now=61000;
  assert.equal((await fetch(base+'/')).status,401);
});


test('W12 optional local administrator gate, session rotation, expiry and logout',async t=>{
  const dir=await fs.mkdtemp(path.join(os.tmpdir(),'goalvdline-admin-'));
  await fs.writeFile(path.join(dir,'index.html'),'private demo');
  t.after(()=>fs.rm(dir,{recursive:true,force:true}));
  const password='local-test-only-not-a-real-password-1234';
  const adminPassword='local-admin-test-only-not-real-password-4567';
  assert.throws(()=>createPreviewServer({root:dir,password,adminPassword:password}));
  let now=0;
  const server=createPreviewServer({root:dir,password,adminPassword,clock:()=>now});
  await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
  t.after(()=>new Promise(resolve=>server.close(resolve)));
  const base='http://127.0.0.1:'+server.address().port;
  const auth={Authorization:'Basic '+Buffer.from('preview:'+password).toString('base64')};
  const postHeaders={...auth,Origin:base,'X-Preview-Intent':'admin','Content-Type':'application/json'};
  const route=base+'/_preview/admin';
  const status=cookie=>fetch(route+'/status',{headers:{...auth,...(cookie?{Cookie:cookie}:{})}});
  const login=(secret,headers=postHeaders)=>fetch(route+'/login',{method:'POST',headers,body:JSON.stringify({password:secret})});
  assert.equal((await fetch(route+'/status')).status,401);
  assert.equal((await status()).status,403);
  assert.equal((await login(adminPassword,{...postHeaders,Origin:'https://example.invalid'})).status,403);
  assert.equal((await login(password)).status,403);
  const first=await login(adminPassword);
  assert.equal(first.status,200);
  const setCookie=first.headers.get('set-cookie');
  assert.match(setCookie,/HttpOnly/);
  assert.match(setCookie,/SameSite=Strict/);
  const cookie=setCookie.split(';')[0];
  assert.equal((await status(cookie)).status,200);
  assert.equal((await status(cookie+'; '+cookie)).status,403);
  const second=await login(adminPassword,{...postHeaders,Cookie:cookie});
  assert.equal(second.status,200);
  const rotated=second.headers.get('set-cookie').split(';')[0];
  assert.notEqual(rotated,cookie);
  assert.equal((await status(cookie)).status,403);
  assert.equal((await status(rotated)).status,200);
  assert.equal((await fetch(route+'/logout',{method:'POST',headers:{...postHeaders,Cookie:rotated}})).status,200);
  assert.equal((await status(rotated)).status,403);
  const third=await login(adminPassword);
  const expiring=third.headers.get('set-cookie').split(';')[0];
  assert.equal((await login('wrong')).status,403);
  assert.equal((await login(adminPassword)).status,429);
  now=15*60*1000;
  assert.equal((await status(expiring)).status,403);
  assert.equal((await login(adminPassword)).status,200);
  assert.equal((await fetch(base+'/',{headers:auth})).status,200);
});


const {normalizeCalendar,validDate}=require('./calendar_contract');
test('W15 B91-shaped calendar projection and Rome day boundaries',()=>{
  const make=(id,date)=>({fixture:{id,date,status:{short:'NS'}},
    teams:{home:{id:11,name:'Demo A',logo:'not included'},away:{id:12,name:'Demo B'}},
    league:{id:21,name:'Demo League',country:'Demo Country'},odds:'not included'});
  const first=make(101,'2026-12-09T23:30:00Z');
  const second=make(102,'2026-12-10T09:00:00+01:00');
  const day='2026-12-10';
  const normalized=normalizeCalendar({errors:[],response:[second,first],paging:{current:1,total:1}},day);
  assert.deepEqual(normalized.map(x=>x.id),[101,102]);
  assert.equal(normalized[0].kickoff,'2026-12-09T23:30:00.000Z');
  assert.equal(normalized[0].country,'Demo Country');
  assert.equal(normalized[0].odds,undefined);
  assert.equal(normalized[0].logo,undefined);
  assert.ok(Object.isFrozen(normalized)&&Object.isFrozen(normalized[0]));
  assert.deepEqual(normalizeCalendar({errors:{},response:[]},day),[]);
  assert.equal(validDate('2026-02-29'),false);
  assert.equal(validDate('2028-02-29'),true);
  assert.throws(()=>normalizeCalendar({response:[first]},'2026-12-09'),/outside/);
  assert.throws(()=>normalizeCalendar({response:[first,first]},day),/Duplicate/);
  assert.throws(()=>normalizeCalendar({errors:{quota:'test'},response:[]},day),/Provider error/);
  assert.throws(()=>normalizeCalendar({response:[],paging:{current:1,total:2}},day),/Incomplete/);
  assert.throws(()=>normalizeCalendar({response:[{...first,fixture:{...first.fixture,date:'2026-12-10T10:00:00'}}]},day),/kickoff/);
  assert.throws(()=>normalizeCalendar({response:Array(3001).fill(first)},day),/oversized/);
});


const {createCalendarCache,syntheticCalendar}=require('./calendar_cache');
test('W15B same-day requests share one load, expiry and error cooldown',async()=>{
  let now=Date.parse('2026-12-10T12:00:00Z'),calls=0,fail=false;
  const read=createCalendarCache({clock:()=>now,load:async date=>{
    calls++;
    if(fail)throw Error('offline test failure');
    return syntheticCalendar(date);
  }});
  const date='2026-12-10';
  const results=await Promise.all([read(date),read(date),read(date)]);
  assert.equal(calls,1);
  assert.deepEqual(results.map(r=>r.cache),['miss','shared','shared']);
  assert.equal((await read(date)).cache,'hit');
  await assert.rejects(read('2026-12-18'),/INVALID_DATE/);
  now+=300001;fail=true;
  await assert.rejects(read(date),/UNAVAILABLE/);
  assert.equal(calls,2);
  await assert.rejects(read(date),/PAUSED/);
  assert.equal(calls,2);
  now+=60001;fail=false;
  assert.equal((await read(date)).cache,'miss');
  assert.equal(calls,3);
});
test('W15B bounds distinct loads in one minute',async()=>{
  const read=createCalendarCache({clock:()=>Date.parse('2026-12-10T12:00:00Z'),load:syntheticCalendar});
  for(let i=10;i<16;i++)await read('2026-12-'+i);
  await assert.rejects(read('2026-12-16'),/PAUSED/);
  assert.equal((await read('2026-12-10')).cache,'hit');
});
test('W15B local authenticated demo route, no production transport',async t=>{
  const dir=await fs.mkdtemp(path.join(os.tmpdir(),'goalvdline-calendar-'));
  t.after(()=>fs.rm(dir,{recursive:true,force:true}));
  const password='local-test-only-not-a-real-password-1234';
  const server=createPreviewServer({root:dir,password,enableDemoCalendar:true,
    clock:()=>Date.parse('2026-12-10T12:00:00Z')});
  await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
  t.after(()=>new Promise(resolve=>server.close(resolve)));
  const base='http://127.0.0.1:'+server.address().port;
  const headers={Authorization:'Basic '+Buffer.from('preview:'+password).toString('base64')};
  const url=base+'/_preview/calendar?date=2026-12-10';
  assert.equal((await fetch(url)).status,401);
  assert.equal((await fetch(url,{headers,method:'POST'})).status,405);
  assert.equal((await fetch(url+'&date=2026-12-10',{headers})).status,400);
  assert.equal((await fetch(url+'&provider=live',{headers})).status,400);
  const first=await fetch(url,{headers});
  assert.equal(first.status,200);
  assert.equal(first.headers.get('cache-control'),'no-store');
  const data=await first.json();
  assert.equal(data.source,'synthetic-demo');
  assert.equal(data.cache,'miss');
  assert.equal(data.fixtures.length,1);
  assert.equal((await (await fetch(url,{headers})).json()).cache,'hit');
});


const {makeScryptHash,decodeBase32,totpForStep}=require('../backend/admin/owner_mfa_staging');
test('W19 original B91 MFA core: local gate, replay, revoke, expiry',async t=>{
  const dir=await fs.mkdtemp(path.join(os.tmpdir(),'goalvdline-owner-'));
  t.after(()=>fs.rm(dir,{recursive:true,force:true}));
  // Public synthetic test vectors only. Never use these as real credentials.
  const password='local-test-only-not-a-real-password-1234';
  const ownerPassword='fictional-owner-password-not-for-use';
  const totpSecret='GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ';
  const ownerMfaConfig={passwordHash:makeScryptHash(ownerPassword),totpSecret};
  const secret=decodeBase32(totpSecret);
  let now=Date.parse('2026-12-10T12:00:00Z');
  const code=()=>totpForStep(secret,Math.floor(now/30000));
  assert.throws(()=>createPreviewServer({root:dir,password,ownerMfaConfig:{}}));
  assert.throws(()=>createPreviewServer({root:dir,password,ownerMfaConfig,
    adminPassword:'different-local-test-password-not-real'}));
  const server=createPreviewServer({root:dir,password,ownerMfaConfig,clock:()=>now});
  await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
  t.after(()=>new Promise(resolve=>server.close(resolve)));
  const base='http://127.0.0.1:'+server.address().port;
  const headers={Authorization:'Basic '+Buffer.from('preview:'+password).toString('base64')};
  const postHeaders={...headers,Origin:base,'X-Preview-Intent':'owner-mfa','Content-Type':'application/json'};
  const route=base+'/_preview/owner';
  const status=cookie=>fetch(route+'/status',{headers:{...headers,...(cookie?{Cookie:cookie}:{})}});
  const login=(body,h=postHeaders)=>fetch(route+'/login',{method:'POST',headers:h,body:JSON.stringify(body)});
  assert.equal((await fetch(route+'/status')).status,401);
  assert.equal((await status()).status,403);
  assert.equal((await fetch(base+'/_preview/admin/status',{headers})).status,404);
  assert.equal((await login({password:ownerPassword})).status,400);
  assert.equal((await login({password:ownerPassword,code:code()},{...postHeaders,Origin:'https://example.invalid'})).status,403);
  assert.equal((await login({password:'incorrect',code:code()})).status,401);
  const first=await login({password:ownerPassword,code:code()});
  assert.equal(first.status,200);
  const cookieHeader=first.headers.get('set-cookie');
  assert.match(cookieHeader,/HttpOnly/);
  assert.match(cookieHeader,/SameSite=Strict/);
  const cookie=cookieHeader.split(';')[0];
  assert.equal((await status(cookie)).status,200);
  assert.equal((await status(cookie+'; '+cookie)).status,403);
  assert.equal((await login({password:ownerPassword,code:code()})).status,401);
  assert.equal((await fetch(route+'/logout',{method:'POST',headers:{...postHeaders,Cookie:cookie}})).status,200);
  assert.equal((await status(cookie)).status,403);
  now+=60000;
  const second=await login({password:ownerPassword,code:code()});
  assert.equal(second.status,200);
  const next=second.headers.get('set-cookie').split(';')[0];
  now+=900000;
  assert.equal((await status(next)).status,403);
  for(let i=0;i<4;i++)assert.equal((await login({password:'incorrect',code:code()})).status,401);
  assert.equal((await login({password:'incorrect',code:code()})).status,429);
  assert.equal((await login({password:ownerPassword,code:code()})).status,429);
});


const {createSyntheticArchiveStore}=require('./synthetic_archive_store');
test('W20 durable synthetic archive: restart, scope, CAS, conflicts and undo',async t=>{
  const dir=await fs.mkdtemp(path.join(os.tmpdir(),'goalvdline-archive-'));
  t.after(()=>fs.rm(dir,{recursive:true,force:true}));
  const account='demo-account-a';
  const open=(scope=account)=>createSyntheticArchiveStore({directory:dir,account:scope});
  const a=await open();
  const row=(id,revision=1,deleted=false)=>({id,title:'Fictional note',revision,deleted});
  const importInto=(target,rows,expectedGeneration,incomingAccount=account,consent=true)=>
    target.importRows({incomingAccount,rows,expectedGeneration,consent,confirmed:true});
  assert.equal((await a.read()).generation,0);
  await assert.rejects(importInto(a,[row('demo-a')],0,'demo-account-b'),/DENIED/);
  await assert.rejects(importInto(a,[row('demo-a')],0,account,false),/DENIED/);
  await assert.rejects(importInto(a,[row('real-a')],0),/INVALID_ROWS/);
  await assert.rejects(importInto(a,[row('demo-a'),row('demo-a')],0),/INVALID_ROWS/);
  assert.equal((await a.read()).rows.length,0);
  const first=await importInto(a,[row('demo-a'),row('demo-tombstone',2,true)],0);
  assert.equal(first.generation,1);
  const restarted=await open();
  assert.equal((await restarted.read()).rows.length,2);
  assert.deepEqual((await (await open('demo-account-b')).read()).rows,[]);
  await assert.rejects(importInto(restarted,[row('demo-c')],0),/STALE/);
  const result=await importInto(restarted,[row('demo-a',2),row('demo-tombstone'),row('demo-c')],1);
  assert.equal(result.added,1);
  assert.equal(result.conflicts.length,2);
  assert.equal(result.generation,2);
  assert.equal(result.rows.find(r=>r.id==='demo-tombstone').deleted,true);
  assert.equal(result.rows.find(r=>r.id==='demo-a').revision,1);
  const repeat=await importInto(restarted,[row('demo-c')],2);
  assert.equal(repeat.unchanged,1);
  assert.equal(repeat.generation,2);
  await assert.rejects(restarted.rollback({expectedGeneration:2,confirmed:false}),/DENIED/);
  const undone=await restarted.rollback({expectedGeneration:2,confirmed:true});
  assert.equal(undone.generation,3);
  assert.equal(undone.rows.length,2);
  assert.equal(undone.canRollback,false);
  await assert.rejects(restarted.rollback({expectedGeneration:3,confirmed:true}),/NO_BACKUP/);
  assert.equal((await (await open()).read()).generation,3);
  const concurrent=await Promise.allSettled([
    importInto(a,[row('demo-d')],3),
    importInto(restarted,[row('demo-e')],3)
  ]);
  assert.equal(concurrent.filter(x=>x.status==='fulfilled').length,1);
  assert.match(concurrent.find(x=>x.status==='rejected').reason.message,/BUSY|STALE/);
  assert.equal((await a.read()).rows.length,3);
  assert.equal((await fs.stat(path.join(dir,account+'.json'))).mode&0o077,0);
  await fs.writeFile(path.join(dir,account+'.json'),'corrupt');
  await assert.rejects(a.read());
  await assert.rejects(importInto(a,[row('demo-f')],4));
  assert.equal(await fs.readFile(path.join(dir,account+'.json'),'utf8'),'corrupt');
});


test('W21 reserved preview namespace never serves static lookalikes',async t=>{
  const dir=await fs.mkdtemp(path.join(os.tmpdir(),'goalvdline-reserved-'));
  t.after(()=>fs.rm(dir,{recursive:true,force:true}));
  await fs.mkdir(path.join(dir,'_preview','owner'),{recursive:true});
  await fs.writeFile(path.join(dir,'_preview','owner','status'),'must not serve');
  await fs.writeFile(path.join(dir,'_preview','other'),'must not serve');
  const password='local-test-only-not-a-real-password-1234';
  const server=createPreviewServer({root:dir,password});
  await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
  t.after(()=>new Promise(resolve=>server.close(resolve)));
  const base='http://127.0.0.1:'+server.address().port;
  const headers={Authorization:'Basic '+Buffer.from('preview:'+password).toString('base64')};
  for(const name of ['/_preview/owner/status','/%5fpreview/owner/status','/_preview/other','/_preview%2fother']){
    const r=await fetch(base+name,{headers});
    assert.ok([400,404].includes(r.status));
    assert.notEqual(await r.text(),'must not serve');
  }
});

async function quotaCalendarChecks(t){
  const dir=await fs.mkdtemp(path.join(os.tmpdir(),'goalvdline-quota-calendar-'));
  t.after(()=>fs.rm(dir,{recursive:true,force:true}));
  const password='local-test-only-not-a-real-password-1234';
  const start=Date.parse('2026-12-10T12:00:00Z');let now=start;
  const server=createPreviewServer({root:dir,password,enableDemoCalendar:true,clock:()=>now});
  await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
  t.after(()=>new Promise(resolve=>server.close(resolve)));
  const base='http://127.0.0.1:'+server.address().port+'/_preview/calendar?date=';
  const headers={Authorization:'Basic '+Buffer.from('preview:'+password).toString('base64')};
  const get=date=>fetch(base+date,{headers});
  const first=await get('2026-12-10');
  assert.equal(first.status,200);
  const data=await first.json();
  assert.equal(data.source,'synthetic-demo');
  assert.equal(data.cache,'miss');
  assert.equal(data.fixtures[0].home,'Squadra demo A');
  assert.equal((await get('2026-12-10&client=ios')).status,400);
  assert.equal((await get('2026-12-30')).status,400);
  now+=5*60000;
  assert.equal((await (await get('2026-12-10')).json()).cache,'hit');
  for(let i=11;i<=16;i++)assert.equal((await get('2026-12-'+i)).status,200);
  const blocked=await get('2026-12-17');
  assert.equal(blocked.status,503);
  assert.equal(blocked.headers.get('retry-after'),'60');
  assert.equal((await (await get('2026-12-10')).json()).cache,'hit');
  now+=60000;
  assert.equal((await get('2026-12-17')).status,200);
  now=start+15*60000;
  assert.equal((await (await get('2026-12-10')).json()).cache,'miss');
  now=Date.parse('2026-12-11T00:00:00Z');
  assert.equal((await get('2026-12-11')).status,503);
}
test('W23 protected synthetic quota calendar, bounded misses and stale snapshot',quotaCalendarChecks);


test('W27 test-only MFA and scoped archive composition; never grants a production role',async t=>{
  const dir=await fs.mkdtemp(path.join(os.tmpdir(),'goalvdline-scoped-auth-'));
  t.after(()=>fs.rm(dir,{recursive:true,force:true}));
  const {createLocalOwnerMfa}=require('./owner_mfa_local');
  let now=Date.parse('2026-12-10T12:00:00Z');
  const clock=()=>now;
  // Published fictional test vectors; not accounts or production secrets.
  const scopes=['demo-account-a','demo-account-b'];
  const passwords=['fictional-scope-a-password-only-test','fictional-scope-b-password-only-test'];
  const secrets=['GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ','JBSWY3DPEHPK3PXPJBSWY3DPEHPK3PXP'];
  const auths=passwords.map((password,i)=>createLocalOwnerMfa({
    passwordHash:makeScryptHash(password),totpSecret:secrets[i]},clock));
  const stores=await Promise.all(scopes.map(account=>createSyntheticArchiveStore({directory:dir,account})));
  const login=i=>auths[i].authenticate(passwords[i],totpForStep(decodeBase32(secrets[i]),Math.floor(now/30000)));
  // Composition lives ONLY inside this test. Fixed fixture scope is chosen by
  // the harness, not a requester; no new route or real account identity.
  const scoped=(i,token)=>{
    const verify=()=>{
      if(!auths[i].verifySession(token))throw Error('DENIED');
    };
    return {
      async read(){verify();return stores[i].read();},
      async importRows({incomingAccount,rows,expectedGeneration,consent,confirmed}){
        verify();
        return stores[i].importRows({incomingAccount,rows,expectedGeneration,consent,confirmed});
      },
      async undo({expectedGeneration,confirmed}){
        verify();return stores[i].rollback({expectedGeneration,confirmed});
      },
    };
  };
  const rows=[{id:'demo-scope-note',title:'Fictional note',revision:1,deleted:false}];
  const request={incomingAccount:scopes[0],rows,expectedGeneration:0,consent:true,confirmed:true};
  await assert.rejects(scoped(0,null).read(),/DENIED/);
  const a=login(0),b=login(1);
  assert.equal(a.status,200);assert.equal(b.status,200);
  assert.notEqual(a.token,b.token);
  const first=scoped(0,a.token),second=scoped(1,b.token);
  await assert.rejects(scoped(1,a.token).read(),/DENIED/);
  await assert.rejects(scoped(0,b.token).importRows(request),/DENIED/);
  await assert.rejects(first.importRows({...request,incomingAccount:scopes[1]}),/DENIED/);
  await assert.rejects(first.importRows({...request,consent:false}),/DENIED/);
  await assert.rejects(first.importRows({...request,confirmed:false}),/DENIED/);
  assert.equal((await first.read()).generation,0);
  assert.equal((await first.importRows(request)).generation,1);
  assert.deepEqual((await second.read()).rows,[]);
  await assert.rejects(first.importRows(request),/STALE/);
  auths[0].revoke(a.token);
  await assert.rejects(first.read(),/DENIED/);
  await assert.rejects(first.undo({expectedGeneration:1,confirmed:true}),/DENIED/);
  assert.equal((await stores[0].read()).generation,1);
  now+=60000;
  const renewed=login(0);
  assert.equal(renewed.status,200);
  const current=scoped(0,renewed.token);
  assert.equal((await current.read()).rows.length,1);
  await assert.rejects(current.undo({expectedGeneration:1,confirmed:false}),/DENIED/);
  assert.equal((await current.undo({expectedGeneration:1,confirmed:true})).generation,2);
  assert.deepEqual((await current.read()).rows,[]);
  now+=900000;
  await assert.rejects(current.importRows({...request,expectedGeneration:2}),/DENIED/);
  await assert.rejects(second.read(),/DENIED/);
  assert.equal((await stores[0].read()).generation,2);
  assert.equal((await stores[1].read()).generation,0);
});
