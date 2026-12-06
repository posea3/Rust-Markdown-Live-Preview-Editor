#![cfg(all(
    feature = "edit-cost-allocation-profiling",
    not(feature = "parse-allocation-profiling")
))]
// Exact requests require the ordinary streaming path. Detailed parser logs
// grow the test harness's capture buffer through the same global allocator.
use mdedit_core::Document;
use mdedit_markdown::{MarkdownDialect, MarkdownParser, PulldownCmarkParser, cost_profile};
use stats_alloc::{INSTRUMENTED_SYSTEM, Stats};

#[global_allocator]
static ALLOCATOR: &stats_alloc::StatsAlloc<std::alloc::System> = &INSTRUMENTED_SYSTEM;

#[test]
fn short_owned_link_fields_remove_exact_requests_without_changing_values() {
    // One test per process: setup, warmups and semantic/Debug/Clone checks are
    // outside the global allocation intervals. Both use PR40 tree/buffers.
    const N: usize = 1024;
    let source = "[a](note \"title\") ![b](image \"caption\")\n\n".repeat(N);
    let document = Document::new(&source).unwrap();
    let snapshot = document.snapshot();
    let parse = |baseline| {
        cost_profile::with_text_baseline(baseline, || {
            let before = INSTRUMENTED_SYSTEM.stats();
            let syntax = PulldownCmarkParser.parse(&snapshot, &MarkdownDialect::obsidian());
            (syntax, INSTRUMENTED_SYSTEM.stats() - before)
        })
    };
    drop(parse(true));
    drop(parse(false));
    let (before, old) = parse(true);
    let (after, new) = parse(false);
    assert_eq!(before.root(), after.root());
    let requests = |s: Stats| s.allocations + s.reallocations;
    // The two destinations borrow4+5bytes. Upstream already boxes the titles,
    // whose old conversion transfers ownership with no new request.
    assert_eq!(
        requests(old) - requests(new),
        2 * N,
        "old={},new={}",
        requests(old),
        requests(new)
    );
    assert_eq!(old.bytes_allocated - new.bytes_allocated, 9 * N);
    #[cfg(target_pointer_width = "64")]
    assert_eq!(size_of::<mdedit_markdown::SyntaxNode>(), 48);
    for source in [
        "[a](123456789012345 \"한글🙂abcde\") ![b](1234567890123456 \"한글🙂abcdex\")",
        "[a](note&amp;more \"a &amp; b\") [r][id]\n\n[id]: long-destination-over-inline \"title\"\n",
        "# 한글\r\n\r\n```rust\r\nx\r\n```\r\n\n$$\nx^2\n$$\n",
        "| A | B |\r\n| - | - |\r\n| [a](note) | `code` |\r\n",
    ] {
        let doc = Document::new(source).unwrap();
        let snap = doc.snapshot();
        let old = cost_profile::with_text_baseline(true, || {
            PulldownCmarkParser.parse(&snap, &MarkdownDialect::obsidian())
        });
        let new = cost_profile::with_text_baseline(false, || {
            PulldownCmarkParser.parse(&snap, &MarkdownDialect::obsidian())
        });
        drop(snap);
        drop(doc);
        assert_eq!(old.root(), new.root());
        assert_eq!(old.root(), new.clone().root());
        assert_eq!(format!("{:?}", old.root()), format!("{:?}", new.root()));
    }
}
