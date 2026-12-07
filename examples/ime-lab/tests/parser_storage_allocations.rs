#![cfg(feature = "edit-cost-allocation-profiling")]
use mdedit_core::Document;
use mdedit_markdown::{MarkdownDialect, MarkdownParser, PulldownCmarkParser};
use stats_alloc::{INSTRUMENTED_SYSTEM, Stats};

#[global_allocator]
static ALLOCATOR: &stats_alloc::StatsAlloc<std::alloc::System> = &INSTRUMENTED_SYSTEM;

#[test]
fn buffered_children_remove_intermediate_requests_and_preserve_owned_metadata() {
    // One test in this process: the counter is process-global. Setup, equality,
    // clone and diagnostics stay outside both measured intervals.
    let source = "a **b** c *d* e\n\n> q **b**\n\n".repeat(1024);
    let document = Document::new(&source).unwrap();
    let snapshot = document.snapshot();
    let parse = |baseline| {
        mdedit_markdown::cost_profile::with_parser_baseline(baseline, || {
            let before = INSTRUMENTED_SYSTEM.stats();
            let syntax = PulldownCmarkParser.parse(&snapshot, &MarkdownDialect::obsidian());
            let counts = INSTRUMENTED_SYSTEM.stats() - before;
            (syntax, counts)
        })
    };
    let (baseline, old) = parse(true);
    let (candidate, new) = parse(false);
    assert_eq!(baseline.root(), candidate.root());
    let requests = |s: Stats| s.allocations + s.reallocations;
    assert!(
        requests(new) + 512 < requests(old),
        "old={}, new={}",
        requests(old),
        requests(new)
    );
    assert!(new.bytes_allocated < old.bytes_allocated);
    #[cfg(target_pointer_width = "64")]
    assert_eq!(size_of::<mdedit_markdown::SyntaxNode>(), 48);
    for source in [
        "```rust\r\nx\r\n```\r\n\n$$\nx^2\n$$\n",
        "# 한글 **bold**\n\n[a](note&amp;more \"title\") ![b](img)\n",
        "| A | B |\r\n| - | - |\r\n| 1 | 2 |\r\n",
        "\n\n[[note|별칭]] $x$ `code`\n\n[^a]: foot\n\n[^a]\n",
    ] {
        let doc = Document::new(source).unwrap();
        let snapshot = doc.snapshot();
        let old = mdedit_markdown::cost_profile::with_parser_baseline(true, || {
            PulldownCmarkParser.parse(&snapshot, &MarkdownDialect::obsidian())
        });
        let new = mdedit_markdown::cost_profile::with_parser_baseline(false, || {
            PulldownCmarkParser.parse(&snapshot, &MarkdownDialect::obsidian())
        });
        assert_eq!(old.root(), new.root());
        assert_eq!(new.clone().root(), old.root());
        assert_eq!(format!("{:?}", old.root()), format!("{:?}", new.root()));
    }
}
