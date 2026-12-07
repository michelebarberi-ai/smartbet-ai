'use strict';
// Local W03 preview only. Never expose this HTTP listener directly to Internet.
// No proxy, database, provider credentials or production endpoints are used.
const http = require('node:http');
const fs = require('node:fs/promises');
const path = require('node:path');
const crypto = require('node:crypto');

const mime = {
  '.html':'text/html; charset=utf-8','.js':'text/javascript; charset=utf-8',
  '.json':'application/json; charset=utf-8','.css':'text/css; charset=utf-8',
  '.wasm':'application/wasm','.png':'image/png','.svg':'image/svg+xml',
  '.ico':'image/x-icon','.woff2':'font/woff2','.ttf':'font/ttf','.otf':'font/otf',
  '.bin':'application/octet-stream','.webp':'image/webp',
};
const digest = value => crypto.createHash('sha256').update(value).digest();
function createPreviewServer({root,password,clock=Date.now}){
  if(typeof password !== 'string' || password.length < 32 || password.length > 256)
    throw new Error('Set a random local preview password of at least 32 characters');
  const expected=digest('preview:'+password);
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
  createPreviewServer({root,password:process.env.PREVIEW_PASSWORD}).listen(port,'127.0.0.1',
    ()=>console.log('Local preview listening on loopback only'));
}
