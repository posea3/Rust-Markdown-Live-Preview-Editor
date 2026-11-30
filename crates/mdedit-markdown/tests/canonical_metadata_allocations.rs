#![cfg(feature = "parse-allocation-profiling")]
use mdedit_core::Document;
use mdedit_markdown::{
    MarkdownDialect, MarkdownParser, PulldownCmarkParser, SyntaxMetadata, SyntaxNode,
};
use stats_alloc::{INSTRUMENTED_SYSTEM, StatsAlloc};
use std::{alloc::System, hint::black_box};
#[global_allocator]
static COUNTER: &StatsAlloc<System> = &INSTRUMENTED_SYSTEM;

#[test]
fn repeated_empty_headings_keep_metadata_values_without_per_node_box_requests() {
    let document = Document::new(&"# 한🙂\r\n\r\n".repeat(1024)).unwrap();
    let snapshot = document.snapshot();
    drop(PulldownCmarkParser.parse(&snapshot, &MarkdownDialect::commonmark()));
    let before = COUNTER.stats();
    let syntax = PulldownCmarkParser.parse(&snapshot, &MarkdownDialect::commonmark());
    black_box(&syntax);
    let requests = COUNTER.stats() - before;
    assert_eq!(syntax.root().children().len(), 1024);
    for node in syntax.root().children() {
        assert_eq!(node.children().len(), 1);
        assert_eq!(
            node.metadata(),
            &SyntaxMetadata::Heading {
                id: None,
                classes: vec![],
                attributes: vec![]
            }
        );
    }
    let net = requests.bytes_allocated - requests.bytes_deallocated;
    let budget = 1024 * 2 * size_of::<SyntaxNode>() + 16_384;
    assert!(
        net >= 1024 * 2 * size_of::<SyntaxNode>(),
        "counter did not observe retained children"
    );
    assert!(
        net <= budget,
        "empty headings retain {net} request bytes; budget {budget}"
    );
}
