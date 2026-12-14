use super::*;
use crate::{SyntaxBlockQuoteKind as Quote, SyntaxMetadata};

#[test]
fn known_common_metadata_replaces_owned_payload_and_preserves_public_value_and_range() {
    let range = TextRange::new(TextSize::new(2), TextSize::new(9)).unwrap();
    let cases = [
        (
            CommonMetadata::Heading,
            SyntaxKind::Heading(2),
            SyntaxMetadata::Heading {
                id: None,
                classes: Vec::new(),
                attributes: Vec::new(),
            },
        ),
        (
            CommonMetadata::List,
            SyntaxKind::List { ordered: false },
            SyntaxMetadata::List { start: None },
        ),
        (
            CommonMetadata::OrderedOne,
            SyntaxKind::List { ordered: true },
            SyntaxMetadata::List { start: Some(1) },
        ),
    ];
    for (common, kind, expected) in cases {
        let node = SyntaxNode::new(kind, range)
            .with_metadata(SyntaxMetadata::FootnoteReference {
                label: "old owned 한🙂".to_owned(),
            })
            .with_common_metadata(common);
        assert_eq!(node.kind(), kind);
        assert_eq!(node.range(), range);
        assert_eq!(node.metadata(), &expected);
        assert!(
            node.metadata.is_none(),
            "common payload must not acquire a box"
        );
        assert!(node.children().is_empty());
        assert_eq!(node.clone(), node);
    }
    for kind in [
        None,
        Some(Quote::Note),
        Some(Quote::Tip),
        Some(Quote::Important),
        Some(Quote::Warning),
        Some(Quote::Caution),
    ] {
        let node = SyntaxNode::new(SyntaxKind::BlockQuote, range)
            .with_common_metadata(CommonMetadata::from_quote(kind));
        assert_eq!(node.metadata(), &SyntaxMetadata::BlockQuote { kind });
        assert!(node.metadata.is_none());
        assert_eq!(node.range(), range);
    }
}
