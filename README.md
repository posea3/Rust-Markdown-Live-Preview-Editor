# Rust Markdown Live Preview Editor

A source-first, native Rust Markdown editing engine with Live Preview.

## Goals

- Pure Rust application/editor stack: no JavaScript, HTML, WebView, Electron, or CodeMirror runtime.
- Markdown source remains the canonical document.
- Reusable across multiple Rust applications rather than tied to a single host app.
- Native editing foundations first: transactions, position mapping, selection, IME, layout, then Live Preview.
- Windows and macOS are Tier 1 targets.

## Current status

- Phase 0: repository foundation — complete
- Phase 1: document/transaction/history core — complete
- Phase 2: selection, Unicode navigation, and grapheme-safe deletion — complete
- Phase 3: native input/IME lab — implementation complete; Windows/macOS Korean/Japanese/Chinese core IME acceptance passed
- Phase 4: Markdown syntax engine — core implementation complete
- Phase 5: Live Preview core — native Windows/macOS acceptance complete; Narrator/VoiceOver manual acceptance deferred
- Phase 6: Widgets — all six slices and [Windows acceptance fixes](https://github.com/posea3/Rust-Markdown-Live-Preview-Editor/pull/14) integrated; Windows/macOS native acceptance PASS, with fresh three-OS CI on integrated main (see [results](docs/phase-06-widgets.md#final-windows-native-integration-acceptance)); Narrator/VoiceOver remain deferred
- Phase 7: Extension API hardening — all six slices merged, including the [migration audit](docs/phase-07-compatibility-review.md) and deferred-action revision fix; integrated main `0df1961` passed fresh Windows/macOS/Ubuntu CI
- Phase 8: Large-document performance — Windows profiling through the [1 MB parse latency investigation](docs/phase-08-parse-latency.md) is measured in the proposed, unmerged stack. The preceding [canonical metadata and child storage](docs/phase-08-canonical-metadata.md) changes eliminate 129,308 allocation requests and request/retain 17,585,936 fewer bytes per 10 MB edited parse. CSV frame order is now numeric and deterministic. The historical adverse 1 MB timing remains unresolved; three tuning candidates failed repeated measurements, so no production CPU tuning or verified latency gain is claimed. [Remaining Phase 8/9 work](docs/phase-08-parse-latency.md#remaining-phase8-work) covers native CPU/wait attribution, background/incremental processing, viewport/layout caches, giant-line shaping and native validation/integration. Earlier [builder allocation](docs/phase-08-builder-allocations.md), [metadata ownership](docs/phase-08-metadata-ownership.md), [source/initialization](docs/phase-08-parser-init-allocations.md), [syntax storage](docs/phase-08-parse-allocations.md), [parser internals](docs/phase-08-parser-internals.md), [parse/projection](docs/phase-08-parse-projection.md), [extension](docs/phase-08-extension-hotspots.md), [projection](docs/phase-08-projection-hotspots.md), [mapping](docs/phase-08-indexed-mapping.md) and [baseline](docs/phase-08-performance.md) evidence remain linked.

Phase 3 includes a native winit + cosmic-text + glyphon/wgpu acceptance app, a framework-independent `mdedit-input` crate, shaped visual navigation, drag-selection auto-scroll, AccessKit text-editor semantics, semantic trace/replay, Windows DX12 startup diagnostics, macOS IME hardening, and the affinity-only horizontal caret-stop fix. Windows Korean/Japanese/Chinese and macOS Korean/Japanese/Chinese core IME acceptance passed, including macOS focus loss/refocus. The known first Korean syllable split immediately after switching the macOS input source remains an upstream `winit #3095` blocker; no editor-layer retry/queue workaround is carried. Narrator and VoiceOver manual acceptance are deferred to the later Markdown/Live Preview accessibility validation pass. Phase 4 adds a source-mapped Markdown syntax layer, project-owned semantic metadata, stable block identity, exact delimiter resolution, file-backed CommonMark/GFM/Obsidian compatibility fixtures, a generic extension scanner/merge layer, and parse snapshot reconciliation. An opt-in Obsidian compatibility scanner is included without making Obsidian behavior part of the core contract. Phase 5 now introduces the framework-independent `mdedit-live` projection/mapping foundation. The safe default keeps source visible; opt-in inactive concealment uses only delimiter ranges proven by Phase 4, structural source padding is tracked separately, Unicode-grapheme projected caret stops prevent hidden source offsets from consuming extra horizontal movement steps, nested reveal resolution opens only the most specific syntax layer being edited, projected hit-test/selection helpers map view-facing projected byte positions back to canonical source edges, and the reflow contract preserves a canonical caret anchor across projection/layout changes while leaving actual viewport state and shaping geometry to the native view.

## Run the native IME lab

Use Rust 1.90 or newer, then run:

```bash
cargo run -p mdedit-ime-lab
```

On Windows, the IME lab defaults wgpu to DX12 because automatic multi-backend startup produced a native access violation on the tested Intel UHD Graphics 630 system. Manual acceptance confirmed DX12 startup on that adapter. Advanced testing can still override this with `WGPU_BACKEND`; FIFO versus Mailbox was also tested and was not the cause of the former two-key horizontal caret symptom.

The lab remains available for Windows/macOS IME regression acceptance. Core Korean/Japanese/Chinese IME cases are accepted.

For the Phase 5 Markdown/Live Preview acceptance document, enable the built-in fixture:

Windows PowerShell:

```powershell
$env:MDEDIT_LIVE_PREVIEW_ACCEPTANCE = "1"
cargo run -p mdedit-ime-lab --release
```

macOS:

```bash
MDEDIT_LIVE_PREVIEW_ACCEPTANCE=1 cargo run -p mdedit-ime-lab --release
```

Set `MDEDIT_LIVE_PREVIEW_TRACE=1` when projection/reflow diagnostics are needed. Windows/macOS native Live Preview acceptance passed, including IME viewport stability and cross-line/cross-viewport arrow navigation. Narrator/VoiceOver manual acceptance remains deferred. See `docs/phase-05-native-acceptance.md`.

Development plans and architecture are maintained under `docs/`.

For implementing application-defined Markdown scanners, see `docs/phase-07-extension-api.md`. Run the public API examples with `cargo run -p mdedit-markdown --example extension_scanners`.

For view-owned widget/extension callbacks and source-visible fallback, run `cargo run -p mdedit-live --example host_renderers`. This command-capture example keeps native graphics, layout, hit testing, and editor actions in the host application.
