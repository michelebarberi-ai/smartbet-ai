# GoalVdLine Web — W01 (private feasibility)
Base candidate B88 ce5a272; independent feature/goalvdline-web-preview branch. B87 stable and mobile release workflow untouched.
## Product
Initial private browser app, responsive desktop/mobile, reuse domain logic from Flutter where compatible. A public informational landing page is a separate later deliverable. First screens: calendar and read-only statistical dashboard / Quote Lab; extend existing modules after compatibility, security, provider and legal reviews. Local mobile records are not automatically synchronized.
## Gates
1. Compile only with dummy environment, no artifact publishing, no hosting or live calls. Audit native-only dependencies, Flutter web storage, asset configuration, UI layout and browser navigation.
2. Before networked preview: audit all bundled assets, hardcoded credentials and debug/admin routes; secrets stay server-side; authenticated API, origin policy (not a substitute for auth), per-user limits, shared cache, bounded provider quotas and no production writes. Private access and separate data; no weakening of mobile controls. Use synthetic data until authorized. No real API key in web bundle.
3. Before any public launch: validate data publication/storage and logo rights with providers, Italian gambling advertising rules, privacy/GDPR and account security. No bookmaker affiliate ads, payments, or betting execution in scope. No claims of validated predictive advantage. No public release without explicit approval.
4. Costs: static hosting $0 within included limits; no new services or spending during W01. Existing backend/API not assumed to have capacity. Domain optional and not purchased. Measure traffic/caching, runtime costs, account/DB capacity before expansion; separate decision for each paid upgrade.

## W02 — isolated responsive shell
W01 full app web compilation passed (47814344970). W02 uses a separate main_web_preview.dart entrypoint, no mobile startup or API calls. Navigation rail on desktop and drawer on mobile, dashboard, calendar, Quote Lab, engine cards, history and settings empty states; tests for desktop/mobile. No deployment, no actual account or live data. Robots noindex is not access control. Next: review bundle assets and API/authentication boundaries before any network-enabled preview.
