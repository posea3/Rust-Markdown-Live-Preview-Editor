use std::sync::Arc;

use mdedit_core::{Change, ChangeSet, Document, TextRange, TextSize, Transaction, TransactionKind};
use mdedit_live::{ParagraphProjectionCache, ProjectedCaretStops, Projection, RevealContext};
use mdedit_markdown::{BlockCache, ExtensionSet, MarkdownDialect, ParsedSource};

const SOURCE: &str = concat!(
    "Plain word **bold** after.\r\n\r\n",
    "| Name | Amount |\r\n| :-- | --: |\r\n| Apples | 3 |\r\n\r\n",
    "> [!note]+ Heading\r\n> Body **bold**.\r\n",
);

#[derive(Default)]
struct Pipeline {
    blocks: BlockCache,
    cache: ParagraphProjectionCache,
    scan: Option<ExtensionSet>,
}

impl Pipeline {
    fn project(&mut self, parsed: &mut ParsedSource, at: TextSize) -> Arc<Projection> {
        self.scan = Some(parsed.prepare_obsidian_scan(self.scan.take()).unwrap());
        let blocks = self.blocks.reconcile_parsed(parsed).unwrap();
        parsed.prepare_delimiters().unwrap();
        self.cache
            .build(
                parsed,
                &blocks,
                parsed.delimiters().unwrap(),
                parsed.obsidian_extensions().unwrap(),
                self.scan.as_ref().unwrap(),
                &RevealContext::new().with_caret(at),
            )
            .unwrap()
    }
}

fn position(text: &str, token: &str) -> TextSize {
    TextSize::try_from_usize(text.find(token).unwrap()).unwrap()
}

fn insert(document: &mut Document, at: TextSize, text: &str) -> TextSize {
    document
        .apply(Transaction::new(
            document.revision(),
            ChangeSet::single(Change::new(TextRange::empty(at), text)),
            TransactionKind::Typing,
        ))
        .unwrap();
    TextSize::new(at.get() + u32::try_from(text.len()).unwrap())
}

fn fresh(document: &Document, caret: TextSize) -> Arc<Projection> {
    let mut parsed = ParsedSource::parse(document.snapshot(), MarkdownDialect::obsidian());
    Pipeline::default().project(&mut parsed, caret)
}

fn assert_same_projection(after: &Projection, fresh: &Projection) {
    assert_eq!(after.status(), fresh.status());
    assert_eq!(after.text(), fresh.text());
    assert_eq!(after.map(), fresh.map());
    assert_eq!(after.widgets(), fresh.widgets());
    assert_eq!(after.styles(), fresh.styles());
    assert_eq!(after.reveal_groups(), fresh.reveal_groups());
    assert_eq!(
        after.structural_padding_spans(),
        fresh.structural_padding_spans()
    );
    assert_eq!(
        after
            .blocks()
            .iter()
            .map(|b| (b.source_range(), b.projected_range()))
            .collect::<Vec<_>>(),
        fresh
            .blocks()
            .iter()
            .map(|b| (b.source_range(), b.projected_range()))
            .collect::<Vec<_>>()
    );
}

#[test]
fn local_multilingual_edits_share_payloads_but_rebase_widget_ranges() {
    for text in ["x", "\u{d55c}", "\u{8d70}\u{308b}", "\u{4e2d}\u{6587}"] {
        let mut document = Document::new(SOURCE).unwrap();
        let at = position(SOURCE, "word");
        let mut parsed = ParsedSource::parse(document.snapshot(), MarkdownDialect::obsidian());
        let mut pipeline = Pipeline::default();
        let old = pipeline.project(&mut parsed, at);
        let old_stops = ProjectedCaretStops::from_shared_projection(&old, None);

        let caret = insert(&mut document, at, text);
        assert!(
            parsed
                .try_paragraph_edit(&document.snapshot(), TextRange::empty(at), caret)
                .is_some()
        );
        let after = pipeline.project(&mut parsed, caret);
        assert!(pipeline.cache.reused_paragraph());
        let fresh = fresh(&document, caret);
        assert_same_projection(&after, &fresh);
        assert_eq!(
            ProjectedCaretStops::from_shared_projection(&after, Some(&old_stops)),
            ProjectedCaretStops::from_projection(&fresh)
        );

        assert_eq!(old.widgets().len(), 2);
        assert_eq!(old.widgets().len(), after.widgets().len());
        for (a, b) in old.widgets().iter().zip(after.widgets()) {
            assert_eq!(a.payload(), b.payload());
            assert_eq!(a.source_newline_count(), b.source_newline_count());
            assert_eq!(
                a.source_range().start().get() + u32::try_from(text.len()).unwrap(),
                b.source_range().start().get()
            );
            assert_ne!(a.projected_range(), b.projected_range());

            // The archival allocation feature intentionally keeps deep ownership.
            #[cfg(not(feature = "cost-profiling"))]
            if let (Some(old_table), Some(table)) = (a.table(), b.table()) {
                assert!(
                    std::ptr::eq(old_table.header(), table.header()),
                    "unchanged header must share backing storage"
                );
                assert!(
                    std::ptr::eq(old_table.rows(), table.rows()),
                    "unchanged rows must share backing storage"
                );
                assert!(
                    std::ptr::eq(old_table.alignments(), table.alignments()),
                    "unchanged alignments must share backing storage"
                );
            } else if let (Some(old_callout), Some(callout)) = (a.callout(), b.callout()) {
                assert!(
                    std::ptr::eq(old_callout.title(), callout.title()),
                    "unchanged title must share backing storage"
                );
                assert!(
                    std::ptr::eq(old_callout.body(), callout.body()),
                    "unchanged body must share backing storage"
                );
                assert!(
                    std::ptr::eq(old_callout.callout_type(), callout.callout_type()),
                    "unchanged type must share backing storage"
                );
                assert_eq!(callout.fold(), Some('+'));
            } else {
                panic!("expected a table or callout");
            }
        }
    }
}

#[test]
fn editing_inside_a_widget_reveals_source_and_publishes_fresh_payload() {
    for (token, table) in [("Apples", true), ("Heading", false)] {
        let mut document = Document::new(SOURCE).unwrap();
        let at = position(SOURCE, token);
        let outside = position(SOURCE, "word");
        let mut parsed = ParsedSource::parse(document.snapshot(), MarkdownDialect::obsidian());
        let mut pipeline = Pipeline::default();
        let old = pipeline.project(&mut parsed, outside);

        let caret = insert(&mut document, at, "New ");
        assert!(
            parsed
                .try_paragraph_edit(&document.snapshot(), TextRange::empty(at), caret)
                .is_none(),
            "widget content changes must use the ordinary rebuild"
        );
        let mut parsed = ParsedSource::parse(document.snapshot(), MarkdownDialect::obsidian());
        let editing = pipeline.project(&mut parsed, caret);
        assert!(!pipeline.cache.reused_paragraph());
        assert_same_projection(&editing, &fresh(&document, caret));
        assert!(
            !editing.widgets().iter().any(|w| if table {
                w.table().is_some()
            } else {
                w.callout().is_some()
            }),
            "the edited widget's source must be revealed"
        );

        let after = pipeline.project(&mut parsed, outside);
        assert_same_projection(&after, &fresh(&document, outside));
        if table {
            let data = |p: &Projection| {
                p.widgets()
                    .iter()
                    .find_map(|w| w.table().map(|t| t.rows()[0][0].clone()))
                    .unwrap()
            };
            assert_eq!(data(&old), "Apples");
            assert_eq!(data(&after), "New Apples");
        } else {
            let data = |p: &Projection| {
                p.widgets()
                    .iter()
                    .find_map(|w| w.callout().map(|c| c.title().to_owned()))
                    .unwrap()
            };
            assert_eq!(data(&old), "Heading");
            assert_eq!(data(&after), "New Heading");
        }
    }
}
