'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const {once} = require('node:events');
const express = require('express');
const {createOwnerAccessV2,registerOwnerAccessV2,encryptTotp} = require('../admin/owner_access_v2');
const {makeScryptHash,totpForStep} = require('../admin/owner_mfa_staging');
const {createOwnerRecoverySender} = require('../admin/owner_recovery_sender');

function setup() {
  const key = crypto.randomBytes(32), secret = crypto.randomBytes(20);
  const old = 'unit-test-only-previous-password', next = 'unit-test-only-replacement-password';
  const env = {
    GOALVDLINE_OWNER_ACCESS_V2_ENABLED:'true',
    GOALVDLINE_OWNER_SETUP_HMAC_KEY:crypto.randomBytes(40).toString('hex'),
    GOALVDLINE_OWNER_AES256_KEY_B64:key.toString('base64'),
    GOALVDLINE_OWNER_RECOVERY_EMAIL:'owner@example.invalid',
  };
  let now = 1800000000000;
  const messages = [];
  const state = {activated:true, passwordHash:makeScryptHash(old),totp:encryptTotp(secret,key)};
  const sessions = new Set();
  const client = {query:async (sql,params) => {
    if (sql === 'DELETE FROM public.sb_owner_sessions_v1') sessions.clear();
    else if (sql.startsWith('INSERT INTO public.sb_owner_sessions_v1')) sessions.add(params[0]);
    else throw new Error('Unexpected SQL');
  }};
  const opts = {env,clock:()=>now,emailSender:async mail=>messages.push(mail),store:{
    transact:async callback=>callback(state,client),hasSession:async hash=>sessions.has(hash),
  }};
  const code = () => totpForStep(secret,Math.floor(now/30000));
  return {opts,next,old,messages,state,code,auth:createOwnerAccessV2(opts),advance:ms=>{now+=ms;}};
}

test('Both factors, one browser, one use. Normal login and authenticator enrollment survive', async () => {
  const {auth,old,next,code,advance,messages,state} = setup();
  const enrolled = state.totp;
  const session = await auth.login(old,code());
  assert.equal(session.status,200);
  assert.equal((await auth.startPasswordReset(code())).status,401);
  assert.equal((await auth.requestRecovery(old)).status,202);
  advance(31000);
  const start = await auth.startPasswordReset(code());
  assert.equal(start.status,202);
  const mail = messages.at(-1);
  assert.equal(mail.purpose,'password-reset');
  assert.equal(mail.to,'owner@example.invalid');
  assert.match(mail.code,/^\d{8}$/);
  assert.equal(JSON.stringify(state).includes(start.ticket),false);
  assert.deepEqual(Object.keys(state.passwordReset).sort(),['browser','email','expires','failures']);
  const check = (ticket,pass=next,confirm=next) => auth.finishPasswordReset(ticket,mail.code,pass,confirm);
  assert.equal((await check(crypto.randomBytes(32).toString('base64url'))).status,410);
  assert.equal((await check(start.ticket,'short','short')).status,400);
  assert.equal((await check(start.ticket,next,old)).status,400);
  assert.equal(await auth.session(session.token),true);
  assert.deepEqual(await check(start.ticket),{success:true,status:200});
  assert.equal(await auth.session(session.token),false);
  assert.equal(state.totp,enrolled);
  assert.equal(state.recoveryDigest,null);
  assert.equal(messages.at(-1).purpose,'password-changed');
  assert.equal(messages.at(-1).code,undefined);
  assert.equal((await check(start.ticket)).status,410);
  assert.equal((await auth.login(next,code())).status,401);
  advance(31000);
  assert.equal((await auth.login(old,code())).status,401);
  assert.equal((await auth.login(next,code())).status,200);
});

test('Failed attempts throttle resets independently of logins and cannot send mail',async () => {
  const {auth,state,old,messages,code,advance} = setup();
  state.lastTotpStep = Number.MAX_SAFE_INTEGER;
  for(let i=1;i<=5;i++) assert.equal((await auth.startPasswordReset(code())).status,i===5?429:401);
  delete state.lastTotpStep;
  assert.equal((await auth.startPasswordReset(code())).status,429);
  assert.equal(messages.length,0);
  assert.equal((await auth.login(old,code())).status,200);
  advance(901000);
  assert.equal((await auth.startPasswordReset(code())).status,202);
  advance(31000);
  assert.equal((await auth.startPasswordReset(code())).status,429);
  assert.equal(messages.length,1);
});

test('Expired, replaced, and exhausted challenges cannot change the account',async () => {
  const {auth,state,next,code,advance,messages} = setup();
  const hash = state.passwordHash;
  const a = await auth.startPasswordReset(code());
  const first = messages[0].code;
  advance(61000);
  const b = await auth.startPasswordReset(code());
  const finish = (t,c) => auth.finishPasswordReset(t,c,next,next);
  assert.equal((await finish(a.ticket,first)).status,410);
  const valid = messages.at(-1).code;
  const wrong = valid==='12345678' ? '12345679' : '12345678';
  for(let i=0;i<5;i++) await finish(b.ticket,wrong);
  assert.equal((await finish(b.ticket,valid)).status,410);
  advance(61000);
  const c = await auth.startPasswordReset(code());
  advance(600000);
  assert.equal((await finish(c.ticket,messages.at(-1).code)).status,410);
  assert.equal((await auth.startPasswordReset(code())).status,429);
  assert.equal(state.passwordHash,hash);
});

test('No challenge issued when service, account or mail delivery unavailable',async () => {
  const {opts,code,next,state} = setup();
  const disabled = createOwnerAccessV2({...opts,env:{}});
  assert.equal((await disabled.startPasswordReset(code())).status,503);
  assert.equal((await disabled.finishPasswordReset('',code(),next,next)).status,503);
  const failed = createOwnerAccessV2({...opts,emailSender:async()=>{throw new Error('unavailable');}});
  assert.deepEqual(await failed.startPasswordReset(code()),{status:503,success:false});
  assert.equal((await failed.startPasswordReset(code())).status,429);
  state.activated=false;
  assert.equal((await failed.startPasswordReset(code())).status,503);
});

test('HTTP page uses same origin JSON, secure HttpOnly cookie and no ticket in JSON or URL',async t=>{
  const {opts,code,next,messages} = setup();
  const app = express();app.use(express.json());registerOwnerAccessV2(app,opts);
  const http = app.listen(0,'127.0.0.1');await once(http,'listening');
  t.after(()=>http.close());
  const url = 'http://127.0.0.1:'+http.address().port+'/owner/password';
  const page = await fetch(url);
  assert.match(page.headers.get('content-security-policy'),/frame-ancestors 'none'/);
  assert.match(page.headers.get('cache-control'),/no-store/);
  const html = await page.text();
  assert.match(html,/Reimposta la password/);
  assert.doesNotMatch(html,/%NONCE%|%RESUME%/);
  assert.equal(messages.length,0);
  const post = (part,data,headers={})=>fetch(url+'/'+part,{method:'POST',
    headers:{origin:'https://goalvdline-learning-api.onrender.com','Content-Type':'application/json',
             'X-GVL-Reset':'1',...headers},body:JSON.stringify(data)});
  assert.equal((await post('start',{code:code()},{origin:'https://example.invalid'})).status,403);
  assert.equal((await post('start',{code:code(),email:'other@example.invalid'})).status,400);
  const start = await post('start',{code:code()});
  assert.deepEqual(await start.json(),{success:true});
  const header = start.headers.get('set-cookie');
  assert.match(header,/^__Host-gvl-reset=/);
  for (const mark of ['Secure','HttpOnly','Path=/','SameSite=Strict','Max-Age=600']) assert.ok(header.includes(mark));
  const body = {code:messages[0].code,password:next,confirm:next};
  assert.equal((await post('finish',body)).status,410);
  const end = await post('finish',body,{cookie:header.split(';')[0]});
  assert.equal(end.status,200);
  assert.deepEqual(await end.json(),{success:true});
  assert.match(end.headers.get('set-cookie'),/Expires=Thu, 01 Jan 1970/);
});

test('Reset notifications use only the authorized inbox and contain no password',async()=>{
  const {opts} = setup();
  const calls = [];
  const deliver = createOwnerRecoverySender({env:{...opts.env,
    GOALVDLINE_OWNER_RECOVERY_ENABLED:'true',GOALVDLINE_OWNER_RECOVERY_RESEND_KEY:'re_example',
    GOALVDLINE_OWNER_RECOVERY_EMAIL_FROM:'sender@example.invalid'},
    fetchImpl:async(_,options)=>{calls.push(JSON.parse(options.body));return {status:200};}});
  const to = opts.env.GOALVDLINE_OWNER_RECOVERY_EMAIL;
  await deliver({to,purpose:'password-reset',code:'00123456',expiresInMinutes:10});
  await deliver({to,purpose:'password-changed'});
  await assert.rejects(deliver({to:'someone@example.invalid',purpose:'password-changed'}));
  assert.equal(calls.length,2);
  assert.match(calls[0].text,/00123456/);
  assert.doesNotMatch(calls[1].text,/00123456/);
});
