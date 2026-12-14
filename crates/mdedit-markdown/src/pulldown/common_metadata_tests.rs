use super::*;
use pulldown_cmark::CowStr;

fn make(tag: Tag<'_>) -> SyntaxNode {
    node_from_tag(
        tag,
        TextRange::new(TextSize::new(1), TextSize::new(11)).unwrap(),
        #[cfg(feature = "parse-allocation-profiling")]
        None,
    )
}
#[test]
fn common_tag_origin_keeps_reserved_empty_fields_and_noncommon_fallbacks() {
    let empty = make(Tag::Heading {
        level: HeadingLevel::H2,
        id: None,
        classes: Vec::with_capacity(8),
        attrs: Vec::with_capacity(8),
    });
    assert_eq!(
        empty.metadata(),
        &SyntaxMetadata::Heading {
            id: None,
            classes: Vec::new(),
            attributes: Vec::new()
        }
    );
    assert_eq!(empty.kind(), SyntaxKind::Heading(2));
    let id = make(Tag::Heading {
        level: HeadingLevel::H2,
        id: Some(CowStr::Borrowed("")),
        classes: Vec::new(),
        attrs: Vec::new(),
    });
    assert_eq!(
        id.metadata(),
        &SyntaxMetadata::Heading {
            id: Some(String::new()),
            classes: Vec::new(),
            attributes: Vec::new()
        }
    );
    let fields = make(Tag::Heading {
        level: HeadingLevel::H3,
        id: Some(CowStr::Borrowed("한🙂")),
        classes: vec![CowStr::Borrowed("class")],
        attrs: vec![(CowStr::Borrowed("x"), Some(CowStr::Borrowed("value")))],
    });
    let SyntaxMetadata::Heading {
        id,
        classes,
        attributes,
    } = fields.metadata()
    else {
        panic!("heading required")
    };
    assert_eq!(id.as_deref(), Some("한🙂"));
    assert_eq!(classes, &["class"]);
    assert_eq!(attributes[0].name(), "x");
    assert_eq!(attributes[0].value(), Some("value"));
    let cloned = fields.clone();
    drop(fields);
    assert!(format!("{cloned:?}").contains("한🙂"));
    for start in [None, Some(0), Some(1), Some(7), Some(u64::MAX)] {
        let node = make(Tag::List(start));
        assert_eq!(
            node.kind(),
            SyntaxKind::List {
                ordered: start.is_some()
            }
        );
        assert_eq!(node.metadata(), &SyntaxMetadata::List { start });
        assert_eq!(
            node.range(),
            TextRange::new(TextSize::new(1), TextSize::new(11)).unwrap()
        );
    }
}
