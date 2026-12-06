# Build 85 — device feedback, development only
Base preserved: release/b84-testflight, 1cc63f91cb9a49cdc157d8d4d41f8d576f49dc75; upload verified successful.
- Smart Score: select future NS (or future valid timestamp with missing status) before expensive pre-analysis, deduplicate by fixture ID, recheck before/after analysis and opening detail, prune expired cards every 30 seconds; live remains separate. Apply status rule to Analisi Partite and Combinazioni. No retrospective pre-match forecast.
- Personal coupons: individual 1/X/2 from Smart Score, markets from analysis detail, individual observation markets and alternatives, expanded engine catalogs and first/second half panel. Preserve provenance and actual numeric probability only, no fake odds. Experimental picks explicitly manual and uncalibrated; they do not enter official selection or learning. Current save flow keeps duplicate and same-fixture warnings.
- CAF Champions League displayed as AFRICA instead of EUROPA.
- Tests added for fixture eligibility and CAF; existing experimental UI test updated for new explicit save behavior.
- Remaining: CI, full audit of all secondary cards and unquoted previews, review of result settlement coverage and device usability. Verify actual latency and API usage on iPhone. No TestFlight upload until full validation and authorization. No new server or paid services.
