use super::*;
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
