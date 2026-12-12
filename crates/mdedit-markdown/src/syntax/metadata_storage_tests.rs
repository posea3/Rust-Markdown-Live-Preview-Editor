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

#[test]
fn finite_scalar_and_empty_payloads_keep_values_without_metadata_boxes() {
    const ORDERED: &SyntaxMetadata = CommonMetadata::OrderedOne.value();
    assert_eq!(ORDERED, &SyntaxMetadata::List { start: Some(1) });
    use crate::{SyntaxCodeBlockKind as Code, SyntaxMetadataBlockKind as Block};
    let mut empty = String::with_capacity(64);
    empty.clear();
    let values = vec![
        SyntaxMetadata::List { start: Some(1) },
        SyntaxMetadata::CodeBlock {
            kind: Code::Indented,
        },
        SyntaxMetadata::CodeBlock {
            kind: Code::Fenced { info: empty },
        },
        SyntaxMetadata::MetadataBlock { kind: Block::Yaml },
        SyntaxMetadata::MetadataBlock {
            kind: Block::Pluses,
        },
        SyntaxMetadata::InlineCode {
            content: String::new(),
        },
        SyntaxMetadata::InlineMath {
            content: String::new(),
        },
        SyntaxMetadata::DisplayMath {
            content: String::new(),
        },
        SyntaxMetadata::FootnoteDefinition {
            label: String::new(),
        },
        SyntaxMetadata::FootnoteReference {
            label: String::new(),
        },
        SyntaxMetadata::Table {
            alignments: Vec::with_capacity(8),
        },
    ];
    for value in values.into_iter().chain(
        [
            SyntaxBlockQuoteKind::Note,
            SyntaxBlockQuoteKind::Tip,
            SyntaxBlockQuoteKind::Important,
            SyntaxBlockQuoteKind::Warning,
            SyntaxBlockQuoteKind::Caution,
        ]
        .map(|kind| SyntaxMetadata::BlockQuote { kind: Some(kind) }),
    ) {
        let expected = value.clone();
        let node = SyntaxNode::new(SyntaxKind::Text, TextRange::empty(TextSize::ZERO))
            .with_metadata(value);
        assert_eq!(node.metadata(), &expected);
        assert_eq!(node.clone(), node);
        assert_eq!(format!("{:?}", node.metadata()), format!("{expected:?}"));
        assert!(
            node.metadata.is_none(),
            "retained metadata box for {expected:?}"
        );
        assert_eq!(node.common_metadata.value(), &expected);
    }
    #[cfg(target_pointer_width = "64")]
    assert_eq!(size_of::<SyntaxNode>(), 48);
}

#[test]
fn nonempty_public_strings_and_uncommon_values_remain_independently_owned() {
    use crate::SyntaxCodeBlockKind;
    for value in [
        SyntaxMetadata::List { start: Some(2) },
        SyntaxMetadata::List {
            start: Some(u64::MAX),
        },
        SyntaxMetadata::CodeBlock {
            kind: SyntaxCodeBlockKind::Fenced {
                info: "한🙂rust".into(),
            },
        },
        SyntaxMetadata::InlineCode {
            content: "owned".into(),
        },
        SyntaxMetadata::InlineMath {
            content: "owned".into(),
        },
        SyntaxMetadata::DisplayMath {
            content: "owned".into(),
        },
        SyntaxMetadata::FootnoteDefinition {
            label: "owned".into(),
        },
        SyntaxMetadata::FootnoteReference {
            label: "owned".into(),
        },
    ] {
        let expected = value.clone();
        let node = SyntaxNode::new(SyntaxKind::Text, TextRange::empty(TextSize::ZERO))
            .with_metadata(value);
        assert!(node.metadata.is_some());
        let mut clone = node.metadata().clone();
        drop(node);
        assert_eq!(clone, expected);
        if let SyntaxMetadata::InlineCode { content } = &mut clone {
            content.push('!');
        }
        if let SyntaxMetadata::InlineCode { content } = &expected {
            assert_eq!(content, "owned");
        }
    }
}
#[test]
fn owned_metadata_store_moves_nonempty_payloads_and_keeps_empty_canonical() {
    use crate::{SyntaxKind, SyntaxMetadata, SyntaxNode};
    use mdedit_core::{TextRange, TextSize};
    let range = TextRange::new(TextSize::new(1), TextSize::new(7)).unwrap();
    for kind in [
        SyntaxKind::InlineCode,
        SyntaxKind::InlineMath,
        SyntaxKind::DisplayMath,
        SyntaxKind::FootnoteReference,
    ] {
        let text = String::from("owned 한🙂");
        let pointer = text.as_ptr();
        let metadata = match kind {
            SyntaxKind::InlineCode => SyntaxMetadata::InlineCode { content: text },
            SyntaxKind::InlineMath => SyntaxMetadata::InlineMath { content: text },
            SyntaxKind::DisplayMath => SyntaxMetadata::DisplayMath { content: text },
            SyntaxKind::FootnoteReference => SyntaxMetadata::FootnoteReference { label: text },
            _ => unreachable!(),
        };
        let node = SyntaxNode::new(kind, range).store_owned_metadata(metadata);
        let content = match node.metadata() {
            SyntaxMetadata::InlineCode { content }
            | SyntaxMetadata::InlineMath { content }
            | SyntaxMetadata::DisplayMath { content }
            | SyntaxMetadata::FootnoteReference { label: content } => content,
            _ => unreachable!(),
        };
        assert_eq!(content, "owned 한🙂");
        assert_eq!(content.as_ptr(), pointer);
        assert_eq!(node.range(), range);
        let clone = node.clone();
        assert_eq!(node, clone);
        assert_ne!(node.metadata() as *const _, clone.metadata() as *const _);
    }
    let empty = SyntaxNode::new(SyntaxKind::InlineCode, range).store_owned_metadata(
        SyntaxMetadata::InlineCode {
            content: String::with_capacity(32),
        },
    );
    assert!(empty.metadata.is_none());
    assert!(
        matches!(empty.metadata(), SyntaxMetadata::InlineCode { content } if content.is_empty())
    );
}
