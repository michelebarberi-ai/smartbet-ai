# B92 step 02 — Paired scientific validation, first increment

Reuses the B84 native paired snapshot and settled-outcome join. New pure research service reports binary Brier, clipped natural-log loss, signed calibration gap and ten reliability bins for each of the four existing engines. Compares on identical events against a smoothed historical-frequency reference (30 previously resolved events minimum), using strictly earlier outcome availability, not kickoff alone. All vs reference-paired counts and coverage are explicit. Conflicting eligible duplicate keys are excluded; identical duplicates count once.

No live path changed. This measures stored pre-match forecasts, not a reconstruction of past matches from today's form. It is not a full historical replay, does not prove independence or improvement, and has no closing-price or ROI data. The B91 simulator and Meta remain dependent. Real archive size, completeness, availability and coverage of fixtures without all four forecasts remain unverified. Next increment: versioned per-engine snapshot ledger and data replay audit. Existing historical joins and capture provenance need further review. No automatic parameter promotion.

Tests use synthetic fixtures only. CI required before proceeding.
