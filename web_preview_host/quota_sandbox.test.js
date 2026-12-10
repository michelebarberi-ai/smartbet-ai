'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const {createQuotaSandbox}=require('./quota_sandbox');
async function checks(create,assert){
  const day='2026-01-01',base=Date.parse(day+'T00:00:00Z');let t=base;
  const q=create({day,clock:()=>t});let calls=0;
  const load=()=>{calls++;return ['Fictional fixture'];};
  const a=await Promise.all([q.request('ios',day,load),q.request('web',day,load)]);
  assert(a[0].source==='MISS'&&a[1].source==='SHARED'&&calls===1,'shared');
  assert((await q.request('web',day,load)).source==='HIT'&&q.snapshot().web===0,'hit');
  t+=900000;await q.request('web',day,load);assert(calls===2&&q.snapshot().web===1,'ttl');
  try{await q.request('web','2026-01-02',()=>{throw new Error('failure');});throw new Error('unexpected success');}catch(e){assert(e.message==='failure','failed attempt');}
  assert(q.snapshot().web===2,'charge failure');
  const near=create({day,baseline:5999,clock:()=>t});await near.request('web',day,load);
  let blocked=false;try{await near.request('ios','2026-01-02',load);}catch(e){blocked=e.message==='Synthetic quota blocked';}assert(blocked&&near.snapshot().total===6000,'reserve');
  const rate=create({day,clock:()=>t});
  const dates=Array.from({length:241},(_,i)=>new Date(base+i*86400000).toISOString().slice(0,10));
  for(let i=0;i<60;i++)await rate.request('web',dates[i],load);
  blocked=false;try{await rate.request('web',dates[60],load);}catch(e){blocked=e.message==='Synthetic quota blocked';}assert(blocked,'web minute');
  for(let i=60;i<240;i++)await rate.request('ios',dates[i],load);
  blocked=false;try{await rate.request('ios',dates[240],load);}catch(e){blocked=e.message==='Synthetic quota blocked';}assert(blocked,'combined minute');
  t+=60000;await rate.request('ios',dates[240],load);
  const daily=create({day,clock:()=>t});
  for(let batch=0;batch<25;batch++){for(let i=0;i<60;i++)await daily.request('web',dates[i],load);t+=900000;}
  blocked=false;try{await daily.request('web',dates[0],load);}catch(e){blocked=e.message==='Synthetic quota blocked';}assert(blocked&&daily.snapshot().web===1500,'web daily');
  await daily.request('ios',dates[0],load);
  t=base+86400000;blocked=false;try{await daily.request('ios',day,load);}catch(e){blocked=e.message==='Clock or quota snapshot expired';}assert(blocked,'stale snapshot');
}
test('W22 shared cache, conservative quotas and expiry',()=>checks(createQuotaSandbox,(v,m)=>assert.ok(v,m)));
