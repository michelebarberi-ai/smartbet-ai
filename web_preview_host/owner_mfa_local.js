'use strict';
// Reuse the B91 staging core with a closed environment allowlist.
// Only loopback diagnostics: no recovery sender, DB, owner role or production sessions.
const {createOwnerMfa}=require('../backend/admin/owner_mfa_staging');
function createLocalOwnerMfa(config,clock){
  if(config===undefined)return null;
  if(!config||typeof config!=='object'||Array.isArray(config))
    throw new Error('Invalid local MFA configuration');
  const auth=createOwnerMfa({clock,env:{
    GOALVDLINE_OWNER_MFA_STAGING_ENABLED:'true',
    GOALVDLINE_OWNER_PASSWORD_SCRYPT:config.passwordHash,
    GOALVDLINE_OWNER_TOTP_SECRET_BASE32:config.totpSecret
  }});
  if(!auth.enabled||auth.recoveryEnabled)throw new Error('Invalid local MFA configuration');
  return auth;
}
function tokenFromCookie(req){
  const matches=(req.headers.cookie||'').split(';').map(x=>x.trim())
    .filter(x=>x.startsWith('preview_owner='));
  if(matches.length!==1)return null;
  const token=matches[0].slice('preview_owner='.length);
  return /^[A-Za-z0-9_-]{43}$/.test(token)?token:null;
}
function ownerCookie(token,age){
  return 'preview_owner='+token+'; Path=/_preview/owner; HttpOnly; SameSite=Strict; Max-Age='+age;
}
module.exports={createLocalOwnerMfa,tokenFromCookie,ownerCookie};
