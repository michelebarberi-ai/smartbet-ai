'use strict';
// W20: durable synthetic archive experiment, no HTTP route or real identity.
// A caller must supply a private, pre-created, disposable local directory.
// No production paths, migration, credentials, or network transport.
const fs=require('node:fs/promises');
const path=require('node:path');
const crypto=require('node:crypto');
const scopes=new Set(['demo-account-a','demo-account-b']);
const maxRows=100;
function checkedRows(rows){
  if(!Array.isArray(rows)||rows.length>maxRows)throw Error('INVALID_ROWS');
  const ids=new Set();
  return rows.map(r=>{
    if(!r||typeof r!=='object'||Array.isArray(r)||
       Object.keys(r).sort().join(',')!=='deleted,id,revision,title'||
       typeof r.id!=='string'||!/^demo-[a-z0-9-]{1,60}$/.test(r.id)||
       ids.has(r.id)||!Number.isSafeInteger(r.revision)||r.revision<1||r.revision>1000000||
       typeof r.title!=='string'||!r.title.trim()||r.title.length>100||
       typeof r.deleted!=='boolean')throw Error('INVALID_ROWS');
    ids.add(r.id);
    return {id:r.id,title:r.title,revision:r.revision,deleted:r.deleted};
  });
}
function same(a,b){
  return a.id===b.id&&a.title===b.title&&a.revision===b.revision&&a.deleted===b.deleted;
}
function stateFor(account,s){
  if(!s||s.version!==1||s.account!==account||!Number.isSafeInteger(s.generation)||
    s.generation<0||s.generation>=Number.MAX_SAFE_INTEGER||
    !Object.hasOwn(s,'backup'))throw Error('INVALID_STATE');
  return {version:1,account,generation:s.generation,rows:checkedRows(s.rows),
    backup:s.backup===null?null:checkedRows(s.backup)};
}
async function createSyntheticArchiveStore({directory,account}){
  if(!scopes.has(account)||typeof directory!=='string'||!path.isAbsolute(directory))
    throw Error('INVALID_SCOPE');
  const base=await fs.realpath(directory);
  const stat=await fs.stat(base);
  if(!stat.isDirectory()||(stat.mode&0o077)!==0)throw Error('PRIVATE_DIRECTORY_REQUIRED');
  const file=path.join(base,account+'.json'),lock=file+'.lock';
  async function load(){
    let h;
    try{
      h=await fs.open(file,require('node:fs').constants.O_RDONLY|require('node:fs').constants.O_NOFOLLOW);
      const info=await h.stat();
      if(!info.isFile()||info.size>262144||(info.mode&0o077)!==0)throw Error('INVALID_STATE');
      return stateFor(account,JSON.parse(await h.readFile('utf8')));
    }catch(e){
      if(e.code==='ENOENT')return {version:1,account,generation:0,rows:[],backup:null};
      throw e;
    }finally{if(h)await h.close();}
  }
  async function persist(s){
    const checked=stateFor(account,s);
    const tmp=path.join(base,'.archive-'+crypto.randomBytes(16).toString('hex'));
    let h;
    try{
      h=await fs.open(tmp,'wx',0o600);
      await h.writeFile(JSON.stringify(checked),'utf8');
      await h.sync();await h.close();h=null;
      await fs.rename(tmp,file);
      // Flush the directory entry as well as file contents.
      const d=await fs.open(base,'r');
      try{await d.sync();}finally{await d.close();}
    }finally{
      if(h)await h.close();
      await fs.unlink(tmp).catch(e=>{if(e.code!=='ENOENT')throw e;});
    }
  }
  async function exclusive(operation){
    let h;
    try{h=await fs.open(lock,'wx',0o600);}
    catch(e){if(e.code==='EEXIST')throw Error('BUSY');throw e;}
    try{return await operation(await load());}
    finally{await h.close();await fs.unlink(lock);}
  }
  function publicState(s){return {account:s.account,generation:s.generation,
    rows:s.rows,canRollback:s.backup!==null};}
  return {
    async read(){return publicState(await load());},
    async importRows({incomingAccount,rows,expectedGeneration,consent,confirmed,authorize=()=>true}){
      if(incomingAccount!==account||consent!==true||confirmed!==true)throw Error('DENIED');
      const incoming=checkedRows(rows);
      return exclusive(async s=>{
        if(authorize()!==true)throw Error('DENIED');
        if(s.generation!==expectedGeneration)throw Error('STALE');
        const byId=new Map(s.rows.map(r=>[r.id,r]));
        let added=0,unchanged=0;const conflicts=[];
        for(const row of incoming){
          const old=byId.get(row.id);
          if(!old){byId.set(row.id,row);added++;}
          else if(same(old,row))unchanged++;
          else conflicts.push({id:row.id,localRevision:old.revision,incomingRevision:row.revision});
        }
        if(byId.size>maxRows)throw Error('INVALID_ROWS');
        if(added){
          const next={...s,generation:s.generation+1,rows:[...byId.values()],backup:s.rows};
          if(authorize()!==true)throw Error('DENIED');
          await persist(next);s=next;
        }
        return {...publicState(s),added,unchanged,conflicts};
      });
    },
    async rollback({expectedGeneration,confirmed}){
      if(confirmed!==true)throw Error('DENIED');
      return exclusive(async s=>{
        if(s.generation!==expectedGeneration)throw Error('STALE');
        if(s.backup===null)throw Error('NO_BACKUP');
        const next={...s,generation:s.generation+1,rows:s.backup,backup:null};
        await persist(next);return publicState(next);
      });
    }
  };
}
module.exports={createSyntheticArchiveStore,checkedRows};
