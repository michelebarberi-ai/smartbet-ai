# Build 92 — Evolution AI / Scientific Validation

Baseline: release/b91-testflight, commit dfd9c35971f48036ed1b4ff317be47678ea170b0 (authorized iOS workflow 48167193063 succeeded). Never modify baseline, main or web branches. No deployment, new paid service, or TestFlight authorization in this branch.

## Step 01 — Audit and safety boundary
- SmartCore: data-driven but StatisticsEngine.calculateProbabilities uses five fixed 1X2 vectors; goal estimates use aggregate recent goals without explicit opponent adjustment in the reviewed candidate.
- Diego: distinct dossier-driven engine; contextual strength adjustment has shadow diagnostics. Audit actual release call paths before changing behavior.
- Third brain: reuses parent expected goals; not an independent forecast. Replace with own pre-match inputs and phase-based simulation, validated against actual outcomes.
- Meta: dependent ensemble by design; autonomous judgment and memory, never count as a fourth independent vote. Preserve shadow restrictions until prospective validation.
- Existing adaptive reports, local opt-in calibration, candidate calibration and walk-forward service are foundations; inspect and reuse instead of duplicating. No claim that training has succeeded or that sufficient observations exist.
- Issue #18: opponent strength, input comparability, provenance and API throttling coverage remain audit targets.
- Quote Lab remains a separate research track; odds never determine sporting model probabilities or calibration.

## Ordered implementation gates
01. Preserve baseline, audit and regression CI.
02. Temporal validation infrastructure: immutable pre-kickoff snapshots, timestamped outcomes, leakage-free rolling splits, baseline Brier/log loss, coverage, calibration and sample sizes.
03. Separate per-engine versioned memories, original forecast vs outcome, error categories, candidate parameters, provenance, immutable historical records.
04. SmartBet: opponent-adjusted ratings and continuous calibrated sporting probabilities.
05. Diego: independently sourced factual context (lineups, rest, standings, tactics where available); unknown facts remain unknown; evaluate incremental benefit of context.
06. Simulator: own estimated inputs, time-phase transitions, score-state changes, deterministic seeded reproducibility; validate distributions before adding player-level detail.
07. Meta: independent evaluation logic, dependent aggregation, disagreement and abstention, measured error correlations.
08. Controlled adaptive updates: candidate vs frozen baseline on unseen chronological data; minimum evidence, uncertainty, reversible versioned parameters; no automatic live promotion without approved validation policy.
09. Risk, confidence, value and explanation audit; separate descriptive uncertainty from sporting probability; no bookmaker-price inputs to sports model.
10. Admin AI Learning Center with observed counts, version and validation status; never fabricate metrics.
11. Separate Historical and Intermarket validation; no sports model contamination.
12. Full regression and scientific comparison against B91; no TestFlight without explicit owner authorization.

## Per-step acceptance
Each step has a commit and green regression checks before advancing. New statistical functionality also needs focused tests and out-of-sample evidence; CI success alone is not model validation. If data are unavailable, record the blocker rather than fabricate data or enable candidates. Use free existing infrastructure only. Keep UI and existing features unless explicitly agreed. Step 01 documentation and baseline branch creation are completed; regression status is pending.
