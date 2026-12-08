# Phase 8 — bounded growth/copy experiment

A bounded segmented-node candidate reduced ordinary constructor CPU but made
the complete parse slower. It failed the fixed acceptance gate and was reverted.
**This slice carries no normal parser runtime change or CPU speedup claim.**
The copy-classification wording and frozen candidate reproduction examples
deferred from [Slice24](phase-08-stack-cpu-costs.md) are corrected.

The [archive](performance/2026-12-08-growth-copy/README.md) preserves204 workload
processes:106 interpreted observations, including8 native profiles, and98
excluded first-round observations. All346 paired metrics and133 positive deltas
remain available. This is a Windows operational comparison, not a statistical
or whole-editor speedup result.

## Fixed experiment and ownership

| Role | Frozen revision |
|---|---|
| PR43 baseline | `07962559ade1c28fe1027c80a16e6ed9f266f57a` |
| rejected runtime and original build controller | `b4628fc85e297141d6547739358095cd00be35e3` |
| sequential formal collector | `915ec2d6be38e692e72659dd3b2b2db66341d13d` |
| restored normal parser | PR43 baseline |

The [spec](superpowers/specs/2026-12-08-growth-copy-hotpath-design.md) fixed the
threshold, descriptor limit, schedules and gates before measurement. Twelve
schema2 binaries use the same physical source/cache paths, Rust/Cargo1.90
Windows64/MSVC, opt3, no default features and pinned lockA05. Every source file,
compiler identity/settings, Cargo artifact, executable and symbol PDB has an
identity record. Collectors record their own revision and the original build
controller; runtime→build→collector Git ancestry is required.

The rejected private store retained the existing Vec path below16384 slots.
After that actual capacity, at most15 inline Vec descriptors added only the
next midpoint increment. Logical indices, capacity ladder and owned values
remained stable. Descriptor exhaustion flattened once into the same target
capacity and permanently returned to contiguous growth. The temporary live
backing is bounded by old+target slots; cumulative allocation can increase at
that extreme fallback. Scaled tests exercised it without allocating a giant
fixture. No unsafe code, dependency, default SIMD, system policy or product
configuration change was introduced.

Candidate layout tests retained Node48/Metadata88/OpenNode56 on64bit. Additional
descriptor storage was400bytes; combined with existing3584byte child scratch,
the actual-type assertion required3984<=4096. These numbers describe the
rejected candidate. Its tests and sources remain in Git and the archive.

## Collection and exclusion

The interpreted schedule contains48 counter-free ordinary CPU processes
(1MB/10MB × parse16/constructor32 × three ABBA cycles),14 smaller parse controls
(16 iterations),18 allocation processes (one parse) and18 growth-census
processes (one constructor). CPU/allocation have one warmup; growth has none.
Eight separate opt3/debug1 native processes use64 iterations and one warmup.
Constructor routes include construction and drop without consuming parser events.
Only constructor CPU/symbol producers enable constructor-profiling; allocation
and growth each have their explicitly checked diagnostic feature set.

The first CPU/control schedules accidentally overlapped at CPU sequences45–48.
All98 ordinary/diagnostic observations in that complete first round were
excluded before calculating the candidate verdict. Their original bytes,
collector revision, identities, schedules and exclusion reason remain under
`excluded-*`. No candidate or threshold changed. The full98-process schedule was
repeated sequentially, followed by8 native profiles. The builder, direct workers
and wrapper now share an exclusive lease, with validated borrowing by wrapper
workers. Native preflight checks the pinned lock and runtime/build/collector
ancestry. The audit independently rejects overlapping or reordered target
lifetimes in prescribed group/ABBA sequence among the106 interpreted processes. No compiler or
sampler ran alongside ordinary CPU collection. Excluded observations are shown
with `included_in_comparison=False`; they are never pooled into paired metrics.

Windows READY/END user/kernel CPU is separate from Rust work wall, total
collector elapsed and peak working set. CPU is quantized; small controls and
single diagnostic operations can have zero CPU. Every target has90second,
1.5GB and5second shutdown limits, including retained exit/stderr cleanup state.

## Ordinary CPU verdict

Median reduction of paired-cycle batch CPU, where a negative value is slower:

| Fixture | Complete parse | Favorable cycles | Constructor only | Favorable cycles |
|---|---:|---:|---:|---:|
| mixed1MB | −5.1852% | 0/3 | +23.4234% | 3/3 |
| mixed10MB | −11.4167% | 0/3 | +17.3690% | 3/3 |

Both parse sizes required >=3% median reduction and at least2/3 favorable cycles.
Constructor medians could not regress and also required2/3 favorable cycles.
Constructor passed; both complete-parse gates failed. The candidate was rejected
without tuning its threshold or trying another variant against the same batch.

Smaller controls are single paired batches, not acceptance or significance tests:

| Fixture | Baseline CPU ms | Candidate CPU ms | Change |
|---|---:|---:|---:|
| mixed10KB | 15.625 | 15.625 | 0% |
| mixed100KB | 93.750 | 109.375 | +16.67% |
| single-line | 31.250 | 31.250 | 0% |
| metadata-dense | 2531.250 | 2703.125 | +6.79% |
| metadata-scalars | 859.375 | 796.875 | −7.27% |
| deep-single | 1843.750 | 2140.625 | +16.10% |
| deep-wide | 1828.125 | 2046.875 | +11.97% |

All nine allocation pairs have identical request counts, counted allocated bytes,
public String/metadata/private-child census and syntax proofs. All nine growth
pairs preserve logical node count, final capacity, growth calls and retained
capacity bytes. The coarse relocated-live-byte upper bound falls from43,868,160
to1,794,048 at1MB and352,054,272 to1,698,816 at10MB. This records live slots when
the original backing address changes; it does not measure physical copied bytes
or allocator CPU. Preserving this resource gate did not rescue the failed CPU
gate. Every user/kernel/total CPU, work/collector wall, peak and native category
increase remains in [increases.csv](performance/2026-12-08-growth-copy/increases.csv).

## Native evidence and remaining work

All8 profiles have matching PE/PDB GUID+age, controlled target PID/lifetime,
>=100 samples, >=0.2seconds tagged work and no unresolved application weight.
Weights are QPC sampled thread-stack residence, not exclusive CPU seconds.
Inclusive growth/heap/copy categories overlap. Their symbol-name classification
is heuristic: a Rust iterator adapter containing `clone` can enter the copy
category without copying payload. Inspect exact rows before interpreting it.
Different amounts of tagged work or sampling windows are not normalized speedups.

In parse profiles, growth category weight falls from0.6903 to0.1196seconds at1MB
and0.5667 to0.0970 at10MB. Baseline top frames include `RtlMoveMemory` at0.5354
and0.4710seconds. Candidate `Nodes::index_mut` is instead the top leaf at0.3972
and0.4483seconds. Together with the independent constructor improvement and
complete-parse regression, this supports the inference that repeated segmented
index access offsets the saved growth work. It does not assign exclusive CPU
cost to bounds checks, address arithmetic or cache effects individually.

Next, keep contiguous nodes and separate repeated node lookup/second-pass
traversal cost from allocator growth using the same end-to-end gate. Any further
growth strategy must preserve sparse-input/retained-capacity limits and avoid
an index-access tax. Public Strings/metadata boxes/deep child Vecs, preparation
regressions, scan/final-sort buffers, incremental/background work, viewport and
layout caches, giant-line/full native/IME/accessibility acceptance, PR-stack
integration and the Phase9 library gate remain open. The older PR42 fixture
cleanup and raw-file-count display minors also remain deferred.

Local workspace/all-featureMarkdown/vendor tests, Clippy, protocol/resource and
archive mutation tests validate this slice. A [single final review](phase-08-growth-copy-review.md)
led to four Important corrections, all verified RED→GREEN and by the full suite;
109 new model cases pass. Final-head push+PR Windows/macOS/
Ubuntu results must be checked in the Draft PR body before integration; that
external attestation does not change the tested source head.

For fresh reproduction, use PowerShell7.3+, a clean full-history Windows64 clone,
the unchanged root lockA05 and prepared offline Cargo cache as documented in
[Slice24](phase-08-stack-cpu-costs.md#fresh-reproduction-and-remaining-work).
Choose a fresh GUID root; these commands do not create commits or rewrite refs:

```powershell
$candidate = 'b4628fc85e297141d6547739358095cd00be35e3'
$root = Join-Path $PWD ('target/phase-08-growth-copy-hotpath/repro-' + [guid]::NewGuid().ToString('N'))
./scripts/build-phase8-growth-copy.ps1 -Directory (Join-Path $root builds) -CandidateCommit $candidate
foreach ($group in 'cpu', 'controls', 'diagnostics') {
    ./scripts/capture-phase8-growth-copy.ps1 -BuildDirectory (Join-Path $root builds) -Directory (Join-Path $root $group) -CandidateCommit $candidate -Group $group
}
```

Native reproduction separately requires the portable pinned x64 sampler/DLL
set in native-tools.json. Then call the same capture wrapper with `-Group native`
and `-Profiler` pointing to its verified `sleepy.exe`, after ordinary captures end.
