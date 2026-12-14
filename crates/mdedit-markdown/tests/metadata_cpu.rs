#![cfg(feature = "consumer-kernel")]
use mdedit_core::{TextRange, TextSize};
use mdedit_markdown::{
    SyntaxCodeBlockKind, SyntaxKind, SyntaxLinkType, SyntaxMetadata, profile_metadata_inputs,
};

#[test]
fn prepared_nested_inputs_keep_full_ranges_and_preorder_without_children() {
    let inputs = profile_metadata_inputs("> # h\n");
    let nodes: Vec<_> = inputs.into_iter().map(|v| v.assemble()).collect();
    assert_eq!(nodes.len(), 2);
    assert_eq!(nodes[0].kind(), SyntaxKind::BlockQuote);
    assert_eq!(nodes[1].kind(), SyntaxKind::Heading(1));
    assert_eq!(nodes[0].range(), range(0, 6));
    assert_eq!(nodes[1].range(), range(2, 6));
    assert!(nodes.iter().all(|n| n.children().is_empty()));
    let link = profile_metadata_inputs("**[x](dest)**")
        .pop()
        .unwrap()
        .assemble();
    assert_eq!(link.kind(), SyntaxKind::Link);
    assert_eq!(link.range(), range(2, 11));
    let code = profile_metadata_inputs("*`한🙂`*")
        .pop()
        .unwrap()
        .assemble();
    assert_eq!(code.kind(), SyntaxKind::InlineCode);
    assert_eq!(code.range(), range(1, 10));
}
fn range(start: u32, end: u32) -> TextRange {
    TextRange::new(TextSize::new(start), TextSize::new(end)).unwrap()
}

#[test]
fn short_boxed_parser_fields_survive_preparation_without_changing_representation() {
    let input = profile_metadata_inputs("[x](dest \"title\")")
        .pop()
        .unwrap();
    // Raw parser supplies Borrowed destination/id and an owned short title.
    assert_eq!(input.input_census(), [2, 0, 1, 9]);
    let copied = input.duplicate_preserving_input();
    assert_eq!(copied.input_census(), [2, 0, 1, 9]);
    let original = input.assemble();
    let duplicate = copied.assemble();
    assert_eq!(original, duplicate);
    match duplicate.metadata() {
        SyntaxMetadata::Link(link) => {
            assert_eq!(link.kind(), SyntaxLinkType::Inline);
            assert_eq!(link.destination(), "dest");
            assert_eq!(link.title(), "title");
            assert_eq!(link.reference(), "");
        }
        _ => panic!("link metadata required"),
    }
}

#[test]
fn assembled_metadata_owns_text_after_input_source_and_other_clones_are_dropped() {
    let nodes = {
        let source = "`한🙂` $a$\n\n```rust 한🙂\nbody\n```\n\n[a](long-destination-over-fifteen-bytes \"title\")".to_owned();
        profile_metadata_inputs(&source)
            .into_iter()
            .map(|v| v.assemble())
            .collect::<Vec<_>>()
    };
    let code = nodes
        .iter()
        .find(|n| n.kind() == SyntaxKind::InlineCode)
        .unwrap();
    assert_eq!(
        code.metadata(),
        &SyntaxMetadata::InlineCode {
            content: "한🙂".to_owned()
        }
    );
    let fence = nodes
        .iter()
        .find(|n| n.kind() == SyntaxKind::CodeBlock)
        .unwrap();
    assert_eq!(
        fence.metadata(),
        &SyntaxMetadata::CodeBlock {
            kind: SyntaxCodeBlockKind::Fenced {
                info: "rust 한🙂".to_owned()
            }
        }
    );
    let cloned = nodes.clone();
    if let (SyntaxMetadata::Link(a), SyntaxMetadata::Link(b)) = (
        nodes
            .iter()
            .find(|n| n.kind() == SyntaxKind::Link)
            .unwrap()
            .metadata(),
        cloned
            .iter()
            .find(|n| n.kind() == SyntaxKind::Link)
            .unwrap()
            .metadata(),
    ) {
        assert_eq!(a, b);
        assert_ne!(a.destination().as_ptr(), b.destination().as_ptr());
    } else {
        panic!("independent link metadata required");
    }
    drop(nodes);
    assert!(format!("{cloned:?}").contains("rust 한🙂"));
}

#[test]
fn ordinary_text_and_container_only_events_do_not_become_metadata_work() {
    assert!(profile_metadata_inputs("").is_empty());
    assert!(profile_metadata_inputs("plain **bold**\n\n---\n").is_empty());
}

#[test]
fn source_kind_counts_include_empty_fields_without_counting_nontext_scalars() {
    let inputs = profile_metadata_inputs("> x\n\n1. y\n\n```\nz\n```\n");
    assert_eq!(inputs.len(), 3);
    assert_eq!(inputs[0].input_census(), [0, 0, 0, 0]);
    assert_eq!(inputs[1].input_census(), [0, 0, 0, 0]);
    let copied = inputs[2].duplicate_preserving_input();
    assert_eq!(copied.input_census(), inputs[2].input_census());
    assert!(
        matches!(copied.assemble().metadata(), SyntaxMetadata::CodeBlock { kind: SyntaxCodeBlockKind::Fenced { info } } if info.is_empty())
    );
}
