'use strict';
// W29B: unregistered server-only adapter candidate. No default transport,
// credential, real provider call, HTTP route, or claim of production readiness.
// All dependencies must come from trusted server composition, not the browser.
// The shared broker must atomically authorize/reserve ALL consumers, retain
// uncertain attempts, deduplicate misses and verify rights/session at dispatch.
const {normalizeCalendar,validDate}=require('./calendar_contract');
const {assessWebCalendarAdmission,parseProviderQuota}=require('./provider_quota_contract');
const rome=new Intl.DateTimeFormat('en-CA',{timeZone:'Europe/Rome',year:'numeric',month:'2-digit',day:'2-digit'});
const dayMs=86400000;
function romeDay(t){
  const p=Object.fromEntries(rome.formatToParts(new Date(t)).map(x=>[x.type,x.value]));
  return p.year+'-'+p.month+'-'+p.day;
}
function createProtectedCalendarAdapter({enabled=false,authorize,checkRights,broker,transport,clock=Date.now}={}){
  if(typeof enabled!=='boolean'||typeof clock!=='function')throw Error('INVALID_CONFIGURATION');
  if(enabled&&(typeof authorize!=='function'||typeof checkRights!=='function'||
    !broker||typeof broker.readOrReserve!=='function'||typeof broker.complete!=='function'||
    typeof transport!=='function'))throw Error('INCOMPLETE_SERVER_BOUNDARY');
  return async function read({date,session}={}){
    if(!enabled)throw Error('CALENDAR_DISABLED');
    if(await authorize(session)!==true||await checkRights()!==true)throw Error('CALENDAR_DENIED');
    const now=clock();
    if(!Number.isSafeInteger(now)||now<0||now>8640000000000000||!validDate(date)||
      Math.abs(Date.parse(date)-Date.parse(romeDay(now)))>7*dayMs)
      throw Error('INVALID_DATE');
    // Only the server fixes attribution, path and timezone. No arbitrary
    // endpoint, URL, provider key, caller-supplied cache or quota parameters.
    const request=Object.freeze({client:'web',path:'/fixtures',date,timezone:'Europe/Rome'});
    // No local fallback cache or non-atomic read-then-increment counter.
    // The broker must run assess inside its atomic reservation transaction.
    // A cached payload must be independently authorized and fresh.
    const grant=await broker.readOrReserve(request,assessWebCalendarAdmission);
    if(grant?.kind==='hit'){
      if(!Number.isSafeInteger(grant.expiresAt)||grant.expiresAt<=clock())
        throw Error('CALENDAR_UNAVAILABLE');
      if(await authorize(session)!==true||await checkRights()!==true)throw Error('CALENDAR_DENIED');
      return Object.freeze({rows:normalizeCalendar(grant.payload,date),cache:'hit'});
    }
    if(grant?.kind!=='reserved'||typeof grant.id!=='string'||!grant.id||
      grant.id.length>128||!Number.isSafeInteger(grant.expiresAt))
      throw Error('CALENDAR_PAUSED');
    // Never refund a reservation on failure: it may have reached provider.
    // Complete once even if authorization changes or the response is invalid.
    let outcome={ok:false,observation:null,payload:null};
    let rows;
    try{
      if(await authorize(session)!==true||await checkRights()!==true||
        clock()>=grant.expiresAt)throw Error('CALENDAR_DENIED');
      const reply=await transport(request);
      if(!reply)throw Error('CALENDAR_UNAVAILABLE');
      const observation=parseProviderQuota(reply.headers,clock());
      outcome={ok:false,observation,payload:null};
      if(reply.status!==200)throw Error('CALENDAR_UNAVAILABLE');
      rows=normalizeCalendar(reply.payload,date);
      // Do not store or deliver data if the scope has been revoked.
      if(await authorize(session)!==true||await checkRights()!==true)
        throw Error('CALENDAR_DENIED');
      outcome={ok:true,observation,payload:reply.payload};
    }finally{
      // The broker must quarantine invalid observations / failures, bound cache
      // TTL and store no raw response beyond the licensed cache scope.
      await broker.complete(grant.id,outcome);
    }
    return Object.freeze({rows,cache:'miss'});
  };
}
module.exports={createProtectedCalendarAdapter};
