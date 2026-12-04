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
    }
}
