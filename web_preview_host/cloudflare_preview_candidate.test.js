'use strict';
// W35A: inspect compiled assets and a disabled hosting candidate only.
// Does not create, upload or deploy a Worker, or contact any provider.
const test=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs/promises');
const path=require('node:path');
const crypto=require('node:crypto');
test('W35A static preview size and disabled hosting configuration',async()=>{
  const root=process.env.PREVIEW_SMOKE_ROOT;
  assert.ok(root&&path.isAbsolute(root));
  const folder=path.join(__dirname,'cloudflare_preview_candidate');
  const config=JSON.parse(await fs.readFile(path.join(folder,'wrangler.candidate.json'),'utf8'));
  assert.deepEqual(config,{
    name:'goalvdline-private-preview',compatibility_date:'2026-12-11',
    workers_dev:false,preview_urls:false,assets:{directory:'./reviewed-static-bundle'}
  });
  const headers=await fs.readFile(path.join(folder,'headers.candidate.txt'),'utf8');
  for(const required of ["Cache-Control: no-store","X-Robots-Tag: noindex, nofollow",
    "connect-src 'self'","X-Frame-Options: DENY","form-action 'none'"]){
    assert.ok(headers.includes(required));
  }
  const records=[];
  async function walk(directory){
    for(const entry of await fs.readdir(directory,{withFileTypes:true})){
      const file=path.join(directory,entry.name);
      const relative=path.relative(root,file).split(path.sep).join('/');
      assert.ok(!entry.isSymbolicLink(),'Unexpected symlink');
      assert.ok(!relative.startsWith('_preview/'),'Unexpected server namespace');
      if(entry.isDirectory())await walk(file);
      else{
        assert.ok(entry.isFile());
        assert.ok(!/^(?:\.env|.*\.csv$|.*\.pem$|.*\.mobileprovision$)/i.test(entry.name));
        const stat=await fs.stat(file);
        assert.ok(stat.size<=25*1024*1024,'Cloudflare individual asset limit: '+relative);
        const sha=crypto.createHash('sha256').update(await fs.readFile(file)).digest('hex');
        records.push({relative,size:stat.size,sha});
      }
    }
  }
  await walk(root);
  assert.ok(records.length>0&&records.length<20000,'Cloudflare Free file count, reserve one header file');
  for(const name of ['index.html','main.dart.js','flutter_bootstrap.js']){
    assert.ok(records.some(x=>x.relative===name&&x.size>0));
  }
  records.sort((a,b)=>a.relative.localeCompare(b.relative));
  const manifestSha=crypto.createHash('sha256').update(JSON.stringify(records)).digest('hex');
  console.log('W35A files='+records.length+', totalBytes='+records.reduce((a,x)=>a+x.size,0)+
    ', largestBytes='+Math.max(...records.map(x=>x.size))+', manifestSHA256='+manifestSha);
});
