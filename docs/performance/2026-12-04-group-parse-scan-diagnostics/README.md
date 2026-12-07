# Retained group/parse/scan diagnostics

Thirteen attempts and131 payload files are independently pinned by
`scripts/phase8-group-parse-scan-diagnostics-inventory.json`: four baseline and
four candidate protocol3 probes, four completed native6 mapping smokes and one
logical fixture census. `catalog.csv` lists every outcome; `pipeline.log` retains
the complete capture command output. Frozen build logs, Cargo records, lock,
source manifests and environments are under`builds`.

The census ran as a filtered Rust test between instrumentation and candidate
commits, adding only its test at that point. Its source is retained in the
candidate commit; printed input digests/counts agree with measured protocol3
group/inline work. It is logical evidence and is excluded from CPU/allocator
verdicts. Probe and native results are also separate from the complete primary
24-process comparison. The canonical audit checks the fixed inventory and
outcomes before the primary pair. README is explanatory and excluded from raw
payload hashes.
