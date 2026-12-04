# Phase8 Native CPU/Wait Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: superpowers:executing-plans inline. One fresh whole-branch review at the end.

**Goal:** Resolve both deferred audit items and distinguish native editor UI CPU from non-executing elapsed time.
**Architecture:** Runtime/constructor validation; feature-only native scenario and interval client; owned Windows counter observer; strict portable collector and source-pinned report.
**Tech Stack:** Rust1.90, existing winit/cosmic-text/wgpu, PowerShell7.3+, query-only Windows APIs via observer C#.
**Spec:** docs/superpowers/specs/2026-12-01-phase-08-native-cpu-wait-design.md.

## Global Constraints

- Base32c1556; codex/phase-08-native-cpu-wait; existing checkout; inline/one final reviewer; draft above31; no merges.
- No dependencies/Rust unsafe/default SIMD/parser policy changes, global tracing, power or affinity changes. Preserve root untracked lock and old raw bytes.
- Native work uses the real UI edit/redraw/render/present path. Brackets/nested diagnostics are not exact scheduler or physical presentation traces.

## Review Focus

- Runtime failures precede TarReader use; constructor rows cannot be duplicated, reordered, truncated or reassigned while retaining valid aggregates.
- Feature-off behavior is unchanged; scenario respects real redraw/surface retries and never publishes a present that did not occur.
- CPU intervals bind to the owned client/original UI thread; process CPU never substitutes for UI CPU; quantization/IPC overhead is explicit.
- Warmup/sample/reset identities and nested scopes are complete; stale outputs, torn tails and replay never become accepted evidence.
- Native captures retain adverse/time-limited outcomes and distinguish total-only, stage totals and native/physical acceptance limits.

## Task1 — requested deferred audit fixes

Files: scripts/phase8-parse-latency-identities.ps1; new scripts/phase8-constructor-latency.ps1 and tests; Slice12 audit/README/current pins/derived outputs; CI.

- [x] Runtime-boundary and constructor membership/rotation/numeric/completion tests RED; old audit accepts changed constructor log RED.
- [x] Add7.3/.NET7 guard/docs, strict40-row parser and original log/source pins. Regenerate four summaries;21 LF/CRLF/runtime/constructor cases and29 full archive cases GREEN; ccc3eca committed.

## Task2 — native host and observer protocol

Files: examples/ime-lab/Cargo.toml; new src/native_profile.rs; main.rs/live_preview.rs probes; scripts/profile-phase8-native.ps1 and observer C#; scripts/extract-phase8-native.ps1 and tests.
Interface: unique run/PID/window/UI-thread handshake; acknowledged nested begin/end carrying wall ns/native cumulative counters; completed-sample identity; guarded process record. Publish derived evidence only after complete validation.

- [x] Rust config/scope/scenario and malformed-transcript tests RED;5 Rust model cases and18 portable protocol cases GREEN.
- [x] Implement feature-only scenario/probes, external CPU brackets and guards, busy/sleep/empty controls. Actual10KB total/stage window integration exits naturally;5 Rust model tests,20 protocol/C# cases,331 default/353 all-feature tests and default/native/all-feature Clippy pass. Commit before capture.

## Task3 — native evidence

- [x] Freeze sourcefd723d8/binaryDE52EE59/lock/toolchain. Run original12 balanced10KB/100KB/1MB cohorts without concurrent builds/tests; retain8native90s-censored runs. Add4balanced1MB1sample/0warm confirmations under unchanged guards (ledger ruling); all4complete naturally. Capture date2026-12-02.
- [x] Audit each accepted interval/frame and315source/13tool/128raw pins; retain8censored processes without timing promotion.11positive/corrupt/replay/stale cases and reported UI/direct-scope/gap/lifetime counter reconciliations GREEN. Report/native limits/remaining preparation regions published. Full suite331default/353all (2ignored each), native87, vendor63/72/1, static/examples/docs/PS compatibility GREEN; commit evidence.

## Task4 — review and integration

- [x] One fresh full-range review; eight Important findings fixed in one RED→GREEN/full-suite pass. Protocol2 producer89b7d30/frozen96CCCCEA;8complete corrected cohorts with320source/18tools/80raw pins,20reset presents/68contexts;35protocol/6provenance/24constructor/29old-archive/11legacy-native/11corrected-native cases GREEN. Rust331default/355all/89native and all static/vendor/examples/docs/compatibility checks GREEN. Five rulings and one deferred Minor collected.
External integration gate: commit/push/draft above31; verify exact-head six CI jobs/new steps. Its final outcome is recorded in the PR body after the last source commit, rather than creating a new source head to record that head's CI. Collect decisions and remove only target/phase-08-native-cpu-wait.

### Final review correction (protocol 2)

The single review found Important gaps in stage/CPU/control/lifetime validation, fresh capture/display binding, post-counter semantic boundaries, reset-present/caret/viewport proof, stale per-run output invalidation, executable provenance and the constructor test envelope. One RED→GREEN/full-suite pass addresses all eight. Preserve protocol1's original16 cohorts as exploratory; its restricted legacy reproduction accepts only the original byte-pinned raw manifest. Protocol2 uses a new producer and8 fresh cohorts:4small controls and4balanced1MB first edits. Do not pool protocol1/2 timings or promote the old8 censored multi-edit processes.

Protocol2 records actual caret/selection, physical viewport, scale, scroll and widget reservation identity before edits and after successful frames/resets. End acknowledgement precedes all semantic/reference checks. Fresh known-source/caret projection references share production projection rules and observed reservations, not the observed display/cache. Every Undo must successfully present and verify before another edit or done;250ms settling starts after that proof. Cargo compiler-artifact JSON supplies the executable path; formal captures require the hash-bound frozen producer manifest.
