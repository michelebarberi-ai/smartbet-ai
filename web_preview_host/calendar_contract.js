'use strict';
// W15: server-side read-only projection of the B91 fixture response shape.
// No HTTP client, credentials, timers, storage or registered route.
// A future authenticated service may inject a reviewed transport.
const romeDate = new Intl.DateTimeFormat('en-CA',{
  timeZone:'Europe/Rome',year:'numeric',month:'2-digit',day:'2-digit'
});
function dateInRome(date){
  const parts=Object.fromEntries(romeDate.formatToParts(date).map(p=>[p.type,p.value]));
  return parts.year+'-'+parts.month+'-'+parts.day;
}
function validDate(value){
  if(typeof value!=='string'||!/^\d{4}-\d{2}-\d{2}$/.test(value))return false;
  const parsed=new Date(value+'T00:00:00.000Z');
  return Number.isFinite(parsed.getTime())&&parsed.toISOString().slice(0,10)===value;
}
function positiveId(value){
  if(!Number.isSafeInteger(value)||value<=0)throw new Error('Invalid fixture identifier');
  return value;
}
function label(value){
  if(typeof value!=='string'||!value.trim()||value.length>160||/[\u0000-\u001f]/.test(value))
    throw new Error('Invalid calendar label');
  return value.trim();
}
function normalizeCalendar(payload,date){
  if(!validDate(date))throw new Error('Invalid requested calendar day');
  if(!payload||typeof payload!=='object'||Array.isArray(payload)||payload.success===false)
    throw new Error('Calendar unavailable');
  const errors=payload.errors;
  if(errors!=null&&(typeof errors!=='object'||Object.keys(errors).length!==0))
    throw new Error('Provider error');
  if(!Array.isArray(payload.response)||payload.response.length>3000)
    throw new Error('Invalid or oversized calendar');
  if(payload.paging&&(payload.paging.current!==1||payload.paging.total!==1))
    throw new Error('Incomplete calendar');
  const seen=new Set();
  const rows=payload.response.map(row=>{
    const f=row?.fixture,home=row?.teams?.home,away=row?.teams?.away,league=row?.league;
    const id=positiveId(f?.id);
    if(seen.has(id))throw new Error('Duplicate fixture');
    seen.add(id);
    const homeId=positiveId(home?.id),awayId=positiveId(away?.id);
    if(homeId===awayId)throw new Error('Invalid fixture teams');
    if(typeof f.date!=='string'||!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,3})?(?:Z|[+-]\d{2}:\d{2})$/.test(f.date)||
      !validDate(f.date.slice(0,10)))throw new Error('Invalid kickoff');
    const kickoff=new Date(f.date);
    if(!Number.isFinite(kickoff.getTime())||dateInRome(kickoff)!==date)
      throw new Error('Kickoff outside requested day');
    const status=label(f.status?.short);
    if(!/^[A-Z0-9]{1,5}$/.test(status))throw new Error('Invalid fixture status');
    return Object.freeze({id,homeId,awayId,home:label(home.name),away:label(away.name),
      leagueId:positiveId(league?.id),league:label(league.name),country:label(league.country),
      kickoff:kickoff.toISOString(),status});
  });
  rows.sort((a,b)=>a.kickoff.localeCompare(b.kickoff)||a.id-b.id);
  return Object.freeze(rows);
}
module.exports={normalizeCalendar,validDate};
