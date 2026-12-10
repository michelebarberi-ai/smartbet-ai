'use strict';
// W29A: pure server-side quota contract for an eventual authenticated calendar.
// No HTTP client, credentials, provider calls, runtime route, or durable ledger.
// Header fixtures in tests are invented; production must use authenticated,
// server-observed headers and a shared atomic ledger covering ALL consumers.
const POLICY=Object.freeze({daily:7500,web:1500,ios:4500,reserve:1500,
  aggregateMinute:240,webCalendarMinute:6,maxObservationAgeMs:15000});
function validTime(t){return Number.isSafeInteger(t)&&t>=0&&t<=8640000000000000;}
function day(t){return new Date(t).toISOString().slice(0,10);}
function parseProviderQuota(headers,observedAt){
  if(!validTime(observedAt)||!headers||typeof headers.get!=='function')
    throw Error('INVALID_QUOTA_OBSERVATION');
  function integer(name){
    const value=headers.get(name);
    // Duplicate, malformed, missing or ambiguous values fail closed.
    if(typeof value!=='string'||! /^(0|[1-9][0-9]{0,8})$/.test(value))
      throw Error('INVALID_QUOTA_HEADER');
    return Number(value);
  }
  const dailyLimit=integer('x-ratelimit-requests-limit');
  const dailyRemaining=integer('x-ratelimit-requests-remaining');
  const minuteLimit=integer('x-ratelimit-limit');
  const minuteRemaining=integer('x-ratelimit-remaining');
  if(dailyLimit<1||dailyRemaining>dailyLimit||minuteLimit<1||minuteRemaining>minuteLimit)
    throw Error('INVALID_QUOTA_RANGE');
  return Object.freeze({observedAt,day:day(observedAt),dailyLimit,dailyRemaining,minuteLimit,minuteRemaining});
}
// Admission BEFORE ONE new request. Counters are server-side attempts, not
// client inputs. Unobserved attempts include outstanding reservations and
// every consumer not yet reflected in the provider observation. Only a
// complete shared ledger may assert complete=true. This function is not a
// reservation: concurrency and atomic accounting must be implemented outside it.
function assessWebCalendarAdmission(observation,ledger,now){
  const deny=reason=>Object.freeze({allowed:false,reason});
  if(!validTime(now)||!observation||!validTime(observation.observedAt)||
    observation.day!==day(now)||day(observation.observedAt)!==day(now)||
    now<observation.observedAt||now-observation.observedAt>POLICY.maxObservationAgeMs)
    return deny('STALE_PROVIDER_OBSERVATION');
  if(observation.dailyLimit!==POLICY.daily||
    !Number.isSafeInteger(observation.dailyRemaining)||observation.dailyRemaining<0||
    observation.dailyRemaining>POLICY.daily||
    !Number.isSafeInteger(observation.minuteLimit)||observation.minuteLimit<1||
    !Number.isSafeInteger(observation.minuteRemaining)||observation.minuteRemaining<0||
    observation.minuteRemaining>observation.minuteLimit)
    return deny('UNVERIFIED_PROVIDER_LIMITS');
  if(!ledger||ledger.complete!==true||ledger.day!==day(now)||
    !['webAttempts','iosAttempts','totalAttempts','minuteAttempts','webMinuteAttempts','unobservedAttempts']
      .every(k=>Number.isSafeInteger(ledger[k])&&ledger[k]>=0)||
    ledger.webAttempts+ledger.iosAttempts>ledger.totalAttempts||
    ledger.webMinuteAttempts>ledger.minuteAttempts||
    ledger.webMinuteAttempts>ledger.webAttempts||
    ledger.minuteAttempts>ledger.totalAttempts||
    ledger.unobservedAttempts>ledger.totalAttempts)
    return deny('UNVERIFIED_SHARED_LEDGER');
  if(ledger.webAttempts>=POLICY.web||ledger.totalAttempts>=POLICY.daily-POLICY.reserve)
    return deny('LOCAL_DAILY_BUDGET');
  if(observation.dailyRemaining-ledger.unobservedAttempts<=POLICY.reserve)
    return deny('PROVIDER_DAILY_RESERVE');
  if(ledger.minuteAttempts>=Math.min(POLICY.aggregateMinute,observation.minuteLimit)||
    ledger.webMinuteAttempts>=POLICY.webCalendarMinute||
    observation.minuteRemaining-ledger.unobservedAttempts<=0)
    return deny('MINUTE_BUDGET');
  return Object.freeze({allowed:true,reason:'ONE_REQUEST_CANDIDATE'});
}
module.exports={POLICY,parseProviderQuota,assessWebCalendarAdmission};
