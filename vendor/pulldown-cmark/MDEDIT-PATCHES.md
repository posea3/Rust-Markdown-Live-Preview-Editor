# mdedit local pulldown-cmark copy

Source: crates.io pulldown-cmark **0.13.6**, MIT, upstream git `014b61d38d235f382935bb676bab872b7680afa2` / `pulldown-cmark`. The original crate archive SHA256 is `3db2be46835f013dd3f4fa7f5f7402c537787b54ebb6fe2b94bbdd7e2669bb7b`. LICENSE, Cargo.toml.orig and .cargo_vcs_info.json are preserved. UPSTREAM-FILES.csv pins original copied file bytes; Git may normalize line endings. Upstream generated Cargo.lock/.cargo-ok are omitted. This is the version already resolved in preceding measurements, not a version upgrade.

Local changes: opt-in `mdedit-profiling` aggregate diagnostics in constructor/first pass/event iteration, and selected measured optimizations documented here before publication. No default profiling clocks/logging. Features and normal public parser/event APIs are retained. The mdedit-markdown dev dependency uses the untouched registry version for full syntax/event/callback/iterator comparisons. Vendor is excluded from the main workspace; its own tests are run explicitly.

Diagnostic timers are inclusive/nested and perturb execution. Shared state uses Arc/Mutex so optional instrumentation retains thread-safety auto traits. Metrics are emitted only at phase boundaries, not per event. The normal release comparison uses separate unfeatured binaries.
