'use strict';
// W35B: only the existing, owner-approved synthetic preview Worker.
// Never modify Access policies, DNS, billing, other Workers or production.
const assert=require('node:assert/strict');
const fs=require('node:fs/promises');
const path=require('node:path');
const {spawnSync}=require('node:child_process');
const name='goalvdline-private-preview';
const base='https://goalvdline-private-preview.michele-barberi.workers.dev';
const loginHost='proud-wildflower-975e.cloudflareaccess.com';
const account=process.env.CLOUDFLARE_ACCOUNT_ID;
const token=process.env.CLOUDFLARE_API_TOKEN;
const apiRoot='https://api.cloudflare.com/client/v4';
const workerPath='/accounts/'+account+'/workers/scripts/'+name+'/subdomain';
function fail(message){throw Error(message);}
async function cf(endpoint,method='GET',body){
  const res=await fetch(apiRoot+endpoint,{method,redirect:'error',
    headers:{Authorization:'Bearer '+token,'Content-Type':'application/json'},
    ...(body===undefined?{}:{body:JSON.stringify(body)}),signal:AbortSignal.timeout(20000)});
  let payload;try{payload=await res.json();}catch(_){fail('Cloudflare returned non-JSON, status '+res.status);}
  if(!res.ok||payload.success!==true)fail('Cloudflare API refused '+method+' (HTTP '+res.status+')');
  return payload.result;
}
async function denyAnonymous(){
  for(const suffix of ['/','/index.html','/main.dart.js','/flutter_bootstrap.js','/assets/FontManifest.json','/_preview/archive/import']){
    const res=await fetch(base+suffix,{redirect:'manual',cache:'no-store',
      signal:AbortSignal.timeout(15000)});
    const loc=res.headers.get('location');
    let destination;try{destination=loc&&new URL(loc,base);}catch(_){}
    await res.body?.cancel();
    if(![302,303,307,308].includes(res.status)||!destination||
       destination.protocol!=='https:'||destination.hostname!==loginHost||
       !destination.pathname.startsWith('/cdn-cgi/access/login'))
      fail('Anonymous Access check failed for '+suffix+' (HTTP '+res.status+')');
  }
  console.log('Anonymous Access redirects verified on document, JS, asset and reserved route.');
}
async function main(){
  assert.match(account||'',/^[a-f0-9]{32}$/i,'Missing/invalid account ID');
  assert.ok(typeof token==='string'&&token.length>=20,'Missing deployment token');
  const root=process.env.PREVIEW_SMOKE_ROOT,tool=process.env.PREVIEW_WRANGLER;
  assert.ok(root&&path.isAbsolute(root)&&tool&&path.isAbsolute(tool));
  // Validate target before mutation. The exact account subdomain and existing
  // Worker must match the dashboard the owner approved.
  const sub=await cf('/accounts/'+account+'/workers/subdomain');
  assert.equal(sub.subdomain,'michele-barberi','Wrong Cloudflare account');
  const status=await cf(workerPath);
  assert.equal(status.enabled,true,'Existing Worker hostname must be enabled');
  await denyAnonymous();
  // Disable version preview URLs before uploading any substantive asset.
  // Existing Access application remains managed in the dashboard.
  let mutationStarted=false;
  try{
    mutationStarted=true;
    await cf(workerPath,'POST',{enabled:true,previews_enabled:false});
    const disabled=await cf(workerPath);
    assert.equal(disabled.enabled,true);
    assert.equal(disabled.previews_enabled,false,'Preview URLs not disabled');
    await denyAnonymous();
    const folder=path.join(process.env.RUNNER_TEMP,'goalvdline-private-deployment');
    await fs.mkdir(folder,{recursive:false});
    const bundle=path.join(folder,'bundle');
    await fs.cp(root,bundle,{recursive:true,errorOnExist:true,force:false});
    const headers=await fs.readFile(path.join(__dirname,'cloudflare_preview_candidate','headers.candidate.txt'),'utf8');
    await fs.writeFile(path.join(bundle,'_headers'),headers,{flag:'wx'});
    const config={name,account_id:account,compatibility_date:'2026-12-11',
      workers_dev:true,preview_urls:false,assets:{directory:'./bundle',not_found_handling:'none'}};
    await fs.writeFile(path.join(folder,'wrangler.json'),JSON.stringify(config),{flag:'wx'});
    // Official pinned Wrangler installed in a preceding step WITHOUT secrets.
    // Suppress raw CLI output to avoid accidental token/account disclosure.
    const result=spawnSync(tool,['deploy','--config',path.join(folder,'wrangler.json')],
      {cwd:folder,env:{...process.env,CI:'true',WRANGLER_SEND_METRICS:'false'},
        encoding:'utf8',timeout:420000,maxBuffer:4*1024*1024});
    if(result.error||result.status!==0)fail('Wrangler deployment failed (exit '+result.status+'); inspect dashboard or token permissions');
    const after=await cf(workerPath);
    assert.equal(after.enabled,true);assert.equal(after.previews_enabled,false);
    // Access is configured on the existing Worker identity, not in the bundle.
    // Repeat anonymous checks after the update. No authentication data logged.
    await denyAnonymous();
    console.log('W35B: private synthetic bundle deployed; anonymous checks passed; preview URLs disabled.');
  }catch(error){
    if(mutationStarted){
      try{
        await cf(workerPath,'POST',{enabled:false,previews_enabled:false});
        const disabled=await cf(workerPath);
        if(disabled.enabled!==false||disabled.previews_enabled!==false)fail('Disable not confirmed');
        console.error('Safety stop: workers.dev and preview URLs disabled.');
      }catch(_){console.error('URGENT: automatic hostname disable not confirmed; disable both in Cloudflare Domains immediately.');}
    }
    throw error;
  }
}
main().catch(e=>{console.error('W35B stopped: '+e.message);process.exitCode=1;});
