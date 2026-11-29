# Phase 8 editor parse allocation requests

Slice 07 continues [parser internals](phase-08-parser-internals.md) / draft PR #25 at `cbdd8e5`. It measures the actual editor `MarkdownParser::parse` path, including snapshot text preparation, streaming decoding/syntax construction and temporary teardown. Compact private metadata storage reduces retained Rust allocation requests and improves observed large mixed-document parse times, with explicit small/dense-input costs. The Phase 8 stack remains proposed and unmerged.

## Scope and instrumentation

`mdedit-ime-lab/allocation-profiling` installs the pinned optional **stats_alloc 0.1.10** System wrapper only in the headless example. It samples existing outer stages; the parser keeps its normal streaming path. Startup calibration observes a real retained/freed 4,096 byte buffer. `parse-allocation-profiling` also enables private streaming attribution: `source_text`, `parser_init`, accumulated iterator `decode_events`, residual `syntax_and_parser_drop`, `source_drop`, and their `total`. Events are consumed as before, without a Vec of buffered events. Detailed per-next snapshots perturb timing; bounded aggregate logging and a structural traversal happen after attributed totals, inside the featured outer call.

The six counters are allocation/deallocation/reallocation operations, allocation/**positive growth** bytes, deallocation/**shrink** bytes, and signed reallocation delta. The [pinned implementation](https://docs.rs/stats_alloc/0.1.10/src/stats_alloc/lib.rs.html) counts growth differences for reallocations, rather than every new buffer's full size. Counts are process-global, include any concurrent Rust allocator activity and are not transactionally sampled across fields. They exclude foreign allocation paths and allocator bookkeeping/rounding. Neither positive-growth totals nor signed deltas measure bytes copied; a realloc can stay in place. Net allocation/growth minus deallocation/shrink is a **net requested live-byte change**, not exact heap or a heap peak.

The residual syntax stage includes checked ranges, stack/child/metadata construction, destruction of yielded event values and parser teardown. Ownership can transfer across those boundaries: the stage that allocates a value need not be its final owner. The inner total is independently compared with the allocation-only outer parse; all 744 counter values match across completed calls, including warmups. Detailed timing cannot substitute for normal release latency.

Default library/release parsing contains no new counter probes, clocks or logs. Existing buffered/parser-internals features remain separately available; when combined, the new allocation path takes precedence over buffered tree construction. Measurements use only the documented feature sets, with scalar parser scanning throughout. No library-owned global allocator, unsafe client implementation, grammar change, revision cache or public parser API redesign is introduced.

## Attribution and selected change

Instrument-only source is `b99abc7ecef58da461ae9ab58389ecedd5adc563`. The 10 MB edited streaming parse recorded:

| Stage | Allocations | Reallocations | Allocation / growth bytes |
| --- | ---: | ---: | ---: |
| Snapshot text | 3 | 15 | 10,485,856 |
| Parser initialization | 43,109 | 32 | 243,500,832 |
| Iterator decoding | 43,106 | 10 | 7,366,099 |
| Syntax / parser teardown | 991,371 | 129,327 | 344,046,567 |
| Source drop | 0 | 0 | 0 |
| Total | 1,077,589 | 129,384 | 605,399,354 |

Syntax storage has 1,982,739 nodes,2,679,441 allocated child slots and301,720 nonempty metadata values. Each original node is128 bytes, including an 88 byte metadata enum even when absent. Child slots alone request342,968,448 bytes. This selected storage rather than speculative parser grammar/state changes. Snapshot flattening's growth and the243.5MB constructor path remain measured future work.

The candidate, **`0bbe19d5adc59b418639578af0b4d46ced74ece0`**, changes only the private `SyntaxNode` metadata representation: absent metadata allocates nothing; nonempty values own a Box. Nodes become 48 bytes on this toolchain/target. Metadata access remains `pub const fn`; explicit None remains canonical, owned clones keep their contents after the original drops, and a custom Debug implementation preserves the preceding field/value representation, including pretty output. Public metadata enums, ranges, children and syntax values remain unchanged.

This trades storage bytes for **more allocation calls**. Each nonempty value gains an 88 byte request, and an owned clone gains the corresponding Box allocation. AST retirement incurs the extra frees later in its owner's lifetime; those frees are outside the parse-return boundary. The normal whole-child runtime includes retirement and other untimed work.

## Whole editor parse observations

Windows 10.0.26200, Intel i5-3570/four logical processors, Rust 1.90 MSVC. Existing five corpus bodies, Obsidian flags/policy, source-zero ASCII `x` edit and base-text layout1000×700/SansSerif22/31px/Word/Advanced are retained. Every iteration creates a fresh document/cache/buffer; the font system is reused within a layout process. No-layout counters omit the layout/font system. Cohorts are serialized after builds/tests, with 90s/1.5GB guards and 200 ms untimed settle. Affinity/power are not isolated and pipeline order is not randomized.

Normal release edit parse medians:

| Fixture | Before ms | After ms | Samples each |
| --- | ---: | ---: | ---: |
| Mixed 10 KB | 0.5641 | 0.6048 | 5 |
| Mixed 100 KB | 4.8546 | 4.8660 | 5 |
| Mixed 1 MB | 53.3083 | 49.3860 | 5 |
| Mixed 10 MB | 645.4489 | 579.2381 | 1 |
| Million-scalar line, no layout | 4.0052 | 4.0131 | 5 |
| Dense metadata, no layout | 121.5995 | 127.9944 | 5 |

Mixed 10 KB–1 MB and control rows have one warmup;10 MB has zero warmups. The10 KB ranges overlap (0.5116–0.7735before /0.5611–0.7095after). Small rows do not establish a universal improvement. The bounded10 MB run is one observation per variant, not a tail-latency estimate.

Normal 1 MB/no-layout **ABBA** uses the exact same harness source in the before control `5adb5157ac6448de33009d246c459788c5bdaa0e` and after candidate. A1/B1/B2/A2 medians are **53.8330 /50.0207 /49.9311 /53.2197ms**, with respective ranges 53.2651–54.2255 /48.8629–50.5484 /48.9410–50.7016 /52.9114–54.2908ms. These repeat the observed mixed1 MB improvement on this host, without establishing statistical significance or another machine's performance.

Normal 10 MB whole-child runtime was approximately 8.39→7.88s; observed peak working set **854.5→716.4MiB**. These include setup, semantic digest work, later stages, retirement and settle. A matched normal10 MB/no-layout control measured710.8747→480.2748ms parse (one sample each); it is a separate condition from the layout table. Runtime variation prevents interpreting featured-minus-normal time as a precise instrumentation overhead. Counter-enabled clocks are retained in the archive for inspection.

## Request-byte savings and dense cost

The 10 MB edited allocation-only outer parse recorded:

| Metric | Before | After |
| --- | ---: | ---: |
| Allocation calls | 1,077,589 | 1,379,309 |
| Reallocation calls | 129,384 | 129,384 |
| Allocation / growth bytes | 605,399,354 | 417,595,114 |
| Deallocation / shrink bytes | 261,008,507 | 261,008,187 |
| Net requested live bytes | 344,390,847 | 156,586,927 |
| Child-slot storage bytes | 342,968,448 | 128,613,168 |
| Added metadata layout bytes | 0 | 26,551,360 |

Net requested live bytes fall **328.44→149.33MiB (54.5%)**, while allocation calls rise **28.0%**. Saved child bytes minus added metadata bytes predict the exact 187,803,920byte difference. All 62 matching structural/allocator pairs, including warmups and dense input, agree with the independently measured net changes and added call counts. This verifies a request-byte model, not allocator overhead or OS physical memory.

The added **metadata-dense** control contains250,000 adjacent `[^a]` references plus `\n\n[^a]: x\n`:1,000,010bytes before editing. It exposes the tradeoff rather than hiding it in mixed input. It has 250,006 edited nodes/250,001nonempty metadata values. Calls rise **250,015→500,016**; net requested bytes rise35,555,976→36,583,584(**2.9%**). Normal parse rises **121.60→127.99ms (5.3%)**, with nonoverlapping observed ranges120.2014–123.5873 /126.7459–131.3059ms; peak working set85.8→92.8MiB. Default compact storage is retained for the measured large mixed-document gains; dense/clone allocation costs remain material limitations for draft review. No further engine tuning is folded into this slice.

Original b99abc7 cohorts remain intact. The added dense fixture and matching ABBA harness use5adb515before binaries; existing five generator bodies/default fixture list are unchanged. Every source/binary/feature/harness/lock identity is mapped explicitly in the archive. The shared new lock SHA256 is `1044CA39E6EAC519F223D04D4791D4A01F3F58568D31E3087593B0FD7B3B9419`; adding only stats_alloc 0.1.10 preserves the preceding package/version multiset. Before/after within this slice use identical lock bytes. Root Cargo.lock remains untracked.

## Semantic and evidence gates

Public const/None/Send+Sync, owned clone and literal compact/pretty Debug tests pass. Full snapshots match the untouched-registry-backed builder across 1,024 generated/dialect cases; 512 event cases in both iterator forms and existing complete projection/reveal/map/widget tests remain active. The frozen builder shares public node storage, so independent literal metadata/Debug/clone checks cover that boundary. A real allocator integration budget for 128 plain paragraphs failed at82,304request bytes before and passes the48,000byte ceiling after; this includes diagnostic/test-output effects and is a work bound, not a general heap size. Reverting storage, losing metadata and exposing Box/Option in Debug each failed the targeted assertions, then original bytes were restored.

Default/all-feature workspace tests passed **324/328, zero failures, one ignored each**; vendor scalar/SIMD suites 63/72. Root/vendor fmt, all-target check, default/all-feature Clippy and all-feature rustdoc with warnings denied, two counter example modes and three public examples pass. Extraction regressions pass **34 allocation + 22 parser + 21 generic + 7 legacy** cases. The portable audit rejects an omitted cohort, a changed recorded guard and an extra sample with a self-consistent altered summary. Both new extraction/audit suites run on all three CI platforms.

The [portable archive](performance/2026-11-29-parse-allocations/README.md) contains **31 cohorts /43 fixture CSVs /424 completed pipeline frames**. Audit recomputes 672 timing and3,036 counter summary groups, validates 1,862 complete outer counter links/124 detailed calls, matches 7,413 semantic metadata rows/744actual-streaming counter values and verifies 62 retention models. It emits 305 timing/1,512 allocation comparisons. Every completed frame reports zero raw fallback.

A real before-detail 10 MB interruption requested a 1s deadline and terminated at approximately 1.11s. Two completed outer records and one raw source counter row survive; the partially written constructor record does not invent counts. Both the outer parse and detailed invocation are censored. The source row belongs to an unconfirmed invocation and is excluded from completed summaries. Collectors always write fresh empty headers, preserving completed records across valid final prefixes and keeping dropped/partial calls out of completed statistics.

One fresh whole-branch review found four Important support-tool gaps. Added regressions reproduced failures for torn sixth-field stage names, unterminated stdout timing/setup records and an out-of-protocol sample that changed a self-consistent summary; fixes retain prior confirmed observations, require full producer stage identities and enforce exact timed-row membership. The new extraction suite also runs across all three CI platforms. These fixes leave runtime Rust code, frozen binaries and measured numbers unchanged. One new Minor remains deferred: the numerical audit does not cross-check source commit/binary name/SHA against environment.json, although the frozen identities were checked before archiving. A future manifest transcription mismatch could escape this audit.

This slice does not finish Phase 8 or freeze a 1.0 API. Constructor storage growth, source flattening, owned metadata conversion, dense/clone costs, giant-line shaping, native styled/widget/GPU/presentation/IME latency, other hardware and foreign/exact heap attribution remain separate work. Existing deferred findings in the preceding report remain unchanged unless addressed explicitly by a later slice.
