'use strict';

const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const page = fs.readFileSync(path.join(__dirname, 'owner_password.html'), 'utf8');
const base = '/owner/password';
const site = 'https://goalvdline-learning-api.onrender.com';
const cookie = '__Host-gvl-reset';
const options = {path:'/', secure:true, httpOnly:true, sameSite:'strict'};

function browserTicket(req) {
  const values = (req.get('cookie') || '').split(';').map(v => v.trim())
    .filter(v => v.startsWith(cookie + '='));
  if (values.length !== 1) return null;
  const token = values[0].slice(cookie.length+1);
  return /^[A-Za-z0-9_-]{43}$/.test(token) ? token : null;
}

function registerOwnerPasswordPage(app, auth) {
  // Avoid returning parser diagnostics for malformed credential payloads.
  app.use(base, (err,req,res,next) => {
    res.status(400).set('Cache-Control','no-store').json({success:false});
  });
  app.use(base, (req,res,next) => {
    res.set({
      'Cache-Control':'no-store, private',
      'Referrer-Policy':'same-origin',
      'X-Frame-Options':'DENY',
      'X-Content-Type-Options':'nosniff',
      'X-Robots-Tag':'noindex, nofollow, noarchive',
      'Cross-Origin-Resource-Policy':'same-origin',
      'Cross-Origin-Opener-Policy':'same-origin',
      'Permissions-Policy':'camera=(), microphone=(), geolocation=()',
    });
    next();
  });
  app.get(base, (req,res) => {
    const nonce = crypto.randomBytes(20).toString('base64');
    res.set('Content-Security-Policy', [
      "default-src 'none'", "script-src 'nonce-" + nonce + "'",
      "style-src 'nonce-" + nonce + "'", "connect-src 'self'",
      "base-uri 'none'", "frame-ancestors 'none'", "form-action 'none'",
    ].join('; '));
    res.type('html').send(page.replaceAll('%NONCE%',nonce)
      .replace('%RESUME%',browserTicket(req) ? 'true' : 'false'));
  });
  function accept(keys) {
    return (req,res,next) => {
      if (req.get('origin') !== site || req.get('x-gvl-reset') !== '1' ||
          (req.get('sec-fetch-site') && req.get('sec-fetch-site') !== 'same-origin')) {
        return res.status(403).json({success:false});
      }
      if (!req.is('application/json') || !req.body || typeof req.body !== 'object' ||
          Array.isArray(req.body) || Object.keys(req.body).sort().join(',') !== keys) {
        return res.status(400).json({success:false});
      }
      next();
    };
  }
  app.post(base + '/start', accept('code'), async (req,res) => {
    const r = await auth.startPasswordReset(req.body.code);
    if (r.success) res.cookie(cookie,r.ticket,{...options,maxAge:600000});
    res.status(r.status).json({success:r.success});
  });
  app.post(base + '/finish', accept('code,confirm,password'), async (req,res) => {
    const ticket = browserTicket(req);
    if (!ticket) return res.status(410).json({success:false});
    const {code,password,confirm} = req.body;
    const r = await auth.finishPasswordReset(ticket,code,password,confirm);
    if (r.success || r.status === 410) res.clearCookie(cookie,options);
    res.status(r.status).json({success:r.success});
  });
}

module.exports = {registerOwnerPasswordPage};
