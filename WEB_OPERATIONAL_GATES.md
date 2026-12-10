# GoalVdLine Web — W21 release gates

W21 is the final offline validation milestone, not permission to deploy.
The two completed offline roadmaps must not be reported as completion of the operational website.

| Area | Offline implementation | Remaining real-service gate |
| --- | --- | --- |
| UI | Responsive Flutter shell and all section entry points | Real browser checks (Safari iOS, desktop, tablet); accessibility |
| Calendar | Validated fixture contract and bounded synthetic cache | Provider rights, shared quota/cache, authenticated read-only transport, actual Italian schedule policy |
| Engines | Diego and Poisson nuclei in browser; SmartBet and Meta composition test | Original orchestration, secure data inputs and runtime parity; no fabricated outputs |
| Quote Lab | Original Historical and Intermarket checks | Licensed and verified real history/quotes, timestamps and evaluation; independent from sporting engines |
| Sections | Offline navigation and local demo lists | Actual services, missing data behavior and validated market semantics |
| Owner | Local MFA sandbox | Verified enrollment, real role checks, HTTPS, secure cookies, durable replay/lockout/session state |
| Archive | Durable local synthetic contract, not wired to UI | Authenticated account ownership, durable transactional storage, consent, encrypted backups and mobile schema mapping |

## Recommended next sequence
1. Inspect existing service and provider limits and terms (read-only), obtain explicit approval for any new expense or real-service change.
2. Choose private HTTPS host and authentication boundary. No direct browser access to the existing broad football proxy or database.
3. Build and verify a single read-only authenticated calendar integration in a non-production environment, with actual quota and cache accounting.
4. Integrate and compare native outputs and independent research using authorized data. Missing data stays missing.
5. Connect authenticated personal storage and test conflict recovery. No automatic import of mobile history.
6. Only after manual browser tests, privacy/security review, provider permissions and applicable Italian legal checks, request separate approval for a private deployment. Public launch is a separate decision.

No new paid services, Render/Neon modifications, iOS changes, provider requests or deployment authorized by W21.
The local HTTP test protects and checks bytes of the actual compiled bundle; it is not a browser execution test, exhaustive secret scan, penetration test or production security certification.

## W27 operational boundary clarification
W22–W26 extend offline diagnostics only. W27 test composes the B91 local MFA core with two isolated fictional archive stores, with explicit consent, confirmation, generation checks and rejection after revocation or expiry. This test harness does not implement a production authorization boundary, account enrollment, sync protocol, session-bound transaction or transport. No credentials or real archives may be used. Before real integration choose and verify an HTTPS host, authenticated account ownership and roles, durable shared quota and session state, provider rights, privacy and retention policy, transactional archive schema, and safe recovery. No new resource or spending authorization is implied.

## W28 acceptance boundary
The W28 candidate adds Chrome widget-runtime checks, not a browser run of the protected compiled release; it also checks disabled write namespaces on the actual release HTTP listener. Exact W28 CI success is required before closing offline acceptance. The operational matrix above remains open: calendar and data permissions, full native engine orchestration, licensed historical/quote inputs, private HTTPS hosting, verified accounts/roles, production durable session and quota state, transactional personal storage and consented sync, and actual Safari/desktop/device acceptance. The next step is explicit operational scope and provider-rights verification, then an isolated authenticated read-only calendar with no new expense or production changes without authorization. No public launch or real integration is implied by W28.

## W29A — provider quota contract and operational prerequisites
W28 passed 48534109961, including Chrome widget runtime and compiled-bundle HTTP checks. Offline phase accepted, not deployment. Direct dashboard Pro tier confirmed at 7500 requests/day; official public plan lists 300/min, subject to actual account response. Direct dashboard quota resets at 00:00 UTC, not local Rome midnight. Official terms and docs: https://www.api-football.com/terms ; https://api-sports.io/sports/football ; https://www.api-football.com/documentation-v3 . Terms allow projects but do not grant publication licenses or third-party rights; private authorized scope still to be verified. No screenshot or credentials stored. Add a pure Node server-side quota-header parser and conservative single-request admission contract, with verified fresh same-day provider observation, 1500 reserve, 1500 web cap, 6000 aggregate cap, 240 aggregate/min and 6 web calendar/min ceilings, respecting lower observed minute limits. Reject unverified shared ledger; outstanding/unobserved requests deducted conservatively. This is not a shared ledger, atomic reservation, authenticated transport, or provider integration. Existing iOS and proxy remain untouched; cannot enforce cross-client budgets until all consumers are accounted for. No real API calls, new resources, DB, service changes or deployment. CI pending. Next gate: authorize isolated private non-production read-only integration and verify rights, hosting and actual quota attribution. No costs without separate approval.

## W29B — unregistered protected calendar adapter candidate
W29A passed 48535418971. Add a disabled-by-default server-only adapter using injected authorization, data-rights check, shared read-or-atomic-reserve broker, and transport. Restrict to a seven-day Rome window and fixed web /fixtures query, validate cache expiry and provider payload/headers, recheck access before dispatch and delivery, finish one reservation even on failure, no retries or fallback. Broker and transport are fictional test dependencies only, not implemented for real services. Tests cover refusal, shared cache hit, successful single request, expired lease, provider failure and invalid payload. The broker still must implement shared durable accounting for all consumers, secure session authorization, bounded cache, atomic dispatch and failure quarantine; a lease is not proof of production readiness. No runtime route, provider calls, credentials, data, services, production or iOS changes, deployment or spending. CI pending. Before actual integration verify rights and select/authorize an isolated private HTTPS host and shared broker architecture. Do not send real requests until these gates are met.
