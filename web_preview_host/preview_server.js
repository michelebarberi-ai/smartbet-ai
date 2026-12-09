'use strict';
// Local W03 preview only. Never expose this HTTP listener directly to Internet.
// No proxy, database, provider credentials or production endpoints are used.
const http = require('node:http');
const fs = require('node:fs/promises');
const path = require('node:path');
const crypto = require('node:crypto');
const {createCalendarCache,syntheticCalendar}=require('./calendar_cache');
const {createLocalOwnerMfa,tokenFromCookie,ownerCookie}=require('./owner_mfa_local');

const mime = {
  '.html':'text/html; charset=utf-8','.js':'text/javascript; charset=utf-8',
  '.json':'application/json; charset=utf-8','.css':'text/css; charset=utf-8',
  '.wasm':'application/wasm','.png':'image/png','.svg':'image/svg+xml',
  '.ico':'image/x-icon','.woff2':'font/woff2','.ttf':'font/ttf','.otf':'font/otf',
  '.bin':'application/octet-stream','.webp':'image/webp',
};
const digest = value => crypto.createHash('sha256').update(value).digest();
function createPreviewServer({root,password,adminPassword,ownerMfaConfig,enableDemoCalendar=false,clock=Date.now}){
  if(typeof password !== 'string' || password.length < 32 || password.length > 256)
    throw new Error('Set a random local preview password of at least 32 characters');
  const expected=digest('preview:'+password);
  // W12: optional loopback-only administrator sandbox. No production identity.
  if(adminPassword!==undefined&&(typeof adminPassword!=='string'||
    adminPassword.length<32||adminPassword.length>256||adminPassword===password))
    throw new Error('Use a distinct random local administrator password');
  if(ownerMfaConfig!==undefined&&adminPassword!==undefined)
    throw new Error('Password-only administrator sandbox cannot coexist with local MFA');
  const ownerMfa=createLocalOwnerMfa(ownerMfaConfig,clock);
  const adminExpected=adminPassword===undefined?null:digest(adminPassword);
  const sessions=new Map();
  const ttl=15*60*1000;
  let adminFailures=0,adminWindow=clock();
  const sessionId=req=>{
    const matches=(req.headers.cookie||'').split(';').map(x=>x.trim())
      .filter(x=>x.startsWith('preview_admin='));
    if(matches.length!==1)return null;
    const token=matches[0].slice('preview_admin='.length);
    return /^[a-f0-9]{64}$/.test(token)?digest(token).toString('hex'):null;
  };
  const cookie=(token,age)=>'preview_admin='+token+'; Path=/_preview/admin; HttpOnly; SameSite=Strict; Max-Age='+age;
  const readCalendar=enableDemoCalendar===true?createCalendarCache({load:syntheticCalendar,clock}):null;
  const base=path.resolve(root);
  let failures=0, windowStart=clock();
  return http.createServer(async(req,res)=>{
    res.setHeader('Cache-Control','no-store');
    res.setHeader('X-Content-Type-Options','nosniff');
    res.setHeader('X-Frame-Options','DENY');
    res.setHeader('Referrer-Policy','no-referrer');
    res.setHeader('X-Robots-Tag','noindex, nofollow');
    res.setHeader('Cross-Origin-Resource-Policy','same-origin');
    res.setHeader('Content-Security-Policy',"default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; style-src 'self' 'unsafe-inline'; font-src 'self' data:; img-src 'self' data: blob:; connect-src 'self'; worker-src 'self' blob:; frame-ancestors 'none'; base-uri 'self'; object-src 'none'; form-action 'none'");
    const send=(status,body)=>{
      res.statusCode=status;
      res.setHeader('Content-Type','text/plain; charset=utf-8');
      res.end(req.method==='HEAD'?undefined:body);
    };
    if(clock()-windowStart>=60000){failures=0;windowStart=clock();}
    const auth=req.headers.authorization;
    let valid=false;
    if(typeof auth==='string' && auth.length<=512 && auth.startsWith('Basic ')){
      const raw=Buffer.from(auth.slice(6),'base64').toString('utf8');
      valid=crypto.timingSafeEqual(digest(raw),expected);
    }
    if(!valid){
      if(failures>=20){res.setHeader('Retry-After','60');return send(429,'Local preview rate limit');}
      failures++;
      res.setHeader('WWW-Authenticate','Basic realm="GoalVdLine local preview", charset="UTF-8"');
      return send(401,'Private preview');
    }
    // W21: reserve the whole decoded preview namespace before static serving.
    const rawPath=(req.url||'/').split('?')[0];
    let decodedPath;
    try{decodedPath=decodeURIComponent(rawPath);}catch(_){return send(400,'Invalid path');}
    if(decodedPath.startsWith('/_preview')&&decodedPath!==rawPath)
      return send(400,'Invalid preview route');
    if(req.socket.localAddress!=='127.0.0.1'||req.socket.remoteAddress!=='127.0.0.1')
      return send(403,'Local preview only');
    if(rawPath.startsWith('/_preview/calendar')){
      if(!readCalendar)return send(404,'Calendar sandbox disabled');
      if(rawPath!=='/_preview/calendar')return send(404,'Not found');
      if(req.method!=='GET'){res.setHeader('Allow','GET');return send(405,'Method not allowed');}
      if(req.socket.localAddress!=='127.0.0.1'||req.headers.host!=='127.0.0.1:'+req.socket.localPort||
        req.headers['sec-fetch-site']==='cross-site')return send(403,'Invalid local request');
      try{
        const query=new URL(req.url,'http://127.0.0.1').searchParams;
        if([...query.keys()].length!==1||!query.has('date'))return send(400,'Date required');
        const date=query.get('date');
        const result=await readCalendar(date);
        res.setHeader('Content-Type','application/json; charset=utf-8');
        res.end(JSON.stringify({version:1,source:'synthetic-demo',date,timezone:'Europe/Rome',
          cache:result.cache,fixtures:result.rows}));
      }catch(error){
        if(error.code==='INVALID_DATE')return send(400,'Invalid date');
        res.setHeader('Retry-After','60');
        return send(503,'Local calendar unavailable');
      }
      return;
    }
    if(rawPath.startsWith('/_preview/owner')){
      if(!ownerMfa)return send(404,'Local MFA sandbox disabled');
      const host='127.0.0.1:'+req.socket.localPort;
      if(req.socket.localAddress!=='127.0.0.1'||req.headers.host!==host||
        req.headers['sec-fetch-site']==='cross-site')return send(403,'Invalid local request');
      const token=tokenFromCookie(req);
      if(rawPath==='/_preview/owner/status'&&req.method==='GET'){
        return ownerMfa.verifySession(token)
          ?send(200,'Local MFA diagnostic only; no owner role granted')
          :send(403,'Local MFA session required');
      }
      if(req.method!=='POST')return send(405,'Method not allowed');
      if(req.headers.origin!=='http://'+host||req.headers['x-preview-intent']!=='owner-mfa')
        return send(403,'Invalid local request origin');
      if(rawPath==='/_preview/owner/logout'){
        ownerMfa.revoke(token);
        res.setHeader('Set-Cookie',ownerCookie('',0));
        return send(200,'Local MFA session ended');
      }
      if(rawPath!=='/_preview/owner/login')return send(404,'Not found');
      if(req.headers['content-type']!=='application/json')return send(415,'JSON required');
      try{
        let body='',size=0;
        for await(const chunk of req){
          size+=chunk.length;
          if(size>1024)return send(413,'Request too large');
          body+=chunk.toString('utf8');
        }
        const data=JSON.parse(body);
        if(!data||typeof data!=='object'||Array.isArray(data)||
          Object.keys(data).sort().join(',')!=='code,password'||
          typeof data.password!=='string'||data.password.length>256||
          typeof data.code!=='string'||!/^\d{6}$/.test(data.code))
          return send(400,'Invalid MFA request');
        const result=ownerMfa.authenticate(data.password,data.code);
        if(result.status!==200){
          if(result.status===429)res.setHeader('Retry-After','900');
          return send(result.status,'Local MFA authentication unavailable or denied');
        }
        ownerMfa.revoke(token);
        res.setHeader('Set-Cookie',ownerCookie(result.token,result.expiresInSeconds));
        return send(200,'Local MFA session created');
      }catch(_){return send(400,'Invalid MFA request');}
    }
    if(rawPath.startsWith('/_preview/admin')){
      // Reserve namespace: never serve these paths from the static bundle.
      if(!adminExpected)return send(404,'Administrator sandbox disabled');
      const now=clock();
      for(const [id,expires] of sessions){if(expires<=now)sessions.delete(id);}
      const id=sessionId(req);
      const authorized=id!==null&&sessions.has(id);
      if(rawPath==='/_preview/admin/status'&&req.method==='GET'){
        if(!authorized)return send(403,'Administrator session required');
        return send(200,'Local administrator sandbox; no production access');
      }
      if(req.method!=='POST')return send(405,'Method not allowed');
      // Exact local origin, explicit intent and existing Basic gate.
      // No forwarded host/origin is trusted. HTTP is for loopback only.
      const origin='http://127.0.0.1:'+req.socket.localPort;
      if(req.socket.localAddress!=='127.0.0.1'||req.headers.host!=='127.0.0.1:'+req.socket.localPort||
        req.headers.origin!==origin||req.headers['x-preview-intent']!=='admin')
        return send(403,'Invalid local request origin');
      if(rawPath==='/_preview/admin/logout'){
        if(id!==null)sessions.delete(id);
        res.setHeader('Set-Cookie',cookie('',0));
        return send(200,'Session ended');
      }
      if(rawPath!=='/_preview/admin/login')return send(404,'Not found');
      if(now-adminWindow>=60000){adminFailures=0;adminWindow=now;}
      if(adminFailures>=5){res.setHeader('Retry-After','60');return send(429,'Local administrator rate limit');}
      if(req.headers['content-type']!=='application/json')return send(415,'JSON required');
      // Reserve an attempt before reading the body, also bounding concurrent attempts.
      adminFailures++;
      try{
        let body='',size=0;
        for await(const chunk of req){
          size+=chunk.length;
          if(size>1024){return send(413,'Request too large');}
          body+=chunk.toString('utf8');
        }
        const data=JSON.parse(body);
        if(!data||typeof data.password!=='string'||data.password.length>256||
          !crypto.timingSafeEqual(digest(data.password),adminExpected))
          return send(403,'Administrator authentication failed');
        if(id!==null)sessions.delete(id);
        if(sessions.size>=32)return send(503,'Local session capacity reached');
        const token=crypto.randomBytes(32).toString('hex');
        sessions.set(digest(token).toString('hex'),clock()+ttl);
        res.setHeader('Set-Cookie',cookie(token,ttl/1000));
        return send(200,'Local administrator session created');
      }catch(_){return send(400,'Invalid request');}
    }
    if(decodedPath.startsWith('/_preview'))return send(404,'Not found');
    if(req.method!=='GET'&&req.method!=='HEAD'){
      res.setHeader('Allow','GET, HEAD');return send(405,'Method not allowed');
    }
    try{
      const raw=(req.url||'/').split('?')[0];
      const route=decodeURIComponent(raw);
      if(!route.startsWith('/')||route.includes('\\')||route.includes('\0')||
         route.split('/').some(s=>s==='..'||s==='.'||s.startsWith('.')))
        return send(400,'Invalid path');
      const target=path.resolve(base,'.'+(route==='/'?'/index.html':route));
      if(!target.startsWith(base+path.sep))return send(400,'Invalid path');
      const realBase=await fs.realpath(base);
      const realTarget=await fs.realpath(target);
      if(!realTarget.startsWith(realBase+path.sep))return send(404,'Not found');
      const stat=await fs.stat(realTarget);
      if(!stat.isFile())return send(404,'Not found');
      res.setHeader('Content-Type',mime[path.extname(realTarget)]||'application/octet-stream');
      res.setHeader('Content-Length',stat.size);
      res.statusCode=200;
      if(req.method==='HEAD')return res.end();
      res.end(await fs.readFile(realTarget));
    }catch(_){send(404,'Not found');}
  });
}
module.exports={createPreviewServer};
if(require.main===module){
  const root=process.env.PREVIEW_ROOT;
  if(!root)throw new Error('Set PREVIEW_ROOT to the isolated build/web directory');
  const port=Number(process.env.PORT||8080);
  const ownerMfaConfig=process.env.PREVIEW_OWNER_MFA==='true'?{
    passwordHash:process.env.PREVIEW_OWNER_PASSWORD_SCRYPT,
    totpSecret:process.env.PREVIEW_OWNER_TOTP_SECRET_BASE32
  }:undefined;
  createPreviewServer({root,password:process.env.PREVIEW_PASSWORD,adminPassword:process.env.PREVIEW_ADMIN_PASSWORD,
    ownerMfaConfig,enableDemoCalendar:process.env.PREVIEW_DEMO_CALENDAR==='true'}).listen(port,'127.0.0.1',
    ()=>console.log('Local preview listening on loopback only'));
}
