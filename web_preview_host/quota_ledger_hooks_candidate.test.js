'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const {execFileSync}=require('node:child_process');
const {createQuotaLedgerHooks}=require('./quota_ledger_hooks_candidate');
const {createProxyCompatibilityCandidate}=require('./proxy_compatibility_candidate');
const {syntheticCalendar}=require('./calendar_cache');
// Only the disposable cluster started by the shell harness. No cloud URLs.
function psql(sql){
  if(process.env.W29_DISPOSABLE_TEST!=='yes'||!process.env.PGHOST?.startsWith('/'))
    throw Error('DISPOSABLE_SOCKET_REQUIRED');
  return execFileSync(process.env.W29_PSQL,['-X','-v','ON_ERROR_STOP=1','-Atc',sql],
    {encoding:'utf8'}).trim();
}
// Test-only bridge to psql: fixed statements, strictly validated parameters.
// The actual candidate accepts normal parameterized query executors.
async function query(sql,args){
  if(sql==='SELECT web_quota_candidate.reserve($1::text)::text AS id'&&
    args.length===1&&['ios','web'].includes(args[0])){
    const id=psql("SELECT web_quota_candidate.reserve('"+args[0]+"')");
    return {rows:[{id:id||null}]};
  }
  if(sql==='SELECT web_quota_candidate.finish($1::bigint,$2::boolean) AS done'&&
    args.length===2&&/^[1-9][0-9]{0,18}$/.test(args[0])&&typeof args[1]==='boolean'){
    const done=psql('SELECT web_quota_candidate.finish('+args[0]+','+args[1]+')');
    return {rows:[{done:done==='t'}]};
  }
  throw Error('UNEXPECTED_TEST_QUERY');
}
function reset(remaining,coverage=true){
  psql('TRUNCATE web_quota_candidate.attempt RESTART IDENTITY; UPDATE web_quota_candidate.control SET coverage_verified='+coverage+
    ', observed_at=clock_timestamp(),daily_limit=7500,daily_remaining='+remaining+
    ',minute_limit=300,minute_remaining=300,observed_through=0;');
}
const date='2026-12-10',q={date,timezone:'Europe/Rome'};
test('W29E real local PostgreSQL hooks and proxy cache share one reservation',async()=>{
  reset(1501);
  const hooks=createQuotaLedgerHooks({query});
  let calls=0;
  const api=createProxyCompatibilityCandidate({enabled:true,...hooks,
    authorizeWeb:async s=>s==='synthetic-session',checkRights:async()=>true,
    transport:async()=>{calls++;return syntheticCalendar(date);}});
  const a=await api.legacy('/football/fixtures',q);
  const b=await api.webCalendar({date,session:'synthetic-session'});
  assert.equal(a.cache,'MISS');assert.equal(b.cache,'HIT');
  assert.equal(calls,1);
  assert.equal(psql("SELECT count(*) FROM web_quota_candidate.attempt WHERE client='ios' AND outcome=true"),'1');
  await assert.rejects(api.legacy('/football/odds',{fixture:123}),/QUOTA_DENIED/);
  assert.equal(calls,1);
  await assert.rejects(hooks.finish('1',{ok:false}),/COMPLETION_REJECTED/);
  assert.equal(psql('SELECT count(*) FROM web_quota_candidate.attempt'),'1');
});
test('W29E failed transport is recorded and never refunded; unverified coverage denies',async()=>{
  reset(1501);
  const hooks=createQuotaLedgerHooks({query});
  let calls=0;
  const api=createProxyCompatibilityCandidate({enabled:true,...hooks,
    authorizeWeb:async()=>true,checkRights:async()=>true,
    transport:async()=>{calls++;throw Error('synthetic failure');}});
  await assert.rejects(api.webCalendar({date,session:'synthetic-session'}),/synthetic failure/);
  assert.equal(psql("SELECT count(*) FROM web_quota_candidate.attempt WHERE client='web' AND outcome=false"),'1');
  await assert.rejects(api.legacy('/football/fixtures',q),/QUOTA_DENIED/);
  assert.equal(calls,1);
  reset(7000,false);
  await assert.rejects(api.legacy('/football/fixtures',q),/QUOTA_DENIED/);
  assert.equal(calls,1);
  assert.equal(psql('SELECT count(*) FROM web_quota_candidate.attempt'),'0');
});
