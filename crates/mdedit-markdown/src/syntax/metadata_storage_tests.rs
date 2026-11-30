use super::*;
use crate::{SyntaxAttribute, SyntaxBlockQuoteKind};

fn empty_heading() -> SyntaxMetadata {
    SyntaxMetadata::Heading {
        id: None,
        classes: vec![],
        attributes: vec![],
    }
}

#[test]
fn canonical_value_transitions_keep_default_none_const_equality_and_owned_data() {
    static EMPTY: SyntaxNode =
        SyntaxNode::new(SyntaxKind::Heading(2), TextRange::empty(TextSize::ZERO));
    const VIEW: &SyntaxMetadata = EMPTY.metadata();
    assert_eq!(VIEW, &SyntaxMetadata::None);
    let budget = 4 * size_of::<usize>() + size_of::<TextRange>() + align_of::<usize>();
    assert!(
        size_of::<SyntaxNode>() <= budget,
        "node grew beyond its previous target budget"
    );
    let values = [
        empty_heading(),
        SyntaxMetadata::BlockQuote { kind: None },
        SyntaxMetadata::BlockQuote {
            kind: Some(SyntaxBlockQuoteKind::Warning),
        },
        SyntaxMetadata::List { start: None },
        SyntaxMetadata::List { start: Some(2) },
        SyntaxMetadata::Heading {
            id: Some("한🙂".into()),
            classes: vec!["owned".into()],
            attributes: vec![SyntaxAttribute::new("data-x".into(), Some("값".into()))],
        },
        SyntaxMetadata::None,
        empty_heading(),
    ];
    let range = TextRange::empty(TextSize::ZERO);
    let mut node = SyntaxNode::new(SyntaxKind::Text, range);
    for value in values {
        let expected = value.clone();
        node = node.with_metadata(value);
        assert_eq!(node.metadata(), &expected);
        assert_eq!(
            node,
            SyntaxNode::new(SyntaxKind::Text, range).with_metadata(expected.clone())
        );
        let clone = node.clone();
        assert_eq!(format!("{clone:?}"), format!("{node:?}"));
        assert_eq!(clone.metadata(), &expected);
    }
    let copy = node.metadata().clone();
    drop(node);
    let SyntaxMetadata::Heading { mut classes, .. } = copy else {
        panic!("heading missing")
    };
    classes.push("local".into());
    assert_eq!(
        SyntaxNode::new(SyntaxKind::Text, range)
            .with_metadata(empty_heading())
            .metadata(),
        &empty_heading()
    );
}

#[cfg(feature = "parse-allocation-profiling")]
#[test]
fn common_metadata_backing_budget_covers_all_three_values_and_reserved_empty_vectors() {
    let range = TextRange::empty(TextSize::ZERO);
    let mut bytes = 0;
    for index in 0..1024 {
        let value = match index % 3 {
            0 => SyntaxMetadata::Heading {
                id: None,
                classes: Vec::with_capacity(16),
                attributes: Vec::with_capacity(8),
            },
            1 => SyntaxMetadata::BlockQuote { kind: None },
            _ => SyntaxMetadata::List { start: None },
        };
        let expected = value.clone();
        let node = SyntaxNode::new(SyntaxKind::Text, range).with_metadata(value);
        assert_eq!(node.metadata(), &expected);
        bytes += node.metadata_heap_bytes();
    }
    assert_eq!(
        bytes, 0,
        "empty scalar metadata retained {bytes} backing bytes"
    );
}

#[test]
fn math_first_paragraphs_keep_empty_wide_unicode_order_and_plain_policy() {
    let range = TextRange::empty(TextSize::ZERO);
    for count in [0, 1, 2, 3, 4, 5, 257] {
        let mut node = SyntaxNode::new(SyntaxKind::Paragraph, range);
        for index in 0..count {
            let child = if index == 0 {
                SyntaxNode::new(SyntaxKind::DisplayMath, range).with_metadata(
                    SyntaxMetadata::DisplayMath {
                        content: "한🙂\r\n".into(),
                    },
                )
            } else {
                SyntaxNode::new(SyntaxKind::Heading((index % 6 + 1) as u8), range)
            };
            node.push_child(child);
        }
        if count == 0 {
            assert_eq!(node.children.capacity(), 0);
        }
        if count == 1 {
            assert!(
                node.children.capacity() <= 1,
                "single math paragraph over-reserved"
            );
        }
        let clone = node.clone();
        drop(node);
        assert_eq!(clone.children().len(), count);
        if count > 0 {
            assert_eq!(
                clone.children()[0].metadata(),
                &SyntaxMetadata::DisplayMath {
                    content: "한🙂\r\n".into()
                }
            );
        }
        for index in 1..count {
            assert_eq!(
                clone.children()[index].kind(),
                SyntaxKind::Heading((index % 6 + 1) as u8)
            );
        }
    }
    let mut plain = SyntaxNode::new(SyntaxKind::Paragraph, range);
    plain.push_child(SyntaxNode::new(SyntaxKind::Text, range));
    assert_eq!(plain.children.capacity(), 4);
}
