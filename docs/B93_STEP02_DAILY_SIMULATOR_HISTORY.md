# B93 — Daily simulator, step 2: evidence acquisition

Step 1 passed Flutter analysis, all Flutter tests, backend tests and unsigned iOS build (run 49407323871).

This step adds a foreground, dependency-injected collection service. It reuses the existing B92 cache, fixture feed and rate-limited provider proxy. If five candidates already qualify, it makes no additional calls. Otherwise it uses the provider-reported season, prioritizes competition/season groups with more uncovered upcoming fixtures, and prefers historical matches covering the smaller team samples. It requests up to six season listings and twelve detail batches (at most twenty IDs per batch and two batches per league/season group). The service can be cancelled between requests, stops on provider cooldown, and reports request counts and failures. Only actual, matched, completed fixtures with valid shots on target are put into the shared evidence cache; entire score-only seasons are not imported. The selector ranks all eligible fixtures against the evidence collected by cutoff.

Limits: the selected five are the best-covered in the actual available evidence, not necessarily the best-covered across every provider record. If the daily cache and quota-limited evidence yield fewer than five candidates, the result must surface that shortfall. No guesses for missing season or shots; no odds, other model predictions, paid service, new deployment or background job. Provider live coverage remains to be verified on device. The existing screen is not yet changed and no new simulator run/forecast memory is wired here.

Tests: bounded batches and cache reuse, strict identity validation, missing season, quota cap, failure/cooldown and cache-only path.
