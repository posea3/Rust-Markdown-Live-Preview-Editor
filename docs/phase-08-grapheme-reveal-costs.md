# Phase 8: grapheme traversal and reveal grouping costs

This proposed, unmerged slice follows [PR37's source-edit allocation work](phase-08-edit-source-costs.md).
Both matched 1MB total pairs reduce allocation requests and bytes, preserve
semantics and retained capacity, and meet the declared CPU non-regression gate.
This is an allocation improvement with an observed CPU decrease; the stricter
CPU speedup claim is **false**.

## Results

| Ordinary CPU, 1MB source edit | PR37 baseline | Candidate |
|---|---:|---:|
| Total pair 0 CPU | 171.875ms | 156.250ms |
| Total pair 1 CPU | 187.500ms | 140.625ms |
| Two-pair median CPU | 179.6875ms | 148.4375ms |
| Total pair 0 wall | 179.0661ms | 157.1415ms |
| Total pair 1 wall | 177.2902ms | 163.4653ms |
| Allocation requests, either separate allocation total pair | 290,050 | 285,030 (-1.7307%) |
| Requested bytes, either allocation total pair | 96,980,499 | 95,318,631 (-1.7136%) |

The CPU median falls31.25ms (17.3913%), but pair0 saves only15.625ms.
The declared speedup gate requires **both** savings strictly above31.25ms and
median reduction at least10%. Both allocation pairs must reduce requests and
bytes; both total CPU increases and the median increase must be at most31.25ms.
Allocation-build CPU is excluded from the ordinary CPU verdict. Detailed scopes
are inclusive and never summed with their parents.

The small ordinary-CPU controls retain three samples and one warmup each:

| Fixture | Baseline CPU / wall median | Candidate CPU / wall median |
|---|---:|---:|
| 10KB | 0ms / 1.8286ms | 0ms / 1.6144ms |
| 100KB | 15.625ms / 17.1107ms | 15.625ms / 14.7945ms |

Zero CPU here means below the process-counter quantum. These controls establish
neither a small-document CPU speedup nor a universal performance bound.

## Attribution and changes

The frozen pre-change probe at`57a668a` attributed1MB caret preparation to
15.625ms CPU /17.2738ms wall and materialization to31.25ms CPU /21.4583ms wall.
BTree grouping requested35,195 allocations /4,452,032 bytes, resolving47,409
delimiters into30,169 groups with120,676 requested delimiter slots.

Caret construction now traverses extended graphemes once, grows its Vec and
shrinks it before retaining the frame. It keeps no scalar-count upper bound,
so a giant combining line does not reserve one stop per Unicode scalar.
Both policies retain456,944 stops at1MB. The candidate materialization requests
one allocation plus17 growth reallocations (6,291,456 allocated bytes), followed
by one shrinking reallocation. The baseline requests one allocation /5,483,328
bytes. Thus the removed pass costs18 extra allocator requests and808,128 extra
transient allocated bytes; it is accepted together with the grouping reduction.
Requested growth capacity reaches524,288 stops before shrinking, versus the
baseline's456,944. This is requested capacity, not physical allocator usage.

Grouping resolves owners in original delimiter order, then sorts contiguous
entries by owner key, delimiter range and original ordinal. Exact group Vecs
replace BTree nodes and geometric delimiter capacity. Group order, IDs, equal
range stability, duplicate spans and the first unowned fallback are preserved.
The diagnostic PR37 policy remains separate from the older whole-path reference.
Fresh reference frames use the legacy algorithms after measured root END.

In allocation block0, the BTree child requests35,195 allocations /4,452,032 bytes.
Candidate assignment requests1 allocation /1,517,088 bytes; sorting requests0;
collection requests30,170 allocations /1,775,668 bytes. Temporary entry and
pending-group Vecs coexist during collection. Subsequent reveal materialization
also reuses the owned iterator's storage. Parent totals include boundary/ACK
overhead and must not be substituted for these child algorithm counts.

| Requested retained storage, 1MB | Baseline | Candidate |
|---|---:|---:|
| Reveal outer Vec and delimiter heaps, bytes | 2,758,832 | 1,775,668 |
| Delimiter slots | 120,676 | 47,409 |
| Caret stop capacity | 456,944 | 456,944 |
| Widget heaps, bytes | 3,262,670 | 3,262,670 |
| Projection / display string capacity, bytes each | 560,383 | 560,383 |

## Regressions and limits

Both ordinary staged CPU pairs increase15.625ms:187.5→203.125ms and
140.625→156.25ms. Staged wall increases0.1445ms and6.8289ms. Grouping gains two
extra child scopes (four BEGIN/END handshakes); block0 inclusive grouping wall increases
22.6949→44.0973ms even though the three algorithm child walls sum to9.2144ms
versus13.7093ms for the old BTree child. This is not a matched child CPU speedup
claim. Block0 caret CPU rises15.625→31.25ms; block1 projection CPU rises
31.25→78.125ms. The quantized child CPU values vary across blocks.

Both ordinary total process peaks rise:107,372,544→107,646,976 bytes and
107,479,040→108,097,536 bytes. Allocation total peak rises274,432 bytes in
block0 and falls28,672 bytes in block1. Lower retained storage does not establish
a process peak reduction. The [complete positive-delta table](performance/2026-12-04-grapheme-reveal-regressions.csv)
lists96 increases across matched non-control sample/warmup rows and process
peaks, including small timing fluctuations. Unmatched new/removed detail scopes
are reported separately above. The original stage/root CSVs retain all values.

Five source copies and4,900 source chunks /5,000,005 input bytes remain at1MB.
This serial, windowless real-host edit experiment does not measure native
presentation latency, interactive scheduling or a broad document corpus.

## Reproduction and verification

The clean candidate producer is`ff1df85738fe950e343cfae603860789a056421a`.
CPU and stats_alloc builds are frozen separately with unchanged release recipe,
lock, compiler settings and no explicit Rust flags, package additions, system
tracing, power or affinity changes. Protocol2 names the **PR37 baseline** and
adds detail scopes, eight checked work fields and reveal capacity. Protocol1
still means the prePR37 baseline and rejects protocol2 records. Native protocol6
is unchanged. Normal core/parser APIs and default SIMD remain unchanged.

PowerShell7.3/.NET7+, full Git history and the pinned root lock are required:

```powershell
pwsh -NoProfile -File docs/performance/2026-12-04-grapheme-reveal-cpu/audit-evidence.ps1
```

For a **new protocol2 experiment**, use a clean checkout of PR38 commit
`0b98cc3fa9d50a79c6bcf4e38efad7db0d802d92`, its pinned root lock and its build
recipe. Later producers may emit a newer protocol; their binaries/manifests
cannot be relabeled as protocol2. The generic runner retains protocol1 as its
historical default, so pass `-Protocol 2` explicitly for both measurements:

```powershell
# Run from the clean PR38 checkout above with PowerShell7.3+ on Windows.
$experiment = 'target/protocol2-example-' + [guid]::NewGuid().ToString('N')
$frozen = Join-Path $experiment frozen
& ./scripts/build-phase8-edit-costs.ps1 -Directory $frozen
. ./scripts/phase8-edit-costs-evidence.ps1
foreach ($measurement in @('cpu', 'allocation')) {
    foreach ($cohort in @(Get-Phase8EditCostSchedule)) {
        $capture = Join-Path (Join-Path $experiment $measurement) $cohort.cohort
        & ./scripts/profile-phase8-edit-costs.ps1 `
            -Protocol 2 `
            -Binary (Join-Path $frozen ($measurement + '.exe')) `
            -BuildManifest (Join-Path $frozen ($measurement + '-build.json')) `
            -Directory $capture -Measurement $measurement `
            -Fixture $cohort.fixture -Role $cohort.role -Policy $cohort.policy `
            -Samples $cohort.samples -Warmups $cohort.warmups
    }
}
```

The fresh GUID prevents overwriting an earlier attempt. Keep every output and
frozen metadata file; these commands capture both complete schedules but do not
create an audited archive or certify a new verdict. Package source/build/raw
identities and run the matching pair auditor before making performance claims.

The [CPU](performance/2026-12-04-grapheme-reveal-cpu) and
[allocation](performance/2026-12-04-grapheme-reveal-allocation) archives retain
the complete fixed12-process schedules each, reversed1MB role/policy blocks,
10KB/100KB controls and90s/1.5GB/5s guards. Each pins81 raw files,326 source
files and32 current tools. One atomic CPU-side pair record binds both archives;
per-side prepared records are not authoritative. V2 checks work epochs, exact
grapheme passes/bytes/emissions, direct-child work sums, cross-policy owner/group
work, unsigned counters, capacities and all logical proof states.

The [diagnostic archive](performance/2026-12-04-grapheme-reveal-diagnostics)
retains13 attempts /133 independently pinned files: four pre-change probes,
four candidate probes, four successful native10KB edit/selection × total/stages
smokes (12 mapping proofs), and one native startup failure before a child was
created. That failure was a shared PowerShell Add-Type collision; fresh parent
processes completed all four smokes. No measured process was replaced or dropped.
These probes are excluded from the matched24-process verdict.

Twelve Rust verification commands passed: workspace check; default/all-feature
and native-host tests; default/all-feature/native-only Clippy; vendor SIMD and
allocation attribution tests; allocator example; docs; fmt. New checks include
Unicode/CRLF/empty/giant combining line equivalence, reveal/duplicate/fallback
ordering, both-policy Undo/Redo and independent fresh proofs. Portable protocol,
acceptance, real archive and retained-outcome mutations supplement the earlier
strict protocol1/native6 regressions. All2,017 earlier raw payload identities,
captured sources/environments and the root lock are preserved.

One final independent review found five Important validation/compatibility issues
and no Critical issue. One test-first fix pass bound retained reveal capacity to
the frozen64-bit40-byte group/12-byte delimiter layout and measured work; forbade
group collection fields in the assign leaf and queries in the collect leaf;
kept the unmeasured reveal metric absent from V1 exports; asserted the published
accepted=true/speedup=false/24-cohort verdict in delivery checks; and routed V2
and task-invoked shared test output into this plan's scratch root. General audit
still permits recording rejected experiments. Current tool bindings and derived
outputs were regenerated; runtime/reference code and original captures did not
change. No second review was run. The group/parse/scan follow-up documented the
deferred explicit `-Protocol 2` fresh-capture example above, while preserving the
generic runner's V1 default for historical/synthetic compatibility.

## Remaining work

Reveal grouping still needs one owned delimiter Vec per group; parsing, scanning
and metadata remain major allocation sources. Measure their remaining builder
and ownership costs before changing public/shared-source storage APIs. Further
caret/revision reuse, incremental/background preparation, block invalidation and
viewport/layout caches need separate experiments. Giant-line shaping, larger
native workloads, physical IME/accessibility acceptance, stack integration and
the Phase9 library gate remain open.
