#![cfg(all(feature = "payload-diagnostics", feature = "child-payload-profiling"))]
use mdedit_core::Document;
use mdedit_markdown::{
    BoxedNodeLayout, MarkdownDialect, MarkdownParser, PulldownCmarkParser,
    profile_child_storage_design,
};
use stats_alloc::{INSTRUMENTED_SYSTEM, Region, StatsAlloc};
use std::alloc::System;
#[global_allocator]
static COUNTER: &StatsAlloc<System> = &INSTRUMENTED_SYSTEM;
#[path = "../examples/support/phase8_fixture.rs"]
mod fixture;

#[test]
fn real_child_backing_box_slice_tradeoff_counts_every_shrink_request() {
    let mut saw_slack = false;
    for name in [
        "mixed-10kb",
        "mixed-100kb",
        "mixed-1mb",
        "mixed-10mb",
        "single-line",
        "metadata-dense",
        "metadata-scalars",
        "deep-single",
        "deep-wide",
    ] {
        let fixture = fixture::Fixture::from_name(name).unwrap();
        assert_eq!(fixture.name(), name);
        let source = fixture.source();
        let doc = Document::new(&source).unwrap();
        let tree = PulldownCmarkParser.parse(&doc.snapshot(), &MarkdownDialect::obsidian());
        let design = profile_child_storage_design(&tree);
        let mut pending = vec![tree.root()];
        let mut nodes = 0;
        let mut children = 0;
        while let Some(node) = pending.pop() {
            nodes += 1;
            children += node.children().len();
            pending.extend(node.children());
        }
        assert_eq!(design.nodes, nodes);
        assert_eq!(design.used_slots, children);
        assert_eq!(
            design.groups.iter().map(|g| g.occurrences).sum::<usize>(),
            nodes
        );
        if cfg!(target_pointer_width = "64") {
            assert_eq!(design.current_node_bytes, 48);
            assert_eq!(design.boxed_node_bytes, 40);
        }
        let mut shrink_requests = 0;
        for group in &design.groups {
            let mut values = Vec::with_capacity(group.capacity);
            values.resize_with(group.len, BoxedNodeLayout::empty);
            assert_eq!(values.capacity(), group.capacity);
            let region = Region::new(&INSTRUMENTED_SYSTEM);
            let boxed = values.into_boxed_slice();
            let actual = region.change();
            assert_eq!(boxed.len(), group.len);
            assert_eq!(actual.allocations, 0);
            let expected = usize::from(group.len > 0 && group.len < group.capacity);
            assert_eq!(actual.reallocations, expected);
            if expected != 0 {
                assert_eq!(
                    actual.bytes_reallocated,
                    (isize::try_from(group.len).unwrap()
                        - isize::try_from(group.capacity).unwrap())
                        * isize::try_from(design.boxed_node_bytes).unwrap()
                );
            }
            shrink_requests += actual.reallocations * group.occurrences;
        }
        assert_eq!(design.shrink_requests, shrink_requests);
        saw_slack |= shrink_requests > 0;
        println!(
            "STORAGE,{name},{},{},{},{},{},{},{}",
            design.nodes,
            design.current_node_bytes,
            design.boxed_node_bytes,
            design.backing_slots,
            design.used_slots,
            design.shrink_requests,
            design.saved_backing_bytes
        );
    }
    assert!(
        saw_slack,
        "real fixture must reveal the shrink-request cost"
    );
}
