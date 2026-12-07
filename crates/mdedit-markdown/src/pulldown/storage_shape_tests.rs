use super::storage::{Profile, classify_metadata};
use crate::{SyntaxKind, SyntaxMetadata, SyntaxNode, SyntaxSnapshot};
use mdedit_core::{Revision, TextRange, TextSize};

#[test]
fn private_link_census_distinguishes_inline_values_from_heap_payloads() {
    use crate::{SyntaxLinkMetadata, SyntaxLinkType, metadata_text::MetadataText};
    use pulldown_cmark::CowStr;
    let range = TextRange::empty(TextSize::ZERO);
    let mut root = SyntaxNode::new(SyntaxKind::Document, range);
    let inline = SyntaxLinkMetadata::new(
        SyntaxLinkType::Inline,
        MetadataText::from_cow(CowStr::Borrowed("note"), true),
        MetadataText::from_cow(CowStr::Borrowed("1234567890123456"), true),
        MetadataText::from_cow(CowStr::Borrowed(""), true),
    );
    let heap = SyntaxLinkMetadata::new(
        SyntaxLinkType::Inline,
        "note".to_owned(),
        "1234567890123456".to_owned(),
        String::new(),
    );
    assert_eq!(inline, heap);
    root.push_child(
        SyntaxNode::new(SyntaxKind::Link, range).with_metadata(SyntaxMetadata::Link(inline)),
    );
    root.push_child(
        SyntaxNode::new(SyntaxKind::Image, range).with_metadata(SyntaxMetadata::Image(heap)),
    );
    let profile = Profile::collect(&SyntaxSnapshot::parsed(
        Revision::initial(),
        TextSize::ZERO,
        root,
    ));
    assert_eq!(profile.link_text, [1, 3, 4, 36]);
    assert_eq!(profile.metadata[9].boxes, 1);
    assert_eq!(profile.metadata[10].boxes, 1);
}

#[test]
fn storage_shapes_count_metadata_values_and_actual_backing_independently() {
    let range = TextRange::empty(TextSize::ZERO);
    let values = [
        SyntaxMetadata::Heading {
            id: None,
            classes: vec![],
            attributes: vec![],
        },
        SyntaxMetadata::BlockQuote { kind: None },
        SyntaxMetadata::List { start: None },
    ];
    let mut root = SyntaxNode::new(SyntaxKind::Document, range);
    let mut expected_bytes = 0;
    for (index, value) in values.into_iter().enumerate() {
        assert_eq!(classify_metadata(&value), Some(index * 2));
        // Metadata value, not SyntaxKind, defines its storage category.
        let node = SyntaxNode::new(SyntaxKind::Text, range).with_metadata(value);
        expected_bytes += node.metadata_heap_bytes();
        root.push_child(node);
    }
    let snapshot = SyntaxSnapshot::parsed(Revision::initial(), TextSize::ZERO, root);
    let profile = Profile::collect(&snapshot);
    assert_eq!(profile.metadata.iter().map(|m| m.nodes).sum::<usize>(), 3);
    assert_eq!(
        profile.metadata.iter().map(|m| m.bytes).sum::<usize>(),
        expected_bytes
    );
    assert_eq!(profile.children.iter().map(|m| m.nodes).sum::<usize>(), 4);
    assert_eq!(classify_metadata(&SyntaxMetadata::None), None);
}

#[test]
fn math_first_shapes_distinguish_empty_single_wide_and_other_paragraphs() {
    let range = TextRange::empty(TextSize::ZERO);
    let mut root = SyntaxNode::new(SyntaxKind::Document, range);
    let mut capacity = 0;
    for width in [1, 2] {
        let mut node = SyntaxNode::new(SyntaxKind::Paragraph, range);
        node.push_child(
            SyntaxNode::new(SyntaxKind::DisplayMath, range).with_metadata(
                SyntaxMetadata::DisplayMath {
                    content: "한🙂".into(),
                },
            ),
        );
        if width == 2 {
            node.push_child(SyntaxNode::new(SyntaxKind::Text, range));
        }
        capacity += node.child_capacity();
        root.push_child(node);
    }
    root.push_child(SyntaxNode::new(SyntaxKind::Paragraph, range));
    let mut plain = SyntaxNode::new(SyntaxKind::Paragraph, range);
    plain.push_child(SyntaxNode::new(SyntaxKind::Text, range));
    root.push_child(plain);
    let snapshot = SyntaxSnapshot::parsed(Revision::initial(), TextSize::ZERO, root);
    let profile = Profile::collect(&snapshot);
    let math = profile.children[0];
    assert_eq!(
        (math.nodes, math.elements, math.one, math.wide),
        (2, 3, 1, 1)
    );
    assert_eq!(math.slots, capacity);
    assert_eq!(profile.children[1].nodes, 2);
    assert_eq!(profile.children.iter().map(|m| m.nodes).sum::<usize>(), 9);
}
