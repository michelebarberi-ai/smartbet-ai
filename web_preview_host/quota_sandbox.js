'use strict';
// W22: synthetic-only, single-process experiment; never attach a real provider.
const {normalizeCalendar}=require('./calendar_contract');
function createQuotaSandbox({day,baseline=0,clock,calendarMode=false}) {
  if(typeof calendarMode!=='boolean')throw new Error('Invalid synthetic mode');
  if(typeof clock!=='function'||typeof day!=='string'||!/^\d{4}-\d{2}-\d{2}$/.test(day)||!Number.isSafeInteger(baseline)||baseline<0||baseline>7500)throw new Error('Invalid synthetic quota snapshot');
  const limits=Object.freeze({ios:4500,web:1500,total:6000,minute:240,webMinute:calendarMode?6:60});
  const counts={ios:0,web:0}; let recent=[],last=-1;
  const cache=new Map(),pending=new Map();
  function now(){
    const t=clock();
    if(!Number.isSafeInteger(t)||t<0||t<last||t>8640000000000000||new Date(t).toISOString().slice(0,10)!==day)throw new Error('Clock or quota snapshot expired');
    last=t;return t;
  }
  now();
  function snapshot(){return Object.freeze({ios:counts.ios,web:counts.web,baseline,total:baseline+counts.ios+counts.web,remaining:Math.max(0,limits.total-baseline-counts.ios-counts.web)});}
  async function request(client,date,load){
    if(client!=='ios'&&client!=='web')throw new Error('Invalid simulated client');
    if(typeof date!=='string'||!/^\d{4}-\d{2}-\d{2}$/.test(date)||!Number.isFinite(Date.parse(date+'T00:00:00Z'))||new Date(date+'T00:00:00Z').toISOString().slice(0,10)!==date||typeof load!=='function')throw new Error('Invalid calendar request');
    const t=now();
    for(const [key,value] of cache)if(value.until<=t)cache.delete(key);
    if(cache.has(date))return {source:'HIT',data:cache.get(date).data};
    if(pending.has(date))return {source:'SHARED',data:await pending.get(date)};
    recent=recent.filter(entry=>entry.time>t-60000);
    if(snapshot().remaining===0||counts[client]>=limits[client]||recent.length>=limits.minute||(client==='web'&&recent.filter(entry=>entry.client==='web').length>=limits.webMinute))throw new Error('Synthetic quota blocked');
    if(pending.size>=(calendarMode?2:8))throw new Error('Synthetic concurrency blocked');
    counts[client]++; recent.push({time:t,client});
    const work=Promise.resolve().then(load).then(data=>{
      let frozen;
      if(calendarMode){
        frozen=normalizeCalendar(data,date);
      }else{
        if(!Array.isArray(data)||data.some(x=>typeof x!=='string'||x.length>160)||data.length>3000)throw new Error('Invalid synthetic result');
        frozen=Object.freeze([...data]);
      }
      const completed=now();
      if(cache.size>=32)cache.delete(cache.keys().next().value);
      cache.set(date,{data:frozen,until:completed+900000});return frozen;
    });
    pending.set(date,work);
    try{return {source:'MISS',data:await work};}finally{pending.delete(date);}
  }
  return Object.freeze({request,snapshot,limits});
}
module.exports={createQuotaSandbox};
