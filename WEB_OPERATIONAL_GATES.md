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
