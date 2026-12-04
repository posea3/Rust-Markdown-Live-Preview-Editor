#![cfg(feature = "parse-allocation-profiling")]
use mdedit_core::Document;
use mdedit_markdown::{
    MarkdownDialect, MarkdownParser, PulldownCmarkParser, SyntaxKind, SyntaxMetadata, SyntaxNode,
};
use stats_alloc::{INSTRUMENTED_SYSTEM, StatsAlloc};
use std::{alloc::System, hint::black_box};
#[global_allocator]
static COUNTER: &StatsAlloc<System> = &INSTRUMENTED_SYSTEM;

#[test]
fn display_math_paragraphs_retain_one_child_slot_and_owned_content() {
    let document = Document::new(&"$$\r\nx\r\n$$\r\n\r\n".repeat(1024)).unwrap();
    let snapshot = document.snapshot();
    drop(PulldownCmarkParser.parse(&snapshot, &MarkdownDialect::obsidian()));
    let before = COUNTER.stats();
    let syntax = PulldownCmarkParser.parse(&snapshot, &MarkdownDialect::obsidian());
    black_box(&syntax);
    let requests = COUNTER.stats() - before;
    assert_eq!(syntax.root().children().len(), 1024);
    let mut strings = 0;
    for node in syntax.root().children() {
        assert_eq!(node.kind(), SyntaxKind::Paragraph);
        assert_eq!(node.children().len(), 1);
        let SyntaxMetadata::DisplayMath { content } = node.children()[0].metadata() else {
            panic!("math metadata missing")
        };
        assert!(content.contains('x'));
        strings += content.capacity();
    }
    let net = requests.bytes_allocated - requests.bytes_deallocated;
    let budget =
        1024 * (2 * size_of::<SyntaxNode>() + size_of::<SyntaxMetadata>()) + strings + 16_384;
    assert!(
        net <= budget,
        "math paragraphs retain {net} request bytes; budget {budget}"
    );
    let copy = syntax.clone();
    drop(syntax);
    drop(snapshot);
    drop(document);
    assert_eq!(copy.root().children().len(), 1024);
}
