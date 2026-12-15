//! Paired headless projection-only workload. Build this same file on both commits.
use mdedit_core::{Document, TextRange, TextSize};
use mdedit_live::{Projection, ProjectionStatus, RevealContext, RevealPolicy};
use mdedit_markdown::{
    BlockCache, DelimiterResolver, MarkdownDialect, MarkdownParser, PulldownCmarkParser,
};
use std::hint::black_box;
use std::time::Instant;

fn main() {
    for k in [1_000, 10_000, 20_000] {
        let source = "**한🙂**\r\n".repeat(k);
        let doc = Document::new(&source).unwrap();
        let snapshot = doc.snapshot();
        let syntax = PulldownCmarkParser.parse(&snapshot, &MarkdownDialect::gfm());
        let mut cache = BlockCache::new();
        let blocks = cache.reconcile(&snapshot, &syntax).unwrap();
        let delimiters = DelimiterResolver.resolve(&snapshot, &syntax).unwrap();
        let start = TextSize::new(0);
        for (action, end) in [("all", k), ("drag75", k * 3 / 4)] {
            let range = TextRange::new(
                start,
                TextSize::try_from_usize(end * "**한🙂**\r\n".len()).unwrap(),
            )
            .unwrap();
            let context = RevealContext::new().with_selection(range);
            for n in 0..=7 {
                let now = Instant::now();
                let p = black_box(
                    Projection::build(
                        &snapshot,
                        &syntax,
                        &blocks,
                        &delimiters,
                        RevealPolicy::ConcealInactive,
                        black_box(&context),
                    )
                    .unwrap(),
                );
                let ns = now.elapsed().as_nanos();
                assert_eq!(p.status(), ProjectionStatus::Projected);
                assert_eq!(p.reveal_groups().len(), k);
                assert_eq!(
                    p.reveal_groups().iter().filter(|g| g.revealed()).count(),
                    end
                );
                if action == "all" {
                    assert_eq!(p.text(), source);
                }
                if n > 0 {
                    println!("{action},{k},{n},{ns}");
                }
            }
        }
    }
}
