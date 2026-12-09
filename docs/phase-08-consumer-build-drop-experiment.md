# Prospective consumer/build/drop experiment

Baseline diagnosis completed on 2026-12-09 KST at source
5633f097317d0b7155ffd88d0ad8a96b1c49f1d6, before candidate implementation.
Twelve captures, 16 windows each; build CPU sums are 328.125/406.25/328.125ms
(1MB) and 3984.375/4078.125/4140.625ms (10MB). Drop sums are
156.25/125/140.625ms and 1109.375/1156.25/1140.625ms. Per-window CPU is
quantized; work wall and observer wall are retained, not equated to exclusive CPU.

Candidate hypothesis: when an End event repeats the already checked matching
Start byte range, reuse its TextRange instead of repeating UTF-8 boundary and
size conversions. All nonmatching End ranges still take ordinary validation;
invalid-range precedence, tag mismatch and unbalanced fallbacks must remain.
Build is the larger measured phase; this does not establish boundary checking
as its dominant instruction-level hotspot. One experiment will test the claim.

Freeze before comparison: ordinary CPU 48 (2 sizes x parse/constructor x 3 ABBA
cycles), stages 48 (2 sizes x build/drop x 3 ABBA cycles), controls14 (7 other
fixtures x two variants), resource36 (9 fixtures x allocation/growth x two
variants). Total146 comparison captures, separate from12 diagnostic captures.
Order is CPU, stages, controls, diagnostics. One warmup;16 iterations for parse,
stages and controls,32 for constructor,1 for resources; growth has no warmup.
The original frozen schedule and CSV determined these counts; this prose correction
does not change any measurement or require a rerun. No other candidate,
retuning or pooling. Failed attempt bytes stay archived; recovery uses a fresh
suffix directory with explicit sequence and exclusion records.

Acceptance: ordinary parse >=3% median paired CPU reduction at BOTH sizes and
>=2/3 favorable cycles each; constructor median nonregression and >=2/3 wins.
Nine semantic/source proofs, request counts, requested bytes and independent
retained backing quantities must not increase. Stage CPU is diagnostic only.
Record all six CPU/wall/peak metrics and all positive deltas. If any gate fails,
restore the runtime candidate exactly to the diagnostic baseline; keep only the
measurement tooling, tests that still apply, and the rejected-candidate evidence.
