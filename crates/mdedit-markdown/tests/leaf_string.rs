#![cfg(feature = "consumer-kernel")]
use mdedit_core::{TextRange, TextSize};
use mdedit_markdown::{
    SyntaxKind, SyntaxMetadata, profile_copy_leaf_string_input, profile_leaf_metadata_node,
    profile_leaf_string_convert,
};
use pulldown_cmark::{CowStr, InlineStr};

#[test]
fn production_leaf_kernels_keep_owned_utf8_values_and_clone_independence() {
    let detached = {
        let source = String::from("detached 한🙂");
        profile_leaf_string_convert(CowStr::Borrowed(&source))
    };
    assert_eq!(detached, "detached 한🙂");
    for text in [
        "",
        "a",
        "\0",
        "한🙂",
        "long 한글 🙂 content that cannot be inlined",
    ] {
        let source = text.to_owned();
        let mut cases = vec![
            CowStr::Borrowed(source.as_str()),
            CowStr::Boxed(source.clone().into_boxed_str()),
        ];
        if let Ok(value) = InlineStr::try_from(text) {
            cases.push(CowStr::Inlined(value));
        }
        for cow in cases {
            let boxed_pointer = if let CowStr::Boxed(value) = &cow {
                Some(value.as_ptr())
            } else {
                None
            };
            let value = profile_leaf_string_convert(cow);
            assert_eq!(value, text);
            if !text.is_empty()
                && let Some(pointer) = boxed_pointer
            {
                assert_eq!(pointer, value.as_ptr());
            }
            for kind in [
                SyntaxKind::InlineCode,
                SyntaxKind::InlineMath,
                SyntaxKind::DisplayMath,
                SyntaxKind::FootnoteReference,
            ] {
                let value = value.clone();
                let pointer = value.as_ptr();
                let range = TextRange::new(TextSize::new(1), TextSize::new(7)).unwrap();
                let node = profile_leaf_metadata_node(kind, range, value);
                assert_eq!(node.kind(), kind);
                assert_eq!(node.range(), range);
                assert!(node.children().is_empty());
                let content = |metadata: &SyntaxMetadata| match metadata {
                    SyntaxMetadata::InlineCode { content }
                    | SyntaxMetadata::InlineMath { content }
                    | SyntaxMetadata::DisplayMath { content }
                    | SyntaxMetadata::FootnoteReference { label: content } => content.clone(),
                    _ => panic!("wrong leaf metadata"),
                };
                assert_eq!(content(node.metadata()), text);
                if !text.is_empty() {
                    let borrowed = match node.metadata() {
                        SyntaxMetadata::InlineCode { content }
                        | SyntaxMetadata::InlineMath { content }
                        | SyntaxMetadata::DisplayMath { content }
                        | SyntaxMetadata::FootnoteReference { label: content } => content,
                        _ => unreachable!(),
                    };
                    assert_eq!(borrowed.as_ptr(), pointer);
                    let cloned = node.clone();
                    assert_eq!(content(cloned.metadata()), text);
                    let clone_pointer = match cloned.metadata() {
                        SyntaxMetadata::InlineCode { content }
                        | SyntaxMetadata::InlineMath { content }
                        | SyntaxMetadata::DisplayMath { content }
                        | SyntaxMetadata::FootnoteReference { label: content } => content.as_ptr(),
                        _ => unreachable!(),
                    };
                    assert_ne!(clone_pointer, pointer);
                }
                assert!(format!("{node:?}").contains("metadata"));
            }
        }
        drop(source);
    }
}

#[test]
#[should_panic(expected = "leaf metadata kind")]
fn metadata_kernel_rejects_nonleaf_kind() {
    profile_leaf_metadata_node(
        SyntaxKind::Paragraph,
        TextRange::new(TextSize::new(0), TextSize::new(0)).unwrap(),
        String::new(),
    );
}

#[test]
fn prepared_copies_preserve_short_boxed_representation_and_ownership() {
    let borrowed = CowStr::Borrowed("한🙂");
    let boxed = CowStr::Boxed("a".to_owned().into_boxed_str());
    let inline = CowStr::Inlined(InlineStr::try_from("a").unwrap());
    assert!(matches!(
        profile_copy_leaf_string_input(&borrowed),
        CowStr::Borrowed(_)
    ));
    assert!(matches!(
        profile_copy_leaf_string_input(&inline),
        CowStr::Inlined(_)
    ));
    let copied = profile_copy_leaf_string_input(&boxed);
    assert!(matches!(copied, CowStr::Boxed(_)));
    assert_eq!(copied.as_ref(), boxed.as_ref());
    assert_ne!(copied.as_ptr(), boxed.as_ptr());
    drop(boxed);
    assert_eq!(profile_leaf_string_convert(copied), "a");
}
