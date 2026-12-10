'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const {parseProviderQuota,assessWebCalendarAdmission}=require('./provider_quota_contract');
const now=Date.parse('2026-12-10T10:00:00Z');
const day='2026-12-10';
function headers(overrides={}){
  return new Headers({'x-ratelimit-requests-limit':'7500','x-ratelimit-requests-remaining':'7000',
    'x-ratelimit-limit':'300','x-ratelimit-remaining':'290',...overrides});
}
function ledger(overrides={}){return {complete:true,day,webAttempts:100,iosAttempts:400,
  totalAttempts:500,minuteAttempts:5,webMinuteAttempts:1,unobservedAttempts:0,...overrides};}
const observe=(overrides={})=>parseProviderQuota(headers(overrides),now);
test('W29 provider header contract rejects missing duplicate and invalid observations',()=>{
  const value=observe();
  assert.equal(value.dailyLimit,7500);assert.equal(value.dailyRemaining,7000);
  assert.equal(value.minuteLimit,300);assert.equal(value.day,day);
  assert.ok(Object.isFrozen(value));
  for(const x of ['','-1','1.5','7500, 7500','NaN','7e3','7501']){
    assert.throws(()=>observe({'x-ratelimit-requests-remaining':x}));
  }
  const missing=headers();missing.delete('x-ratelimit-remaining');
  assert.throws(()=>parseProviderQuota(missing,now));
  const duplicate=headers();duplicate.append('x-ratelimit-limit','300');
  assert.throws(()=>parseProviderQuota(duplicate,now));
  assert.throws(()=>parseProviderQuota(headers(),NaN));
});
test('W29 admission requires verified all-consumer ledger, fresh observed plan and reserves',()=>{
  const assess=(o=observe(),l=ledger(),t=now)=>assessWebCalendarAdmission(o,l,t);
  assert.equal(assess().allowed,true);
  assert.equal(assess(observe(),ledger({complete:false})).reason,'UNVERIFIED_SHARED_LEDGER');
  assert.equal(assess(observe(),ledger({totalAttempts:499})).allowed,false);
  assert.equal(assess(observe(),ledger(),now+15001).reason,'STALE_PROVIDER_OBSERVATION');
  assert.equal(assess(observe(),ledger(),now-1).allowed,false);
  assert.equal(assess(observe({'x-ratelimit-requests-limit':'100','x-ratelimit-requests-remaining':'100'})).reason,'UNVERIFIED_PROVIDER_LIMITS');
  assert.equal(assess(observe({'x-ratelimit-requests-remaining':'1500'})).reason,'PROVIDER_DAILY_RESERVE');
  assert.equal(assess(observe({'x-ratelimit-requests-remaining':'1501'}),ledger({unobservedAttempts:1})).allowed,false);
  assert.equal(assess(observe({'x-ratelimit-requests-remaining':'1501'})).allowed,true);
  assert.equal(assess(observe(),ledger({webAttempts:1500,totalAttempts:1900})).reason,'LOCAL_DAILY_BUDGET');
  assert.equal(assess(observe(),ledger({totalAttempts:6000})).reason,'LOCAL_DAILY_BUDGET');
  assert.equal(assess(observe(),ledger({minuteAttempts:240})).reason,'MINUTE_BUDGET');
  assert.equal(assess(observe(),ledger({webMinuteAttempts:6,minuteAttempts:6})).reason,'MINUTE_BUDGET');
  assert.equal(assess(observe({'x-ratelimit-limit':'5','x-ratelimit-remaining':'1'})).reason,'MINUTE_BUDGET');
  assert.equal(assess(observe({'x-ratelimit-remaining':'1'}),ledger({unobservedAttempts:1})).allowed,false);
  const before=Date.parse('2026-12-10T23:59:59Z');
  assert.equal(assess(parseProviderQuota(headers(),before),ledger(),before+1000).reason,'STALE_PROVIDER_OBSERVATION');
});
