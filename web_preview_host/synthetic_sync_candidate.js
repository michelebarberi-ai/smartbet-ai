'use strict';
// W33A: isolated synthetic protocol, not an HTTP endpoint or production login.
// Actual authentication uses only the supplied local MFA instances.
// Revocation is rechecked before storage mutation, not atomically with fsync.
const crypto=require('node:crypto');
const {createSyntheticArchiveStore,checkedRows}=require('./synthetic_archive_store');
const scopes=['demo-account-a','demo-account-b'];
const digest=token=>crypto.createHash('sha256').update(token).digest('hex');
async function createSyntheticSyncCandidate({directory,auths,clock=Date.now}){
  if(!Array.isArray(auths)||auths.length!==2||auths[0]===auths[1]||
      auths.some(a=>!a||a.enabled!==true||a.recoveryEnabled!==false||
        typeof a.verifySession!=='function'))throw Error('INVALID_AUTH');
  const issuers=[...auths];
  const stores=await Promise.all(scopes.map(account=>createSyntheticArchiveStore({directory,account})));
  const plans=new Map();
  function now(){
    const t=clock();
    if(!Number.isSafeInteger(t)||t<0||t>Number.MAX_SAFE_INTEGER-60000)throw Error('DENIED');
    return t;
  }
  function scope(token){
    now();
    if(typeof token!=='string'||!/^[A-Za-z0-9_-]{43}$/.test(token))throw Error('DENIED');
    const matches=issuers.map((a,i)=>a.verifySession(token)===true?i:-1).filter(i=>i>=0);
    if(matches.length!==1)throw Error('DENIED');
    return matches[0];
  }
  function authorize(i,token){
    if(scope(token)!==i)throw Error('DENIED');
    return true;
  }
  function prune(t){for(const [id,p] of plans)if(t>=p.expires||t<p.issued)plans.delete(id);}
  return {
    async read(token){
      const i=scope(token);
      const state=await stores[i].read();
      authorize(i,token);
      return state;
    },
    async prepare(token,{rows,consent}={}){
      const i=scope(token);
      if(consent!==true)throw Error('DENIED');
      const incoming=checkedRows(rows);
      const state=await stores[i].read();
      authorize(i,token);
      const t=now();prune(t);
      if(plans.size>=32)throw Error('BUSY');
      const byId=new Map(state.rows.map(r=>[r.id,r]));
      let added=0,unchanged=0,conflicts=0;
      for(const row of incoming){
        const old=byId.get(row.id);
        if(!old)added++;
        else if(old.id===row.id&&old.title===row.title&&old.revision===row.revision&&old.deleted===row.deleted)unchanged++;
        else conflicts++;
      }
      if(state.rows.length+added>100)throw Error('INVALID_ROWS');
      const id=crypto.randomBytes(32).toString('base64url');
      plans.set(id,{i,session:digest(token),rows:incoming,generation:state.generation,issued:t,expires:t+60000});
      return {id,generation:state.generation,added,unchanged,conflicts,expiresInSeconds:60};
    },
    async apply(token,{id,confirmed}={}){
      const i=scope(token),t=now();prune(t);
      const p=plans.get(id);
      if(confirmed!==true||!p||p.i!==i||p.session!==digest(token))throw Error('DENIED');
      // Consume before any await. A failed operation requires a new plan.
      plans.delete(id);
      const result=await stores[i].importRows({incomingAccount:scopes[i],rows:p.rows,
        expectedGeneration:p.generation,consent:true,confirmed:true,
        authorize:()=>authorize(i,token)});
      authorize(i,token);
      return result;
    },
  };
}
module.exports={createSyntheticSyncCandidate};
