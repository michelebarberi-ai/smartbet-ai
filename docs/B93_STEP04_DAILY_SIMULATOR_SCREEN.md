# B93 — Daily simulator, step 4: app screen

Step 3 passed Flutter analysis, all Flutter tests, backend tests and unsigned iOS build (run 49800847605), including the real 100,000-trial integration test.

The existing Results of the Day home tile is now Simulazione Partite AI and routes to GoalVdLineDailySimulatorScreen. The existing PredictionScreen source is retained for rollback, not called from this tile. The home menu count, other tiles and their routes are unchanged. No quote service, coupon creation, other brains or operational prediction fields are used in this new screen.

The user explicitly starts a daily run. The same MatchRepository calendar and ItalyScheduleFilter are reused, with Palinsesto Italia default and an option to broaden to all available competitions. One day can be chosen from today through six days ahead. The engine's domestic/NS eligibility is still enforced. Foreground progress and cancellation are wired to the existing service. Date or scope changes clear the displayed results; cancellation and errors are visible; underfilled batches report the actual count, without filling missing slots. A 45-second UI timeout protects against a slow calendar response (the transport request may finish later).

The screen uses the existing navy/emerald palette, compact match reports, exact FT and HT top-five distributions (with remaining mass), 1X2, other supported events, mean goals/shots on target, six interval probabilities/means, evidence counts and a clearly marked single illustrative replay. Percentages are estimates, not guaranteed match outcomes. No new dependency or paid service.

Tests cover routing, explicit start, report rendering, expandable details, underfilled results, scope toggle and cancellation. The simulator still needs persistent forecast/result comparison; live coverage and on-device visual review remain unverified. No version bump, production deploy, code signing or TestFlight upload.
