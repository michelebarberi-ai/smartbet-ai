'use strict';
// W23: local synthetic calendar only. No transport, credentials, or real quota.
const {createQuotaSandbox}=require('./quota_sandbox');
const {validDate}=require('./calendar_contract');
const {syntheticCalendar,CalendarUnavailable}=require('./calendar_cache');
function createQuotaCalendar({clock=Date.now}={}){
  const day=new Date(clock()).toISOString().slice(0,10);
  const quota=createQuotaSandbox({day,clock,calendarMode:true});
  const rome=new Intl.DateTimeFormat('en-CA',{timeZone:'Europe/Rome',year:'numeric',month:'2-digit',day:'2-digit'});
  return async function read(date){
    const parts=Object.fromEntries(rome.formatToParts(new Date(clock())).map(p=>[p.type,p.value]));
    const today=parts.year+'-'+parts.month+'-'+parts.day;
    if(!validDate(date)||Math.abs(Date.parse(date)-Date.parse(today))>7*86400000)
      throw new CalendarUnavailable('INVALID_DATE');
    // Client identity is fixed by the local route, never supplied by a caller.
    const result=await quota.request('web',date,()=>syntheticCalendar(date));
    return {rows:result.data,cache:result.source.toLowerCase()};
  };
}
module.exports={createQuotaCalendar};
