# B93 — Daily independent simulator, step 1

Base: the exact B92 release tree. No version bump, production deploy or signing.

The old PredictionScreen combines odds, statistical and dual-engine outputs. Its eventual replacement must use only GoalVdLineAutonomousSimulator. This first step introduces a deterministic evidence-based selector and tests; no UI route has changed yet.

Eligibility: not started, domestic league, distinct valid IDs, explicit timezone, observed shots-on-target history with no conflicting rows, at least 20 league and 5 matches per team, at least one shot. Prioritize the smaller team sample, then total team sample, league sample, kickoff, ID. Default five; report fewer if insufficient. Ranking is evidence quantity, not a calibrated reliability probability. No odds or sibling scores, no extra API requests in this step.

Remaining: bounded history collection via existing quota/cache (test real coverage), independent service with isolate execution and immutable memory, halftime distribution across trials rather than one illustrative replay, UI and regression of other sections. The suggested broader quality weights are not yet implemented: injuries, lineups, real minute data and other fields are not inputs of the current simulator. No automatic TestFlight authorization.
