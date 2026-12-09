#![cfg(feature = "request-profiling")]
use mdedit_core::Document;
use mdedit_markdown::{MarkdownDialect, MarkdownParser, PulldownCmarkParser};
use stats_alloc::{INSTRUMENTED_SYSTEM, StatsAlloc};
use std::{alloc::System, hint::black_box};
#[global_allocator]
static COUNTER: &StatsAlloc<System> = &INSTRUMENTED_SYSTEM;
#[test]
fn snapshot_destruction_allocates_nothing_and_releases_all_retained_tree_bytes() {
    for source in [
        "plain\n\n".repeat(256),
        "> - [a](note \"owned\") **한🙂** `code`\n".repeat(128),
        format!("{}deep\n", "> ".repeat(128)),
    ] {
        let document = Document::new(&source).unwrap();
        let snapshot = document.snapshot();
        drop(PulldownCmarkParser.parse(&snapshot, &MarkdownDialect::obsidian()));
        let before = COUNTER.stats();
        let syntax = PulldownCmarkParser.parse(&snapshot, &MarkdownDialect::obsidian());
        black_box(&syntax);
        let after_parse = COUNTER.stats();
        drop(syntax);
        let after_drop = COUNTER.stats();
        let released = after_drop - after_parse;
        let retained = after_parse - before;
        assert_eq!(released.allocations, 0);
        assert_eq!(released.reallocations, 0);
        assert_eq!(
            released.bytes_deallocated,
            retained.bytes_allocated - retained.bytes_deallocated
        );
    }
}
