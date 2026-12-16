use super::*;

#[test]
fn single_delimiter_group_avoids_heap_without_changing_value_or_layout() {
    use mdedit_core::Document;
    use mdedit_markdown::{
        BlockCache, DelimiterResolver, MarkdownDialect, MarkdownParser, PulldownCmarkParser,
    };
    fn assert_send_sync<T: Send + Sync>() {}
    assert_send_sync::<RevealGroup>();
    assert_eq!(size_of::<RevealGroup>(), 40);
    assert_eq!(size_of::<DelimiterStorage>(), 24);
    for source in ["# h\n", "> a\n> b\n> c\n", ""] {
        let doc = Document::new(source).unwrap().snapshot();
        let syntax = PulldownCmarkParser.parse(&doc, &MarkdownDialect::obsidian());
        let blocks = BlockCache::new().reconcile(&doc, &syntax).unwrap();
        let delimiters = DelimiterResolver.resolve(&doc, &syntax).unwrap();
        let build = || {
            Projection::build(
                &doc,
                &syntax,
                &blocks,
                &delimiters,
                RevealPolicy::SourceVisible,
                &RevealContext::new(),
            )
            .unwrap()
        };
        let before = crate::cost_profile::with_group_baseline(true, build);
        let start = crate::cost_profile::work_snapshot();
        let after = build();
        let work = crate::cost_profile::work_snapshot()
            .checked_delta_since(start)
            .unwrap();
        assert_eq!(format!("{before:#?}"), format!("{after:#?}"));
        assert_eq!(before.reveal_groups(), after.reveal_groups());
        assert_eq!(after.reveal_groups(), after.clone().reveal_groups());
        assert!(after.profile_reveal_heap_capacity() <= before.profile_reveal_heap_capacity());
        if source == "# h\n" {
            let span = after.reveal_groups()[0].delimiters()[0];
            assert_eq!(
                format!("{:?}", DelimiterStorage::One(span)),
                format!("{:?}", vec![span])
            );
            assert_eq!(
                format!("{:#?}", DelimiterStorage::One(span)),
                format!("{:#?}", vec![span])
            );
            assert_eq!(after.reveal_groups().len(), 1);
            assert_eq!(after.profile_reveal_heap_capacity(), 40);
            assert_eq!(work.inline_groups, 1);
            assert_eq!(work.reveal_slots, 0);
        }
        if source.is_empty() {
            assert_eq!(after.profile_reveal_heap_capacity(), 0);
        }
    }
}

#[test]
#[cfg(target_pointer_width = "64")]
fn protocol2_retained_capacity_layout_is_pinned() {
    assert_eq!(std::mem::size_of::<RevealGroup>(), 40);
    assert_eq!(std::mem::size_of::<DelimiterSpan>(), 12);
}

#[test]
fn grouping_preserves_duplicate_spans_and_stops_at_first_unowned() {
    use mdedit_core::Document;
    use mdedit_markdown::{
        DelimiterResolver, MarkdownDialect, MarkdownParser, PulldownCmarkParser,
    };
    let document = Document::new("***nested*** [**link**](target) **tail**")
        .unwrap()
        .snapshot();
    let syntax = PulldownCmarkParser.parse(&document, &MarkdownDialect::obsidian());
    let delimiters = DelimiterResolver.resolve(&document, &syntax).unwrap();
    let mut spans = delimiters.spans().to_vec();
    spans.reverse();
    spans.push(spans[0]);
    spans.push(spans[1]);
    let owners = OwnerLookup::for_kinds(syntax.root(), spans.iter().map(DelimiterSpan::owner));
    let old = crate::cost_profile::with_traversal_baseline(true, || {
        group_reveal_delimiters(&owners, &spans)
    })
    .unwrap();
    let new = group_reveal_delimiters(&owners, &spans).unwrap();
    let materialize = |g| {
        materialize_reveal_groups("", g, RevealPolicy::SourceVisible, &RevealContext::new())
            .unwrap()
    };
    assert_eq!(materialize(old), materialize(new));
    let missing = OwnerLookup::for_kinds(syntax.root(), []);
    for baseline in [true, false] {
        let before = crate::cost_profile::work_snapshot();
        let result = crate::cost_profile::with_traversal_baseline(baseline, || {
            group_reveal_delimiters(&missing, &spans)
        });
        assert!(matches!(
            result,
            Err(ProjectionFallbackReason::UnownedDelimiter)
        ));
        assert_eq!(
            crate::cost_profile::work_snapshot()
                .checked_delta_since(before)
                .unwrap()
                .owner_queries,
            1
        );
    }
}
fn text(capacity: usize) -> String {
    let mut value = String::with_capacity(capacity);
    value.push('x');
    value
}

#[test]
fn payload_capacity_census_includes_unused_nested_storage() {
    let mut header = Vec::with_capacity(4);
    header.push(text(53));
    let mut row = Vec::with_capacity(6);
    row.push(text(59));
    let mut rows = Vec::with_capacity(5);
    rows.push(row);
    let table = WidgetPayload::Table(TableWidgetData {
        alignments: Vec::with_capacity(3),
        header,
        rows,
        source_newlines: None,
    });
    let table_bytes = 3 * std::mem::size_of::<SyntaxTableAlignment>()
        + 4 * std::mem::size_of::<String>()
        + 53
        + 5 * std::mem::size_of::<Vec<String>>()
        + 6 * std::mem::size_of::<String>()
        + 59;
    let cases = [
        (WidgetPayload::None, 0),
        (WidgetPayload::TaskCheckbox { checked: true }, 0),
        (
            WidgetPayload::Image(ImageWidgetData {
                destination: text(11),
                title: text(13),
                alt: text(17),
            }),
            41,
        ),
        (
            WidgetPayload::DisplayMath(MathWidgetData { tex: text(19) }),
            19,
        ),
        (
            WidgetPayload::Callout(CalloutWidgetData {
                callout_type: text(23),
                title: text(29),
                fold: None,
                body: text(31),
                source_newlines: None,
            }),
            83,
        ),
        (
            WidgetPayload::CustomEmbed(CustomEmbedWidgetData {
                target: text(37),
                path: text(41),
                fragment: Some(text(43)),
                display: Some(text(47)),
            }),
            168,
        ),
        (table, table_bytes),
    ];
    for (payload, expected) in cases {
        assert_eq!(payload_heap_capacity(&payload), expected);
        let cloned = payload.clone();
        let mut moved = payload;
        compact_widget_payload(&mut moved);
        assert_eq!(moved, cloned);
        assert_eq!(
            payload_heap_capacity(&moved),
            payload_heap_capacity(&cloned)
        );
    }
}

#[test]
fn consumed_widget_payloads_match_clones_without_retaining_unused_capacity() {
    let range = TextRange::new(TextSize::ZERO, TextSize::new(1)).unwrap();
    let map = ProjectionMap::from_concealed(TextSize::new(1), vec![]).unwrap();
    let mut header = Vec::with_capacity(64);
    header.push(text(1024));
    let payload = WidgetPayload::Table(TableWidgetData {
        alignments: Vec::with_capacity(64),
        header,
        rows: Vec::with_capacity(32),
        source_newlines: None,
    });
    let candidate = WidgetCandidate {
        kind: WidgetKind::Table,
        payload: payload.clone(),
        source_range: range,
        conceal_range: range,
        active: false,
    };
    let before =
        crate::cost_profile::with_baseline(true, || project_widgets(vec![candidate], &map))
            .unwrap();
    let after = project_widgets(
        vec![WidgetCandidate {
            kind: WidgetKind::Table,
            payload,
            source_range: range,
            conceal_range: range,
            active: false,
        }],
        &map,
    )
    .unwrap();
    assert_eq!(before, after);
    assert_eq!(after.capacity(), 1);
    assert_eq!(
        payload_heap_capacity(after[0].payload()),
        payload_heap_capacity(before[0].payload())
    );
}
