# Phase 8: interactive edit latency

This is an opt-in **IME Lab** benchmark, not an editor optimization. It compares real native input categories independently on the same 100 KB and 1 MB synthetic fixtures used by earlier Phase 8 experiments. It does not alter regular editor builds or depend on PR #46/#47.

## Windows run

Use a fresh output directory and a release build:

```powershell
cargo build --release -p mdedit-ime-lab --features interactive-latency
pwsh -NoProfile -File ./scripts/profile-phase8-interactive.ps1 -Fixture mixed-100kb
pwsh -NoProfile -File ./scripts/profile-phase8-interactive.ps1 -Fixture mixed-1mb
```

From a Windows CI artifact, pass the included `mdedit-ime-lab.exe` to the included PowerShell runner, or leave `-Executable` omitted if next to the script. The script modifies only the child environment and writes to a new report directory.

1. Keep OS/IME, monitor, DPI, window size, backend and presentation mode fixed. Temporarily use only the fixture lab, not a vault or personal document. Start with a warm-up **process** and do not pool its samples.
2. In each measured process, type in the first paragraph (caret starts before the bold word). For the Korean run, use installed Korean IME, enter `한글 입력 테스트` repeatedly with a steady cadence and finish compositions with Space. Test arrow-key movement, wheel scroll and plain ASCII in separate controlled blocks or separate processes. Do not paste or use scripted WM_CHAR as evidence of Korean IME.
3. Repeat at each size under the same conditions. Aim for at least 100 submitted observations per relevant category and retain all counts. Do not compare p95 across runs if coalescing, overflow or no-present rates differ materially. Compare paired runs, not a pooled trace from different machines/conditions.
4. Close the lab normally. Keep `latency.csv` and `process.json`; no document content is needed. The memory record distinguishes peak process working set, largest sampled working set and largest sampled private commit (not resident RAM). The CPU sample is whole-process, not exact UI-thread CPU.

On macOS the same feature can run with only the Rust trace, e.g. `MDEDIT_INTERACTIVE_FIXTURE=mixed-100kb MDEDIT_INTERACTIVE_TRACE="$PWD/interactive-mac-100kb.csv" cargo run --release -p mdedit-ime-lab --features interactive-latency`. A separate macOS memory measurement is required.

## Reading the trace

- All timestamps are monotonic nanoseconds relative to the capture. `handled_ns - input_ns` measures event handling **wall time**, and `present_request_ns - input_ns` measures the application interval up to wgpu presentation request. Neither measures scan-out, the OS-to-app queue, nor exact CPU; use a display trace or camera for physical visibility.
- `redraw_ns` records the start of the matching render, not the display clock. Failed surface acquisitions are counted as redraw attempts, not successes.
- Korean preedit, preedit clear and commit have distinct labels. A generation can change without a document revision. Intermediate changes hidden by a later generation are `coalesced`; untouched inputs are `unchanged`; pending at close is `unsubmitted`. No fabricated timing for any of these. Resize/focus or unmeasured edits may coalesce earlier input.
- Summary fields are `kind,submitted,coalesced,unchanged,unsubmitted,p50_ns,p95_ns`. p95 remains empty until 100 submitted events of that kind. Report the count with every percentile and retain the overflow count; an overflowed trace is diagnostic only. There is no per-event console or disk write, and the trace never records input text, filenames, clipboard data or document content.
- Start with handled-vs-redraw-vs-present attribution; add named stage instrumentation only where the baseline identifies a blocker. No optimization is accepted by this branch.

A hosted test or automation-driven ASCII smoke does not substitute for a native Windows/macOS Korean IME run.
