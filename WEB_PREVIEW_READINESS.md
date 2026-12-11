# GoalVdLine Web — W21 offline acceptance
This is a private local synthetic prototype, not a working public site. B91 iOS stays on release/b91-testflight (dfd9c35971f48036ed1b4ff317be47678ea170b0 as checked before W14).

## What is implemented
- Isolated Flutter entrypoint and minimal package; night blue / emerald theme, desktop rail, compact drawer, fictional calendar.
- Two independent research panels with fictional observations; four-engine comparison with demo provenance checks, not native engine execution.
- Navigable module catalog; six real services deliberately disabled; memory-only personal lists and grouped rows.
- Local password gate and optional administrator session sandbox, no real identity or MFA; synthetic archive import and undo, no actual cross-device sync.

## Reproduce local preview (developer machine with Flutter and Node)
From repository root, checkout feature/goalvdline-web-preview. Use a fresh private temporary directory, copy web_preview_host/pubspec.preview.yaml as pubspec.yaml, lib/main_web_preview.dart and the four lib/web_preview/*.dart files into matching paths, and web/ into web/. In that directory run flutter pub get, then flutter build web --release --no-pub --no-web-resources-cdn --target lib/main_web_preview.dart. Run the existing preview_server.js from the repository with PREVIEW_ROOT pointing to the isolated build/web absolute path and PREVIEW_PASSWORD set to a unique random 32+ character password in the local environment. Do not reuse account passwords. The server binds to 127.0.0.1 by design. Open http://127.0.0.1:8080 locally; the Basic username is preview. Leave PREVIEW_ADMIN_PASSWORD unset for ordinary viewing. Never expose or tunnel this HTTP server. Do not copy mobile assets, .env, research datasets or production credentials into the isolated project.

## Verification checklist
- GitHub Actions: cumulative widget tests, Node gate tests, isolated release compilation and excluded-asset checks. Green CI does not prove browser behavior or production security.
- Manual on real desktop, tablet and phone browsers: load, layout, navigation, keyboard, scrolling, focus, access gate, offline/reset behavior. Not yet performed.
- Review bundle contents and network requests (no production endpoints/secrets), browser caching and accessibility before a remote preview.
- No deployment or artifact publishing enabled. No change to iOS release, Render or Neon.

## Next stage — private operational web
1. Establish versioned read-only interfaces to actual data and native engine outputs; audit dependency compatibility, source provenance and parity with B91. Do not duplicate model logic blindly.
2. Review provider permissions, data rights, quotas, caching, GDPR and applicable Italian rules before using real feeds or publishing.
3. Secure authenticated backend with least privilege, server-side secrets, HTTPS, MFA, rate limits and audit. No browser API keys or direct production DB access.
4. Actual account-scoped durable storage, schema mapping, backup/restore and transactional sync; opt-in and no automatic overwrite.
5. Controlled private real-data testing, then explicit authorization for deployment and any paid resource. No betting execution.
6. Establish cost ceiling and capacity of existing services before enabling anything; do not assume free tier capacity.

## W15 implementation note
The offline calendar contract in web_preview_host/calendar_contract.js validates the B91 provider response shape, projects only calendar fields and rejects ambiguous/incomplete responses. It is not connected to the preview UI or any endpoint. The original fixture proxy's TTL is not proof of shared quota capacity or access control. A reviewed authenticated read-only server transport and provider permission are still required before activation. No live calls made.

W15B: opt-in local calendar demo route at /_preview/calendar?date=YYYY-MM-DD, with PREVIEW_DEMO_CALENDAR=true, requires existing loopback Basic gate. Output explicitly says synthetic-demo. Same-process cache only; no provider transport or real quota consumed. Do not expose remotely. UI remains offline until an authenticated real-data architecture is reviewed.

W16: the isolated browser build now includes a fixed-input technical diagnostic importing the original B91 Diego match engine and Poisson simulation core unchanged (six source blobs verified against the release). It is not the full four-engine pipeline; real-data adapters, calibration, storage and runtime parity remain unverified. No credentials or external calls.

W16B adds a test-only composition of unmodified original SmartBet statistical methods and Meta aggregation with the existing Diego/Poisson diagnostic. SmartBet and Meta are not yet browser-integrated; full source provenance, runtime parity and real authenticated inputs remain open.

W17: Historical original pure library reused; Intermarket B91 source snapshots in lib/web_preview/native_research with provenance manifest. Both technical checks use fixed fictional inputs only. No raw datasets or mobile archive transferred. For local isolated packaging use the current workflow allowlist (W16 and W17 pure sources), not the older W14 list.

W18: shared synthetic fixture identity across Historical and Intermarket, section shortcuts to existing demo archive and mathematical diagnostics. No new forecasts, market selection, data sharing between labs, or live services. Real section activation remains blocked on authentication, data permissions and provider capacity.

W19: optional local-only MFA diagnostic uses original B91 staging core. To run locally with developer-generated unique test credentials only, set PREVIEW_OWNER_MFA=true, PREVIEW_OWNER_PASSWORD_SCRYPT and PREVIEW_OWNER_TOTP_SECRET_BASE32 through the local environment, unset PREVIEW_ADMIN_PASSWORD. No real owner account or email, no browser enrollment UI, no privileged data. Disable for ordinary viewing. Never expose/tunnel this HTTP listener. Production identity still requires HTTPS, persistence, verified enrollment and explicit server-side authorization. No schema migration performed.

W20: local file-store experiment in web_preview_host/synthetic_archive_store.js persists only synthetic records in a disposable private directory. No HTTP endpoint or UI connection; no database or real user archives. Version checks and undo are tested locally by CI. Single-filesystem lock only, stale lock recovery manual after verifying no writer; re-read state on uncertain write. Production requires authenticated account ownership, durable transactional database, encryption and backup/recovery procedures, real schema mapping and authorized migration.

W21: cumulative widget navigation across three viewport classes, including all ten catalog routes and disabled service gates. CI pending; actual browsers and physical devices not tested. W21 green will complete the offline milestone only. No real-data transport, complete four-engine browser pipeline, live services, production authentication, durable user archive UI or cross-device synchronization. No public hosting or deployment authorized. Next phase requires explicit decisions and verified data rights, capacity, security and cost ceiling.

W21B: cumulative release bundle smoke test and loopback namespace hardening. See WEB_OPERATIONAL_GATES.md for the distinction between offline progress and operational readiness. The actual browser and production security checks remain pending; no deployment. CI pending.

W22: isolated synthetic quota/cache sandbox, not wired to HTTP or UI. Baseline is fictional and UTC day is a test convention; no live usage or reset claim. Limits and per-client attribution are illustrative only; failed attempts remain counted. Existing B91/backend cache is separate. Real integration requires provider rights, verified remaining quota and reset semantics, durable shared accounting, authenticated server attribution and no direct browser access. CI pending. No changes to production, Render, Neon or iOS.

W23: the existing opt-in PREVIEW_DEMO_CALENDAR=true local route now uses the W22 quota sandbox in calendar mode, preserving fictional source and Rome date validation; cache TTL 15 minutes, six misses per rolling minute, at most two pending misses. Fixed web attribution, no client override. UTC day expiration deliberately fails closed until local process restart; counters reset on restart and do not represent provider usage. No UI connection, genuine account authorization or actual shared mobile backend cache. CI pending; no deployment or real data.

W24A: test-only multi-fixture integration of original B91 statistical, Diego, Poisson and Meta methods across 12 common full-time markets. Fixed fictional inputs, no evidence or official selection; native Meta remains shadow. Browser isolation unchanged; SmartBet/Meta full dependencies and live orchestration are not integrated. CI pending, no actual provider/production access or deployment.

W24B: pure synthetic-only four-core JSON exchange validates fixed fixture identity, canonical timestamp, exact 12-market coverage, distributions, dependence and non-live flags; tested against W24A outputs in CI. Version label included in web UI, no transport or real forecasts. Production source authenticity, secure transport, rights and runtime parity remain unverified. CI pending.

W24C: separate on-demand UI for a fixed invented protocol test vector, validated by W24B, 12 selectable markets, no historical evidence/live selection. Not outputs of original models or selected fixture. Original four-core calculations still verified in W24A/B test runtime only. CI pending; actual browser/transport and authorized data integration remain open.

W25A: separate synthetic Historical insufficient-sample (60 observations/20 days) and Intermarket incompatible-quote checks use original algorithms, with independent UI toggles and tests at three viewport widths. No connection to actual fixtures or four-engine outputs. CI pending. Real data rights, source verification, transport and prospective validation remain open.

W25B: expandable technical UI shows original Historical baseline/frequency/candidate and Intermarket normalized direct quotes/base bounds on fictional inputs only. No ranking or calibrated prediction. Details withheld on insufficient/incompatible cases, reset on scenario change. Responsive widget tests pending CI; genuine data, production transport and independent real-world validation remain unavailable.

W26A: six unavailable sections retain originating route and fictional calendar identity; Analysis detail may explicitly save a fixed demo reminder into the active in-memory personal list, with duplicate rejection and grouped display. Not a forecast, generated coupon, real selection or persistent archive. CI pending; no operational service activated.

W27: isolated test-only MFA/archive composition checks two fictional namespaces, token scope, consent, confirmation, stale generation, revocation, expiry and rollback. No new runtime route, identity or real sync; precheck only, not atomic session-bound authorization. CI pending; no deployment or costs.

W28 candidate: cumulative CI adds Chrome widget-runtime acceptance and compiled bundle default-deny POST checks, updates project status and blockers. CI pending. Still not a production or private online site; no real data, actual full engine orchestration, secure hosting, real accounts, sync or persistent personal storage. Chrome test runtime is distinct from release-in-browser and physical-device tests.

W29A: W28 offline acceptance passed. Document direct dashboard quota policy and add pure server-side provider header/admission contract tested with invented values. No runtime use, real observation, shared ledger or atomic reservation; actual rights, authorization, hosting and all-consumer accounting remain mandatory. CI pending.

W29B: disabled, unregistered protected calendar adapter candidate with explicit server dependency contracts; only synthetic tests. Real authorization, rights, transport, shared atomic broker, cache, deployment and device validation remain unimplemented/unverified. CI pending.

W29C: PostgreSQL candidate reservation transaction and disposable CI race test; no actual database migration or consumer coverage. Default deny. Pending CI; reconciliation, cache/dispatch, real authorization and accounting across the unchanged iOS/proxy remain open.

W29C1: fix PL/pgSQL CASE syntax after failed run 48537865012; all earlier stages passed, release compile and smoke were skipped. Exact rerun required.

W29D: isolated compatible proxy core with B65 gate snapshot, fixed legacy bucket, authenticated-web dependency, single-flight/cache and injected reservation hooks. Tests only; no real consumer identity, SQL integration, transport or HTTP route. CI pending.

W29E: local PostgreSQL reservation/completion hooks integrated with isolated proxy in disposable CI only; synthetic transport, no production connectivity or verified coverage. CI pending.

W29E1: fix malformed completion-function SQL delimiters after failed run 48741389347; earlier test stages passed, proxy integration and release compile/smoke remain unverified. CI pending.

W29F: conservative serialized observation update and local SQL tests, no new-day bootstrap, watermark advancement or real provider transport. CI pending; verified consumer coverage and provenance still unavailable.

W30A: B91 SmartBet math source isolation and browser diagnostic on fictional form, parity test and Chrome widget checks pending CI. No full SmartBet orchestration, real data or Meta runtime integration. W29 real-service gates remain open.

W30B: four mathematical nuclei compose in isolated preview on fixed fictional data, Meta no-history shadow branch only; B91 parity and Chrome diagnostic tests pending. No real orchestration, evidence, selection or data connectivity.

W30C: actual calculated synthetic four-core values validated and displayed for 12 common markets, with primary disagreement; fixed case only, no data feed or evidence. CI pending.

W31A: pinned existing B91 historical archive audit, original parser and chronological holdout, publisher CC BY 4.0 declaration with attribution and source caveats. Structural check complete; CI metrics pending, exact derivation/rights still unverified, no web bundle data copy or live activation.

W31B: W31A holdout inadequate (252/524, 12 days, candidate Brier worse than baseline); original Intermarket feed parser connected to synthetic diagnostic only, complete fixed-identity snapshot required. CI pending; live data and rights still blocked.

W31B1: fix conditional expression syntax in fictional feed; W31B failed before tests executed. All validations retained; CI pending.

W31B2: explicitly type synthetic price maps to permit boolean suspended fields; no changes to parser logic or test assertions. CI pending.

W32A: explicit list destination and fictional reminder from all six unavailable services and match detail; separate market/reminder counts; no real forecasts, persistence or sync. CI pending.

W32B: explicit demo-only JSON backup/restore, bounded and atomic, manual copy, no automatic persistence or real sync. CI pending.

W33A: unregistered session-bound synthetic import protocol with single-use plans and pre-mutation authorization checks; real account enrollment, transactional revocation, actual personal-list/mobile mapping and deployment remain blocked. CI pending.

W33B: exact B91 pure model test snapshot with provenance; older web-branch model loses fields and demo backup rejects incompatible schema. No actual migration or sync. CI pending.

W34A: actual compiled Chrome startup via local protected HTTP, two viewport sizes, accessible rendered labels and external request denial. CI pending; actual Safari/iPhone, interactions and real-service gates remain open.

W34B: actual release desktop pointer navigation and synthetic reminder/duplicate/archive verification, tablet startup added; CI pending. Real-device and operational gates remain open.

W35A: inert private static hosting candidate and bundle limit audit, CI pending. No remote account or service exists; approval and verified owner-only Access required before deployment. No real data/account/sync activation.

W35B: owner-authorized one-time private demo deployment gated by full CI and anonymous Access checks; no future automatic deployment. Pending CI; not yet published or verified.

W35B1: W35B run 48882591026 rejected workflow before job creation (zero jobs). Fix unquoted YAML expression containing colon-space by folded scalar, repin exact parent/commit message and select Node 22 for pinned Wrangler. No deployment script changes, no token use or remote mutation occurred in failed run. Same explicit one-time authorized demo-only deployment; full CI, Access checks, and fail-closed hostname disable retained. CI pending.

W36A: compact action-first dashboard after owner's actual iPhone feedback. CI pending, not deployed; all real-data gates remain closed.

W36A1: W36A run 48884343191 failed both Chrome widget tests on the renamed project status heading; update both obsolete headings to their new exact text. Keep all assertions and gates. No app logic or deployment changes. CI pending.

W37 planned: professional competition and fixture statistics workspace with verified real data, charts, coverage, provenance and separate model validation; not implemented. Live feed authorization and quota gates remain open.
