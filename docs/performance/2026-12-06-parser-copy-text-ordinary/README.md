# Counter-free ordinary full-parse observations

All12 processes are retained in107 independently pinned raw files. Each product
is an immutable original source snapshot: b263f6d uses String metadata and
990c6d8 uses owned short text/in-place draining. The separately committed harness
c08d960 adds only parser_cpu_profile.rs to those product sources, plus the
unchanged pinned root lock. Compiler artifacts prove all features are off for
the example, core, Markdown, vendored parser and independent reference parser.

Each fixture runs16 parses after1warmup. CPU snapshots bracket only the coarse
READY/END interval; semantic parsing/digesting follows its END acknowledgment.
This harness hashes full SyntaxSnapshot Debug, while the earlier work-instrumented
kernel hashes root Debug. Numeric hashes are compared within each scope, never
across scopes. All six full-snapshot pairs and fixed source identities agree.

The [12-row table](../2026-12-06-parser-copy-text-ordinary.csv) is separate from
the original48 kernel observations; those remain unchanged. One batch per
producer/fixture does not establish statistical speedup. The single-line CPU
and wall, and100KB/single-line/dense process peaks increase.

Two earlier build setup failures are retained: a nonexistent profile request,
then a successful compile rejected by an overstrict artifact checker that did
not distinguish the two parser packages. No measured parser child ran in those
attempts. The corrected recipe uses the existing release profile and requires
exactly one vendor and one registry-reference artifact, both without features.

See the [report](../../phase-08-parser-copy-text-costs.md) and canonical audit.
