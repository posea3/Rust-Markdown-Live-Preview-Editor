# Phase 8 interactive latency implementation plan

> Use the IME lab entry point for native acceptance. Do not compare this data to the legacy arrow log or windowless CPU cohorts.

**Goal:** Establish a repeatable input-event-to-frame-submission baseline before selecting any production performance change.

**Architecture:** Feature-gated IME lab tracer captures bounded, numeric-only records and writes them after the session. The generation sampled at redraw is acknowledged only when the renderer calls present. Retain coalesced, unchanged, unsubmitted and overflow information. Korean preedit and commit are separate; no raw keystrokes or document text enter the report.

- [ ] Add regression cases for failed surface attempts, superseded generations within one revision, no-op input, and capacity cutoff.
- [ ] Add the bounded recorder and percentile reporting. Keep elapsed wall-time labels separate from CPU and display visibility.
- [ ] Hook the native event and successful present path, opt in to the existing 100 KB/1 MB fixtures, and verify an uninstrumented build still works.
- [ ] Validate the feature and default builds on CI, and create a supported Windows way to run the fixture on a real desktop.
- [ ] Run repeated Windows Korean IME sessions and collect memory plus event counts before suggesting a bottleneck. Verify macOS independently. Step through a subset with a display trace only if claiming physical screen visibility.

Keep the baseline on a dedicated branch from main. PR #46/#47 and production parsing stay untouched. Do not claim a speed or RAM win from instrumentation.
