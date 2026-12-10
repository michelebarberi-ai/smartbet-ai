'use strict';
// W29D: isolated B65 proxy compatibility core, not a deployed backend.
// Legacy traffic is an UNVERIFIED consumer bucket, never proof of iOS identity.
// No HTTP listener, default upstream, credentials, database or production writes.
const {createFootballProviderGate}=require('./b65_football_provider_gate');
const {normalizeCalendar,validDate}=require('./calendar_contract');
const legacyPaths=new Set(['fixtures','fixtures/headtohead','fixtures/lineups',
 'fixtures/statistics','fixtures/events','injuries','teams','teams/statistics',
 'players/squads','leagues','odds/bets','odds/bookmakers','players']);
function ttl(path,query){
  if(path==='/fixtures'&&query.live)return 30000;
  if(['/fixtures/statistics','/fixtures/events'].includes(path))return 30000;
  if(['/fixtures/lineups','/odds'].includes(path))return 300000;
  if(path==='/injuries')return 1800000;
  if(['/fixtures/headtohead','/teams/statistics','/players'].includes(path))return 3600000;
  if(path==='/players/squads')return 21600000;
  if(['/teams','/leagues'].includes(path))return 86400000;
  return 900000;
}
function unavailable(code){return Object.assign(Error(code),{code,statusCode:503});}
function normalizeQuery(input){
  if(!input||typeof input!=='object'||Array.isArray(input))throw Error('INVALID_QUERY');
  const keys=Object.keys(input).sort();
  if(keys.length>24)throw Error('INVALID_QUERY');
  const query=Object.create(null);
  for(const key of keys){
    const value=input[key];
    if(!/^[a-zA-Z0-9_-]{1,48}$/.test(key)||key==='__proto__'||
      !['string','number'].includes(typeof value)||String(value).length>256)
      throw Error('INVALID_QUERY');
    if(String(value).trim())query[key]=String(value);
  }
  return Object.freeze(query);
}
function legacyRequest(route,input){
  const q=normalizeQuery(input);
  let path,query=q;
  if(route==='/football/fixtures'){
    if(!validDate(q.date))throw Error('INVALID_DATE');
    path='/fixtures';query=normalizeQuery({date:q.date,timezone:q.timezone||'Europe/Rome'});
  }else if(route==='/football/odds'){
    const fixture=Number(q.fixture);
    if(!Number.isSafeInteger(fixture)||fixture<=0)throw Error('INVALID_FIXTURE');
    path='/odds';query=normalizeQuery({fixture});
  }else if(typeof route==='string'&&route.startsWith('/football/api/')&&legacyPaths.has(route.slice(14))){
    path='/'+route.slice(14);
  }else throw Error('UNSUPPORTED_ROUTE');
  return {path,query};
}
function createProxyCompatibilityCandidate({enabled=false,clock=Date.now,reserve,finish,transport,
 authorizeWeb,checkRights}={}){
  if(enabled&&(typeof reserve!=='function'||typeof finish!=='function'||typeof transport!=='function'||
    typeof authorizeWeb!=='function'||typeof checkRights!=='function'))
    throw Error('INCOMPLETE_SERVER_BOUNDARY');
  const cache=new Map(),pending=new Map();
  const gate=createFootballProviderGate({now:clock,maxConcurrent:4,maxQueue:32,maxWaitMs:8000});
  async function request(client,path,query,check){
    if(enabled!==true)throw unavailable('CANDIDATE_DISABLED');
    if(await check()!==true)throw unavailable('ACCESS_DENIED');
    const key=path+'?'+new URLSearchParams(query).toString();
    const now=clock();
    for(const [k,v] of cache)if(v.until<=now)cache.delete(k);
    let result;
    if(cache.has(key))result={data:cache.get(key).data,cache:'HIT'};
    else if(pending.has(key))result={data:await pending.get(key),cache:'SHARED'};
    else{
      if(pending.size>=36)throw unavailable('CANDIDATE_BUSY');
      const work=gate.run(async()=>{
        if(await check()!==true)throw unavailable('ACCESS_DENIED');
        // Reserve INSIDE the gate, immediately before dispatch; all legacy
        // routes share this single hook. A failed attempt is not refunded.
        const id=await reserve(client);
        if(typeof id!=='string'||!id)throw unavailable('QUOTA_DENIED');
        let ok=false;
        try{
          if(await check()!==true)throw unavailable('ACCESS_DENIED');
          const payload=await transport({path,query});
          if(!payload||!Array.isArray(payload.response)||
            (payload.errors!=null&&(typeof payload.errors!=='object'||Object.keys(payload.errors).length)))
            throw unavailable('INVALID_PROVIDER_RESPONSE');
          const encoded=JSON.stringify(payload);
          if(Buffer.byteLength(encoded)>4000000)throw unavailable('OVERSIZED_PROVIDER_RESPONSE');
          const data=JSON.parse(encoded);
          ok=true;
          return data;
        }finally{await finish(id,{ok});}
      });
      pending.set(key,work);
      try{
        const data=await work;
        if(cache.size>=128)cache.delete(cache.keys().next().value);
        cache.set(key,{data,until:clock()+ttl(path,query)});
        result={data,cache:'MISS'};
      }finally{pending.delete(key);}
    }
    if(await check()!==true)throw unavailable('ACCESS_DENIED');
    // Do not expose a mutable cache entry to either consumer.
    return {data:JSON.parse(JSON.stringify(result.data)),cache:result.cache};
  }
  return Object.freeze({
    async legacy(route,input){
      const {path,query}=legacyRequest(route,input);
      // Fixed server attribution, never supplied by a caller. The 'ios'
      // budget is only a conservative bucket for ALL legacy proxy traffic.
      return request('ios',path,query,async()=>true);
    },
    async webCalendar({date,session}={}){
      if(!validDate(date))throw Error('INVALID_DATE');
      const check=async()=>await authorizeWeb(session)===true&&await checkRights()===true;
      const result=await request('web','/fixtures',normalizeQuery({date,timezone:'Europe/Rome'}),check);
      return {rows:normalizeCalendar(result.data,date),cache:result.cache};
    }
  });
}
module.exports={createProxyCompatibilityCandidate,legacyRequest};
