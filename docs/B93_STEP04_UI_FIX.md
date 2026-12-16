# B93 — Step 4 correction

Run 49806460018: backend and Flutter analysis passed. The full Flutter suite reported 1164 passed, 3 skipped, 4 failed; all four failures were in the new daily simulator screen test file. iOS build was skipped by the gate.

Flutter 3.50.3 asserted that opaque panel DecoratedBoxes obscure the ink of descendant ListTiles. Replace that panel with a colored, shaped Material, retaining the navy border/radius/padding and allowing switch and expansion feedback. No changes to the simulator, data ranking or other routes.

The details test also attempted a tap outside the viewport. The reveal helper now scrolls and flushes layout before checking actual hit-test visibility and tapping, including the nested illustrative replay. Tests remain enabled; no assertion or test is skipped.

Rerun the whole QA workflow (Flutter, backend and unsigned iOS build). No deployment, version bump or TestFlight authorization.
