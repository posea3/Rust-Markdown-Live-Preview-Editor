use pulldown_cmark::{Options, Parser};
use stats_alloc::{Stats, StatsAlloc, INSTRUMENTED_SYSTEM};
use std::{alloc::System, hint::black_box};

#[global_allocator]
static COUNTER: &StatsAlloc<System> = &INSTRUMENTED_SYSTEM;

#[test]
fn constructor_partition_matches_live_requests_and_stops_before_iteration() {
    // One test owns the process-global interval. Source generation is outside it.
    for source in [
        String::new(),
        "한🙂 plain\r\n".repeat(2000),
        "| a | b |\n|---|---|\n| *x* | `y` |\n\n".repeat(1000),
        "# x {#id .class}\n\n[^a]: foot\n\n[a]: /dest\n\n".repeat(1000),
    ] {
        let before = COUNTER.stats();
        let mut parser = Parser::new_ext(&source, Options::all());
        black_box(&parser);
        let live = COUNTER.stats() - before;
        let profile = parser.mdedit_init_allocations();
        assert_eq!(profile.total, live);
        let remainder =
            profile.total - profile.tree_nodes - profile.tree_spine - profile.storage_vectors;
        assert_eq!(profile.other, remainder);
        assert!(profile.tree_nodes.allocations > 0);
        assert!(profile.tree_nodes.bytes_allocated >= profile.nodes * profile.node_bytes);
        assert!(profile.node_capacity >= profile.nodes);
        assert_eq!(profile.source_bytes, source.len());
        for event in parser.by_ref() {
            black_box(event);
        }
        assert_eq!(
            parser.mdedit_init_allocations(),
            profile,
            "init interval must be frozen"
        );
    }
    // Sanity: a wrapper was actually installed, rather than reporting all zeroes.
    let before = COUNTER.stats();
    let probe = black_box(vec![1u8; 4096]);
    let delta: Stats = COUNTER.stats() - before;
    black_box(probe);
    assert!(delta.allocations > 0 && delta.bytes_allocated >= 4096);
}
