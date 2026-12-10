'use strict';
// W21: smoke test the actual release bundle over loopback HTTP.
// Does not execute JavaScript in a browser or establish production readiness.
const test=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs/promises');
const path=require('node:path');
const crypto=require('node:crypto');
const {createPreviewServer}=require('./preview_server');

test('W21 isolated compiled bundle protected and served byte-for-byte',async t=>{
  const root=process.env.PREVIEW_SMOKE_ROOT;
  assert.ok(root&&path.isAbsolute(root),'Set absolute PREVIEW_SMOKE_ROOT');
  const password=crypto.randomBytes(32).toString('hex');
  const server=createPreviewServer({root,password});
  await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
  t.after(()=>new Promise(resolve=>server.close(resolve)));
  const base='http://127.0.0.1:'+server.address().port;
  const headers={Authorization:'Basic '+Buffer.from('preview:'+password).toString('base64')};
  const files=['index.html','flutter_bootstrap.js','main.dart.js','manifest.json'];
  for(const name of files){
    const expected=await fs.readFile(path.join(root,name));
    assert.ok(expected.length>0,name+' must not be empty');
    const uri=base+'/'+(name==='index.html'?'':name);
    assert.equal((await fetch(uri)).status,401,name+' must be protected');
    const r=await fetch(uri,{headers});
    assert.equal(r.status,200,name);
    assert.equal(r.headers.get('cache-control'),'no-store');
    assert.equal(r.headers.get('x-content-type-options'),'nosniff');
    assert.match(r.headers.get('x-robots-tag'),/noindex/);
    assert.match(r.headers.get('content-security-policy'),/connect-src 'self'/);
    const received=Buffer.from(await r.arrayBuffer());
    assert.equal(crypto.createHash('sha256').update(received).digest('hex'),
      crypto.createHash('sha256').update(expected).digest('hex'));
    assert.equal((await fetch(uri,{headers,method:'HEAD'})).status,200);
  }
  // W28 default-deny checks on the actual compiled bundle; no opt-in sandboxes.
  for(const endpoint of ['/_preview/owner/login','/_preview/admin/login','/_preview/archive/import','/_preview/sync','/_preview/engines']){
    const r=await fetch(base+endpoint,{method:'POST',headers:{...headers,
      Origin:base,'Content-Type':'application/json'},body:'{}'});
    assert.equal(r.status,404,endpoint);
    assert.equal(r.headers.get('set-cookie'),null);
    assert.equal(r.headers.get('cache-control'),'no-store');
    assert.equal(r.headers.get('x-frame-options'),'DENY');
    assert.equal(r.headers.get('referrer-policy'),'no-referrer');
    assert.equal(r.headers.get('cross-origin-resource-policy'),'same-origin');
  }
  const html=await fs.readFile(path.join(root,'index.html'),'utf8');
  assert.match(html,/GoalVdLine Web/);
  assert.match(html,/flutter_bootstrap\.js/);
  assert.match(html,/noindex,nofollow/);
  const manifest=JSON.parse(await fs.readFile(path.join(root,'manifest.json'),'utf8'));
  assert.ok(manifest.name.includes('GoalVdLine'));
  for(const url of ['/_preview/calendar?date=2026-12-10','/_preview/owner/status','/_preview/admin/status','/_preview/archive','/.env']){
    assert.ok([400,404].includes((await fetch(base+url,{headers})).status),url);
  }
  async function inspect(dir){
    for(const entry of await fs.readdir(dir,{withFileTypes:true})){
      assert.ok(!entry.isSymbolicLink(),'Unexpected symlink in bundle');
      const f=path.join(dir,entry.name);
      if(entry.isDirectory())await inspect(f);
      else{
        assert.ok(!/^(\.env|.*\.csv$|.*\.pem$|.*\.mobileprovision$)/i.test(entry.name),
          'Unexpected config, credential or research data file');
        if(/\.(js|json|html|txt)$/i.test(entry.name)){
          const data=await fs.readFile(f,'utf8');
          for(const marker of ['FOOTBALL_DATA_API_KEY=','ci-placeholder','smartbet-ai-y6gw.onrender.com','v3.football.api-sports.io','GOALVDLINE_OWNER_TOTP_SECRET_BASE32']){
            assert.ok(!data.includes(marker),'Unexpected production marker: '+marker);
          }
        }
      }
    }
  }
  await inspect(root);
});
