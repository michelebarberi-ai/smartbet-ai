'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const {createProxyCompatibilityCandidate,legacyRequest}=require('./proxy_compatibility_candidate');
const {syntheticCalendar}=require('./calendar_cache');
const date='2026-12-10',q={date,timezone:'Europe/Rome'};
test('W29D legacy B65 route inventory and canonical query equivalence',()=>{
  const a=legacyRequest('/football/fixtures',q);
  const b=legacyRequest('/football/api/fixtures',{timezone:'Europe/Rome',date});
  assert.deepEqual(a,b);
  assert.equal(legacyRequest('/football/odds',{fixture:'123'}).path,'/odds');
  for(const path of ['fixtures','fixtures/headtohead','fixtures/lineups','fixtures/statistics',
    'fixtures/events','injuries','teams','teams/statistics','players/squads','leagues',
    'odds/bets','odds/bookmakers','players']){
    assert.equal(legacyRequest('/football/api/'+path,{id:123}).path,'/'+path);
  }
  assert.throws(()=>legacyRequest('/football/api/unknown',{}));
  assert.throws(()=>legacyRequest('/football/fixtures',{date:'2026-02-31'}));
  assert.throws(()=>legacyRequest('/football/odds',{fixture:'0'}));
});
function setup({allow=true,quota=true,fail=false}={}){
  const calls={reserve:[],finish:[],transport:0};
  const api=createProxyCompatibilityCandidate({enabled:true,
    clock:()=>Date.parse(date+'T12:00:00Z'),
    authorizeWeb:async session=>allow&&session==='synthetic-session',
    checkRights:async()=>allow,
    reserve:async client=>{calls.reserve.push(client);return quota?'demo-'+calls.reserve.length:null;},
    finish:async(id,outcome)=>calls.finish.push({id,...outcome}),
    transport:async()=>{calls.transport++;if(fail)throw Error('synthetic failure');return syntheticCalendar(date);}
  });
  return {api,calls};
}
test('W29D default disabled and unauthorized web never touches quota/cache',async()=>{
  await assert.rejects(createProxyCompatibilityCandidate().legacy('/football/fixtures',q),/CANDIDATE_DISABLED/);
  const x=setup({allow:false});
  await assert.rejects(x.api.webCalendar({date,session:'synthetic-session'}),/ACCESS_DENIED/);
  assert.deepEqual(x.calls.reserve,[]);assert.equal(x.calls.transport,0);
});
test('W29D shared cache and concurrent legacy/web requests count only one attempt',async()=>{
  const {api,calls}=setup();
  const [a,b]=await Promise.all([
    api.legacy('/football/fixtures',q),
    api.webCalendar({date,session:'synthetic-session',client:'ios'})
  ]);
  assert.equal(a.data.response[0].fixture.id,900000001);
  assert.equal(b.rows[0].id,900000001);
  assert.equal(calls.reserve.length,1);assert.equal(calls.transport,1);
  assert.equal(calls.finish.length,1);assert.equal(calls.finish[0].ok,true);
  a.data.response[0].fixture.id=1;
  const c=await api.legacy('/football/api/fixtures',q);
  assert.equal(c.cache,'HIT');assert.equal(c.data.response[0].fixture.id,900000001);
  assert.equal(calls.reserve.length,1);
});
test('W29D quota refusal and upstream failure do not bypass or refund',async()=>{
  const denied=setup({quota:false});
  await assert.rejects(denied.api.legacy('/football/odds',{fixture:123}),/QUOTA_DENIED/);
  assert.equal(denied.calls.transport,0);
  const failed=setup({fail:true});
  await assert.rejects(failed.api.legacy('/football/fixtures',q),/synthetic failure/);
  assert.deepEqual(failed.calls.reserve,['ios']);
  assert.deepEqual(failed.calls.finish,[{id:'demo-1',ok:false}]);
  assert.equal(failed.calls.transport,1);
});
