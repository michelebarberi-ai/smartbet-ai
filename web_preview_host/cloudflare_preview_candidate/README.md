# W35A: private static preview candidate (not deployed)

Recommended for a single-owner, synthetic-data-only trial: Cloudflare Workers
Static Assets + worker-level Cloudflare Access, subject to owner approval and
verification of the actual free account. No custom domain purchase required
for the workers.dev address. Official documentation:
- https://developers.cloudflare.com/workers/configuration/cloudflare-access/
- https://developers.cloudflare.com/workers/static-assets/billing-and-limitations/
- https://developers.cloudflare.com/workers/platform/limits/
- https://developers.cloudflare.com/workers/static-assets/headers/
- https://www.cloudflare.com/it-it/products/access/

Alternatives: Render Free shares 750 monthly instance hours across workspace
services, so a separate preview could suspend the existing free learning API.
The existing loopback server must not be exposed or its restrictions removed.
Tailscale Serve Personal is a private HTTPS alternative if a user-controlled
computer stays on; it requires a private tailnet and client installation.
https://render.com/docs/free
https://render.com/docs/web-services
https://tailscale.com/docs/features/tailscale-serve

## Required approval and sequence
1. Explicit owner authorization for a new FREE Cloudflare account/service and
   publication of only the demo bundle. Verify actual free plan and available
   limits; no upgrade, payment, real football data or existing service changes.
2. Create an isolated Worker with no substantive assets and both public
   address types disabled. Configure worker-level Access for ALL traffic;
   allow only the confirmed owner identity, not an entire public email domain.
   No bypass, public routes or preview URLs. Verify policy before uploading.
3. Review exact green commit and isolated compiled static bundle (including
   asset inventory and SHA-256 manifest digest). Use only the compiled files
   and reviewed headers; no repository root, CSV, environment, backend, MFA
   code or credential files. Candidate filenames are deliberately inert;
   this directory has no runnable deployment configuration or command.
4. Only after owner approval, verified Access policy, and confirmed Free
   account limits, enable a single HTTPS workers.dev hostname. Test anonymously
   and with an unauthorized identity: document, bootstrap, main JS, assets and
   alternate routes must be denied or redirected to authentication. Confirm
   successful owner login and all static assets; revoke session and verify
   denial again. Verify security headers, no external/provider traffic and
   blocked write endpoints. If any protection is missing, disable hostname
   immediately. Do not rely on noindex or headers for authentication.
5. Owner tests Safari on actual iPhone; report failures and do not call the
   site operational. Access protects the preview; it is not app account,
   administrator MFA, transactional archive storage or mobile sync.

No deployment, account creation, payment, new API key or Cloudflare CLI
installation is performed by this candidate or CI. The config has both
workers.dev and preview_urls set to false. The cloud policy does not yet
exist and is not proven. The local CI checks only verify asset limits and
the disabled configuration, not remote access control. Real-data activation
requires the remaining W29-W33 gates, rights and separate approval.
