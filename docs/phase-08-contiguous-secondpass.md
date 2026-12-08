# Phase 8 — contiguous nodes and second-pass CPU

This slice follows the reviewed Obsidian integration [PR45](https://github.com/posea3/Rust-Markdown-Live-Preview-Editor/pull/45)
at main `51437a285c77dbcb9a8f33f7a57cbb1684417b51`. The correctness PR passed
six exact-head push/PR jobs; integrated-main CI is a separate delivery check.

## Capture admission and failed-start identity

`capture-phase8-growth-copy.ps1` now validates StartSequence against the selected
group's1..count before inspecting build/output/profiler paths or taking a lease.
Zero, negative and count+1 indices reject for all four groups; first/last valid
indices retain the full exported schedule. The20-case regression exercises the
actual entrypoint and bounded helper.

Run IDs remain unique for every attempt. A positive PID and creation time acquire
a process-lifetime identity; multiple uncreated0/0 failed starts and incomplete
failed-start provenance remain separate attempts. Successful unknown and negative
process identities, duplicate run IDs and duplicate real lifetimes still reject;
reused PIDs with different creation times remain valid. Eight identity cases pass.

All137 growth/copy models and the prior1576-raw-file canonical audit pass. No raw
source/environment/process/profile bytes or numeric comparisons changed; only
current-tool certificates were repinned. Root lockA05 is preserved.

## Performance work

The corrected integrated main is the new baseline. Contiguous node access,
event/second-pass consumption and consumer/drop costs will be distinguished
before a prospectively gated candidate is chosen. No new CPU improvement is
claimed by the capture admission/identity corrections.
