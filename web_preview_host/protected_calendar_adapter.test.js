'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const {createProtectedCalendarAdapter}=require('./protected_calendar_adapter');
const {syntheticCalendar}=require('./calendar_cache');
const now=Date.parse('2026-12-10T10:00:00Z'),date='2026-12-10';
function setup({allowed=true,rights=true,grant='reserved',status=200,bad=false,expired=false}={}){
  const calls={reserve:0,transport:0,completed:[]};
  const observation={observedAt:now,day:date,dailyLimit:7500,dailyRemaining:7000,
    minuteLimit:300,minuteRemaining:290};
  const ledger={complete:true,day:date,webAttempts:100,iosAttempts:400,totalAttempts:500,
    minuteAttempts:5,webMinuteAttempts:1,unobservedAttempts:0};
  const read=createProtectedCalendarAdapter({enabled:true,clock:()=>now,
    authorize:async session=>allowed&&session==='synthetic-session',
    checkRights:async()=>rights,
    broker:{
      async readOrReserve(request,assess){
        calls.reserve++;
        assert.deepEqual(request,{client:'web',path:'/fixtures',date,timezone:'Europe/Rome'});
        assert.equal(assess(observation,ledger,now).allowed,true);
        if(grant==='hit')return {kind:'hit',expiresAt:expired?now:now+1000,payload:syntheticCalendar(date)};
        if(grant==='denied')return {kind:'denied'};
        return {kind:'reserved',id:'synthetic-reservation',expiresAt:expired?now:now+1000};
      },
      async complete(id,outcome){assert.equal(id,'synthetic-reservation');calls.completed.push(outcome);}
    },
    async transport(request){
      calls.transport++;
      assert.deepEqual(request,{client:'web',path:'/fixtures',date,timezone:'Europe/Rome'});
      return {status,payload:bad?{response:null}:syntheticCalendar(date),headers:new Headers({
        'x-ratelimit-requests-limit':'7500','x-ratelimit-requests-remaining':'6999',
        'x-ratelimit-limit':'300','x-ratelimit-remaining':'289'})};
    }});
  return {calls,read:()=>read({session:'synthetic-session',date,client:'ios',path:'/odds'})};
}
test('W29B unregistered adapter defaults to disabled and denies without server dependencies',async()=>{
  await assert.rejects(createProtectedCalendarAdapter()({date}),/CALENDAR_DISABLED/);
  assert.throws(()=>createProtectedCalendarAdapter({enabled:true}),/INCOMPLETE_SERVER_BOUNDARY/);
  for(const options of [{allowed:false},{rights:false}]){
    const x=setup(options);
    await assert.rejects(x.read(),/CALENDAR_DENIED/);
    assert.equal(x.calls.reserve,0);assert.equal(x.calls.transport,0);
  }
});
test('W29B a fresh shared cache hit makes no transport or reservation completion',async()=>{
  const x=setup({grant:'hit'});
  const result=await x.read();
  assert.equal(result.cache,'hit');assert.equal(result.rows[0].id,900000001);
  assert.equal(x.calls.transport,0);assert.equal(x.calls.completed.length,0);
  const old=setup({grant:'hit',expired:true});
  await assert.rejects(old.read(),/CALENDAR_UNAVAILABLE/);
  assert.equal(old.calls.transport,0);
});
test('W29B one authorized reservation sends exactly one constrained request',async()=>{
  const x=setup();
  const result=await x.read();
  assert.equal(result.cache,'miss');assert.equal(result.rows[0].country,'Paese demo');
  assert.equal(x.calls.reserve,1);assert.equal(x.calls.transport,1);
  assert.equal(x.calls.completed.length,1);assert.equal(x.calls.completed[0].ok,true);
  assert.equal(x.calls.completed[0].observation.dailyRemaining,6999);
});
test('W29B denied expired and failed grants never retry or refund',async()=>{
  const denied=setup({grant:'denied'});
  await assert.rejects(denied.read(),/CALENDAR_PAUSED/);
  assert.equal(denied.calls.transport,0);
  for(const options of [{expired:true},{status:429},{bad:true}]){
    const x=setup(options);
    await assert.rejects(x.read());
    assert.equal(x.calls.transport,options.expired?0:1);
    assert.equal(x.calls.completed.length,1);
    assert.equal(x.calls.completed[0].ok,false);
    assert.equal(x.calls.completed[0].payload,null);
  }
});
