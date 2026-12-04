# Retained source-edit diagnostics

These are retained development and bounded diagnostic outcomes, not a pooled
performance experiment. The separately gated CPU/allocation experiments are in
`../2026-12-04-edit-source-cpu` and `../2026-12-04-edit-source-allocation`.

`catalog.csv` identifies all 33 attempts: six unbound development probes,
seven initial baseline attempts, eight corrected baseline attempts, eight
same-binary candidate checks and four native protocol6 mapping smokes. One
development run deliberately rejects the wrong build kind. Initial baseline
attempt7 completed in the child but the parent reader rejected a false
one-allocation flatten assumption; the rejection is retained. The corrected
baseline reruns the complete bounded schedule, rather than replacing that row.

Development wire layouts changed while the opt-in diagnostic was being built;
they are retained verbatim and are not inputs to the current acceptance reader.
The frozen manifests bind the committed baseline/candidate/native producers;
the executables are not archived, and no bit-identical rebuild is claimed.
Native smokes cover edit/selection × total/stages at10KB, with one sample and
no warmup, twelve mapping proofs overall. They are not a matched native CPU
comparison for the new policy.

`raw.manifest.json` pins all267 retained raw/artifact files. It excludes this
explanatory README and itself. Main CI also verifies those bytes.
The validator independently requires the exact33 attempt identities/outcomes
and267 files from a fixed, checksum-bound inventory; an empty or trimmed supplied
manifest cannot omit failed attempts.
Earlier baseline attribution and the current same-binary stage breakdown have different
ownership/destructor placement; their stage times must not be pooled.
