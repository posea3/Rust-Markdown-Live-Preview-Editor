#![cfg(feature = "consumer-kernel")]
use mdedit_core::{Document, Revision};
use mdedit_markdown::{
    MarkdownDialect, MarkdownParser, ParseStatus, PulldownCmarkParser, RawFallbackReason,
    build_prepared,
};
use pulldown_cmark::{Event, Options, Parser, Tag, TagEnd};

#[test]
fn prepared_production_builder_keeps_all_values_ranges_and_fallbacks() {
    for source in [
        "".to_owned(),
        "# 한🙂\r\n\n[a](note) `x` $z$\n".into(),
        "> - **한글**\n".repeat(128),
        format!("{}deep\n", "> ".repeat(36)),
    ] {
        let doc = Document::new(&source).unwrap();
        let snap = doc.snapshot();
        let dialect = MarkdownDialect::obsidian();
        let options = Options::from_bits(36254).unwrap();
        let events: Vec<_> = Parser::new_ext(&source, options)
            .into_offset_iter()
            .collect();
        assert_eq!(
            build_prepared(snap.revision(), &source, events),
            PulldownCmarkParser.parse(&snap, &dialect)
        );
    }
    let cases = [
        (
            vec![(Event::Text("x".into()), 1..2)],
            RawFallbackReason::InvalidSourceRange,
        ),
        (
            vec![(Event::End(TagEnd::Paragraph), 0..3)],
            RawFallbackReason::UnbalancedEvents,
        ),
        (
            vec![(Event::Start(Tag::Paragraph), 0..3)],
            RawFallbackReason::UnbalancedEvents,
        ),
        (
            vec![
                (Event::Start(Tag::Paragraph), 0..3),
                (Event::End(TagEnd::Strong), 0..3),
            ],
            RawFallbackReason::MismatchedEndTag,
        ),
    ];
    for (events, reason) in cases {
        assert_eq!(
            build_prepared(Revision::initial(), "한", events).status(),
            ParseStatus::RawFallback(reason)
        );
    }
}
