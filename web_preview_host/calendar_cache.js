'use strict';
// W15B: local cache contract. No production transport, credentials or timers.
// Inject only an offline source in this prototype. Not a shared distributed quota.
const {normalizeCalendar,validDate}=require('./calendar_contract');
const dayMs=86400000;
function romeDay(now){
  const parts=Object.fromEntries(new Intl.DateTimeFormat('en-CA',{
    timeZone:'Europe/Rome',year:'numeric',month:'2-digit',day:'2-digit'
  }).formatToParts(new Date(now)).map(p=>[p.type,p.value]));
  return parts.year+'-'+parts.month+'-'+parts.day;
}
class CalendarUnavailable extends Error{
  constructor(code){super(code);this.code=code;}
}
function createCalendarCache({load,clock=Date.now}){
  if(typeof load!=='function')throw new Error('Offline calendar source required');
  const cache=new Map(),pending=new Map();
  const ttl=5*60*1000;
  let attempts=[],cooldownUntil=0;
  return async function read(date){
    const now=clock();
    if(!validDate(date)||Math.abs(Date.parse(date)-Date.parse(romeDay(now)))>7*dayMs)
      throw new CalendarUnavailable('INVALID_DATE');
    for(const [key,value] of cache){if(now>=value.expires)cache.delete(key);}
    if(cache.has(date))return {rows:cache.get(date).rows,cache:'hit'};
    if(pending.has(date))return {rows:await pending.get(date),cache:'shared'};
    attempts=attempts.filter(time=>now-time<60000);
    if(now<cooldownUntil||attempts.length>=6||pending.size>=2)
      throw new CalendarUnavailable('PAUSED');
    attempts.push(now);
    const task=Promise.resolve().then(()=>load(date)).then(payload=>{
      const rows=normalizeCalendar(payload,date);
      if(cache.size>=15)cache.delete(cache.keys().next().value);
      cache.set(date,{rows,expires:clock()+ttl});
      return rows;
    }).catch(()=>{
      cooldownUntil=Math.max(cooldownUntil,clock()+60000);
      throw new CalendarUnavailable('UNAVAILABLE');
    }).finally(()=>pending.delete(date));
    pending.set(date,task);
    return {rows:await task,cache:'miss'};
  };
}
// Fictional teams and IDs; never substitute these for live data.
function syntheticCalendar(date){
  return {errors:[],paging:{current:1,total:1},response:[
    {fixture:{id:900000001,date:date+'T12:00:00Z',status:{short:'NS'}},
     teams:{home:{id:900000011,name:'Squadra demo A'},away:{id:900000012,name:'Squadra demo B'}},
     league:{id:900000021,name:'Lega demo',country:'Paese demo'}}
  ]};
}
module.exports={createCalendarCache,syntheticCalendar,CalendarUnavailable};
