# Build 87 — Quote Lab hotfix
B86 release preserved at 07235f4. Research display accepts same-book pre-match feed snapshots strictly under 4h old (3h documented cadence + 1h tolerance); collection remains strictly under 30m. Prefer newest valid single-book tuple; no fabricated timestamps. Display feed timestamp, rejection reason and retry under existing cache/quota protections. On-device outcome and exact cause of 0/17 still unconfirmed; no server changes or upload.

- Release candidate 1.2.5+87; prior full regression green (47790372885), release version and guarded workflow prepared, final QA required before upload.
