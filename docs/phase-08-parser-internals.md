# Phase 8 parser initialization and event decoding

Slice 06 follows [parse/projection attribution](phase-08-parse-projection.md), above draft PR #24 / `1e9cee7`. It adds deeper parser diagnostics, an independent same-process kernel comparison, borrowed event materialization, and optional input-sensitive vector scanning. Default scanning remains scalar: vector initialization gains on a million-scalar line came with mixed-document costs. The proposed stack remains unmerged; these are Windows headless measurements, not native input-to-display latency.

## Source and instrumentation

The preceding lock resolves **pulldown-cmark 0.13.6**; the manifest's compatible lower bound was 0.13.4. The licensed in-tree copy pins exactly that existing version. Its MIT license, upstream commit `014b61d38d235f382935bb676bab872b7680afa2`, original manifest and original-file hash inventory are retained in [vendor provenance](../vendor/pulldown-cmark/MDEDIT-PATCHES.md). The original crate SHA256 is `3db2be46835f013dd3f4fa7f5f7402c537787b54ebb6fe2b94bbdd7e2669bb7b`. Only four original files change; new diagnostics/tests are separate. This adds a maintained fork, with the untouched registry package as a dev-only oracle, rather than a version upgrade.

Opt-in `mdedit-markdown/parser-internals-profiling` enables the preceding **buffered** parse diagnostic plus bounded aggregate vendor records. Constructor metrics are `init_total`, `init_setup`, `block_scan`, `line_scan`; decoder metrics are `event_next`, `inline_pass1`, `emphasis`, `emit_event`. Each carries nanoseconds and invocation count. Constructor and decoder phase boundaries associate them with the outer parse/warmup/sample. `parser-mode` identifies scalar versus vector preference in current producers. There is no per-event stderr output, but aggregate timers do run frequently. Arc/Mutex instrumentation retains Send; the original tree already contains Cell and is not Sync. Default execution has no profiling clocks or logging.

Metrics are **nested inclusive observations**, not additive exclusive CPU costs. `event_next` includes recursion and terminal calls, and includes overhead of its nested timers; event collection includes buffer growth and parser destruction. Featured parsing changes allocation/interleaving and traverses structural statistics. Its numbers cannot estimate streaming parser substage latency or feature overhead by subtraction. Mode logging is outside init_setup/line_scan; outer/total diagnostics include bookkeeping and marker costs.

Instrumentation-only source: `470ac5e0c24f5f65c395095ae3a9274c0923beeb`. The 10 MB edited diagnostic recorded:

| Metric | ms | Invocations |
| --- | ---: | ---: |
| Initialization total | 386.8958 | 1 |
| Block processing, inclusive | 323.9232 | 732,752 |
| Line scanning, nested | 141.4946 | 603,442 |
| Event next, inclusive | 645.1921 | 2,931,005 |
| Event materialization, nested | 158.0518 | 2,844,798 |
| Inline pass, nested | 43.1793 | 129,309 |
| Emphasis pass, nested | 16.7881 | 129,309 |

This selected scan dispatch and event materialization, without rewriting Markdown grammar, delimiter state or introducing revision caches.

## Implementation and default selection

- A private `Parser::current_event` borrows the current Item and records its source range before advancing the tree. Both iterator forms share it. Existing allocation take operations still move owned metadata; the intermediate Item clone is removed. The compiler may already elide some copies, so source-level clone removal alone is not a speed claim.
- Optional **`mdedit-markdown/parser-vector-scans`** activates the upstream x86_64 SSSE3 implementation and its existing runtime scalar fallback. Non-x86 targets keep scalar code. The new dispatcher uses safe Rust only; upstream unsafe intrinsics are retained unchanged.
- A vector-preferred scan first examines at most eight bytes with the original scalar callback rules. Short cells/lines can finish before entering the backend. A per-parser decision samples at most the first 4 KiB: fewer than 32 sampled bytes per CR/LF byte plus one selects the original scalar loop. This is a bounded performance heuristic, not a parsing decision; CRLF is deliberately conservative, and a prefix can miss later performance opportunities.

Work tests observed **640 → 0 backend entries** for 128 short tables and **128 → 0** for short plain lines while retaining dispatch for a long Unicode line. A direct vector-preferred short scan tests the eight-byte bypass independently, so the density policy cannot hide a broken bypass. All-byte/options/start/skip/break traces and 0–64-byte tails match the independent scalar path.

The simple SIMD/helper candidate is `c515abe`; its same-process benchmark is `15d4ec4`. Prefix-only source is `25f29f3`; density selection is `c084462`. Their unfavorable and favorable data are retained. Since mixed initialization still regressed with density selection, final default builds leave vector scanning disabled and retain borrowed materialization. Vector scanning is an explicit developer opt-in, not an editor UI setting.

## Measurement scopes and results

Machine: Intel i5-3570, four logical processors, Windows runtime 10.0.26200, Rust 1.90 MSVC. Existing pipeline fixtures/layout/Obsidian policy and insertion of ASCII `x` at source zero are unchanged. All cohorts are serialized after compilation, without process affinity or power isolation. The normal registry/vendor source-replacement control used 1 MB/no-layout, one warmup/five samples: parse medians 54.4103/53.2595ms with overlapping ranges and all 189 metadata rows equal.

The initial separate-process candidate comparison was unstable: 1 MB parse 53.5530 → 98.4296ms, 10 MB 593.9806 → 994.1812ms, with unchanged stages also varying. ABBA confirmations retained medians 69.9500 / 64.7465 / 65.2809 / 60.1170ms. These data do not prove a causal improvement or regression in the whole editor call. They remain visible in the archive rather than being discarded.

The added **normal release kernel example** alternates original and vendor first-position exposure within the same process, on the same existing borrowed, edited string and Obsidian mask `0x8D9E`. It separately times construction and offset-event collection, compares event count/digest for every pair, and excludes document source copying, syntax construction, projection and layout. Collection allocates a Vec and includes parser teardown; this is not the streaming consumer's exclusive decoding cost. Hashing is outside timed calls and inside process totals.

Accepted default source **`cfbdddf25f5d5a0ded587389b717456092580794`** uses scalar scans and borrowed event materialization. Kernel observations use two warmups/ten counterbalanced pairs, except 10 MB with zero warmups/two pairs. The last columns are medians of individual paired ratios, which need not equal ratios of the preceding medians.

| Fixture | Init original / default ms | Collect original / default ms | Paired init ratio | Paired collect ratio |
| --- | ---: | ---: | ---: | ---: |
| Mixed 10 KB | 0.3286 / 0.3132 | 0.4145 / 0.4113 | 0.9657 | 1.0008 |
| Mixed 100 KB | 2.3346 / 2.3216 | 2.6380 / 2.5598 | 0.9919 | 0.9613 |
| Mixed 1 MB | 21.4487 / 21.5753 | 30.3955 / 29.9100 | 1.0075 | 0.9836 |
| Mixed 10 MB | 207.8238 / 204.4833 | 291.2298 / 266.3366 | 0.9839 | 0.9170 |
| Million-scalar line | 1.5427 / 1.5857 | 0.0488 / 0.0496 | 1.0363 | 1.0128 |

The normal default 1 MB/no-layout ABBA confirmation recorded A1/B1/B2/A2 parse medians **55.7643 / 54.7365 / 52.8370 / 54.0116ms**, with respective ranges 55.0491–57.8062 / 52.4282–61.7766 / 51.8610–54.4569 / 53.7045–54.7138ms. These are modest changes on a drifting host, not a universal or statistically established improvement. Small/control kernel rows can regress.

Separate-process **normal editor pipeline** edit observations against the instrument-only scalar control are retained below. Mixed 10 KB–1 MB and the no-layout line use one warmup/five samples; 10 MB uses zero warmups/one sample. These include document copying and syntax construction, unlike the kernel.

| Fixture | Parse before / default ms |
| --- | ---: |
| Mixed 10 KB | 0.5882 / 0.5806 |
| Mixed 100 KB | 5.0684 / 5.0864 |
| Mixed 1 MB | 53.5530 / 53.7884 |
| Mixed 10 MB | 593.9806 / 627.6135 |
| Million-scalar line | 3.9389 / 4.1664 |

Thus the current pipeline cohorts do **not** demonstrate an overall editor parse speedup. The unchanged 10 MB projection stage also varied 650.7892→744.2108ms. Whole-child normal runtime was 8.2978→8.2683s, with observed working-set peaks 855.3→854.5 MiB; diagnostic runtime was 10.8954→10.7342s, peaks 862.8→862.8 MiB. These OS samples span all child work, not exact heap attribution or per-stage memory. Featured 10 MB edit `event_next` was 645.1921→601.2098ms and nested `emit_event` 158.0518→146.5681ms, while `init_total` was 386.8958→392.6179ms. These inclusive, instrumented observations are separate from the normal timings above.

Optional vector-enabled c084 kernel observations below compare the same process's original scalar parser and vector candidate. Small/control rows have two warmups/ten counterbalanced pairs; 10 MB has zero warmups/two pairs. Values are per-variant medians; raw paired ratios/ranges are also archived.

| Fixture | Init original / vector ms | Collect original / vector ms |
| --- | ---: | ---: |
| Mixed 10 KB | 0.3364 / 0.3543 | 0.4237 / 0.4141 |
| Mixed 100 KB | 2.3161 / 2.6156 | 2.6471 / 2.6509 |
| Mixed 1 MB | 22.2540 / 24.3673 | 32.4006 / 31.6450 |
| Mixed 10 MB | 213.0007 / 233.9809 | 314.5249 / 276.4083 |
| Million-scalar line | 1.8102 / 1.1187 | 0.0532 / 0.0533 |

The paired vector/original initialization ratio is 0.6206 on the long line, but 1.0635–1.1037 on mixed fixtures. Large collection's paired ratio is 0.8852 with only two observations. This motivates the opt-in default selection; these historical c084 binaries enabled SIMD unconditionally, so their results are not default behavior in the final manifest. Neither per-variant medians nor paired ratios establish tail latency or statistical significance.

## Semantic and extraction gates

Full syntax snapshots match the untouched upstream parser across **1,024 generated/dialect cases**. Another **512 event-stream cases in both iterator forms** compare complete Debug values/ranges and exhaustion; callback arguments, order, results and early drop match. Existing malformed-event tests retain first fallback/consumption, and full projection reference comparisons retain reveal/style/widget/map semantics. Existing Send traits are checked on both original and vendor. No normal frame in the completed pipeline fixtures used raw fallback.

Range, SIMD-mask, prefix-bypass and density-choice mutations each caused assertion failures before restoration. Wall-clock thresholds are not CI tests. Default and all-feature workspace suites each passed **320 tests, 0 failures, 1 ignored**. Standalone vendor scalar/SIMD diagnostic suites passed **63/72 tests**; vector-only markdown checks passed 95 tests. Workspace/vendor fmt, all-target check, default/all-feature Clippy with warnings denied, all-feature rustdoc with warnings denied and three public examples passed. PowerShell regression suites passed **22 new aggregate + 21 generic + 7 legacy extraction cases**. CI adds parser diagnostics, optional vector and vendor checks on Windows, Linux and macOS, with the extractor regressions on Windows.

The [aggregate extractor](../scripts/extract-phase8-parser.ps1) validates phase IDs/order and every completed outer call including warmups, preserving completed metrics in interrupted open outer parses. Known pending phases have conservative censors; torn numeric records do not invent durations, and unknown beginnings do not invent identities. Tests cover complete/open phases, missing warmups/metrics, changed IDs, early drop, negative aggregates, mixed prefixes and complete begins without newlines. A real before-binary/10 MB/no-layout control requested a 1s deadline; observed startup/stop-inclusive termination was 1.927s, retaining complete initialization and a known censored decoder with no decoder metric durations.

Independent review found two Important collector defects: a torn later outer marker or `dropped` status could reject earlier complete observations, and partial aggregate metrics could enter completed-sample medians. Regression tests reproduced both before the fix. Valid interrupted final prefixes now retain preceding results without inventing a new identity; raw partial rows and their censors remain available, while only segments with a confirmed `complete` end enter aggregate summaries. A completed initialization still contributes when its decoder is dropped. The archive audit follows the same censor exclusion. These changes do not alter the measured parser binaries or archived numeric observations.

The [portable archive and reproduction commands](performance/2026-11-29-parser-internals/README.md) retain **56 cohorts / 84 unique fixture CSVs**, all trial identities, both new lock snapshots, raw stage logs and derived summaries. The audit recomputed **1,227 outer / 486 internal summary groups**, checked **380 completed outer/internal associations including warmups**, and matched **10,764 metadata rows / 1,216 diagnostic work-count rows**. It produced 1,219 timing comparisons and 336 paired kernel stage observations in 40 groups, preserving the one actual censored vendor phase. The audit regenerates derived collectors from raw logs; it does not rely only on precomputed summaries.

The new collector always writes a fresh censor header, avoiding stale derived output for this subsystem. The preceding generic collector's in-place replacement limitation remains deferred, as do default-debug extension profiling literals/enumeration and the prior report's overbroad closure-removal wording. Three additional review findings remain Minor: a malformed orphan initialization before a later outer stage is not rejected, focused scanner traces omit independent subscript/superscript flag branches, and the portable audit does not assert the recorded process-guard values. The current scanner agrees with upstream on inspection and broader full-value tests remain active; the archived actual guards match the stated protocol and all cohort identities are retained. These are deferred validation/coverage gaps, not guarantees for future malformed inputs. Fresh cohort directories avoid stale artifacts; default release execution has no internal timing markers. Digests are streaming source/toolchain-specific FNV-1a diagnostics, not cryptographic proof, public serialization or cache keys; full-value oracles supply the semantic evidence.

This slice does not finish Phase 8. Whole-call stability, remaining parser/consumer allocations, giant-line shaping/wrapping, native styled/widget layout, GPU/presentation, IME/accessibility and exact heap attribution remain distinct measurements. It does not freeze a 1.0 API or merge the proposed stack.
