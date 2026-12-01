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

- [ ] Freeze source/binary/lock/toolchain. Run balanced10KB/100KB/1MB total/stage cohorts without concurrent builds/tests; retain unaccepted raw runs.
- [ ] Audit each interval/sample and source/raw identity; positive/corrupt/replay/stale regressions. Publish causal limits and remaining Phase8 work. Full suite GREEN; commit evidence.

## Task4 — review and integration

- [ ] One fresh full-range review; one Important/Critical RED→GREEN/full-suite fix pass; collect all rulings/minors.
- [ ] Commit/push/draft above31; verify exact-head six CI jobs/new steps and record outcomes in PR after last source commit. Collect decisions and remove only target/phase-08-native-cpu-wait.
