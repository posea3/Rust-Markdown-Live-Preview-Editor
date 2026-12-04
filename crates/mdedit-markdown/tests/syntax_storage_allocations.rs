#![cfg(feature = "parse-allocation-profiling")]

use mdedit_core::Document;
use mdedit_markdown::{MarkdownDialect, MarkdownParser, PulldownCmarkParser};
use stats_alloc::{INSTRUMENTED_SYSTEM, StatsAlloc};
use std::{alloc::System, hint::black_box};

#[global_allocator]
static COUNTER: &StatsAlloc<System> = &INSTRUMENTED_SYSTEM;

#[test]
fn retained_plain_paragraph_syntax_fits_bounded_allocator_request_bytes() {
    // Initialize diagnostic/test-output buffers outside the measured region.
    let warmup = Document::new("warmup").unwrap();
    drop(PulldownCmarkParser.parse(&warmup.snapshot(), &MarkdownDialect::commonmark()));
    let document = Document::new(&"plain\n\n".repeat(128)).unwrap();
    let before = COUNTER.stats();
    let syntax = PulldownCmarkParser.parse(&document.snapshot(), &MarkdownDialect::commonmark());
    black_box(&syntax);
    let requests = COUNTER.stats() - before;
    assert_eq!(syntax.root().children().len(), 128);
    assert!(requests.bytes_allocated >= requests.bytes_deallocated);
    let retained = requests.bytes_allocated - requests.bytes_deallocated;
    assert!(
        retained <= 48_000,
        "128 plain paragraphs retain {retained} request bytes; budget 48000"
    );
}
