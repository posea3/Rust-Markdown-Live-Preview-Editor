use super::ownership::{Counters, Field, Representation, describe, measure};
use super::*;
use pulldown_cmark::CowStr;
use std::cell::Cell;

fn metadata_values(node: &SyntaxNode) -> Vec<&str> {
    match node.metadata() {
        SyntaxMetadata::Heading {
            id,
            classes,
            attributes,
        } => id
            .iter()
            .map(String::as_str)
            .chain(classes.iter().map(String::as_str))
            .chain(
                attributes
                    .iter()
                    .flat_map(|a| std::iter::once(a.name()).chain(a.value())),
            )
            .collect(),
        SyntaxMetadata::CodeBlock {
            kind: SyntaxCodeBlockKind::Fenced { info },
        } => vec![info],
        SyntaxMetadata::FootnoteDefinition { label }
        | SyntaxMetadata::FootnoteReference { label } => vec![label],
        SyntaxMetadata::InlineCode { content }
        | SyntaxMetadata::InlineMath { content }
        | SyntaxMetadata::DisplayMath { content } => vec![content],
        SyntaxMetadata::Link(link) | SyntaxMetadata::Image(link) => {
            vec![link.destination(), link.title(), link.reference()]
        }
        _ => Vec::new(),
    }
}

#[test]
fn all_metadata_fields_reuse_boxed_buffers_and_keep_borrowed_inline_values_owned() {
    for representation in [
        Representation::Boxed,
        Representation::Borrowed,
        Representation::Inlined,
    ] {
        let profile = Counters::default();
        let mut expected = Vec::new();
        let mut pointers = Vec::new();
        let mut make = || {
            let value = match representation {
                Representation::Boxed => {
                    CowStr::Boxed("한🙂 owned metadata beyond inline capacity".into())
                }
                Representation::Borrowed => CowStr::Borrowed("한"),
                Representation::Inlined => CowStr::from('한'),
            };
            expected.push(value.to_string());
            pointers.push(value.as_ptr());
            value
        };
        let range = TextRange::empty(TextSize::ZERO);
        let nodes = vec![
            node_from_tag(
                Tag::Heading {
                    level: HeadingLevel::H2,
                    id: Some(make()),
                    classes: vec![make()],
                    attrs: vec![(make(), Some(make()))],
                },
                range,
                Some(&profile),
            ),
            node_from_tag(
                Tag::CodeBlock(CodeBlockKind::Fenced(make())),
                range,
                Some(&profile),
            ),
            node_from_tag(Tag::FootnoteDefinition(make()), range, Some(&profile)),
            node_from_event(
                Event::Code(make()),
                range,
                Some(&profile),
                #[cfg(feature = "child-payload-profiling")]
                None,
            ),
            node_from_event(
                Event::InlineMath(make()),
                range,
                Some(&profile),
                #[cfg(feature = "child-payload-profiling")]
                None,
            ),
            node_from_event(
                Event::DisplayMath(make()),
                range,
                Some(&profile),
                #[cfg(feature = "child-payload-profiling")]
                None,
            ),
            node_from_event(
                Event::FootnoteReference(make()),
                range,
                Some(&profile),
                #[cfg(feature = "child-payload-profiling")]
                None,
            ),
            node_from_tag(
                Tag::Link {
                    link_type: LinkType::Inline,
                    dest_url: make(),
                    title: make(),
                    id: make(),
                },
                range,
                Some(&profile),
            ),
            node_from_tag(
                Tag::Image {
                    link_type: LinkType::Reference,
                    dest_url: make(),
                    title: make(),
                    id: make(),
                },
                range,
                Some(&profile),
            ),
        ];
        let values = nodes.iter().flat_map(metadata_values).collect::<Vec<_>>();
        assert_eq!(values.len(), 16);
        assert_eq!(values, expected);
        for (value, pointer) in values.iter().zip(&pointers) {
            if representation == Representation::Boxed {
                assert_eq!(value.as_ptr(), *pointer, "owned buffer was copied");
            }
            if representation == Representation::Borrowed {
                assert_ne!(value.as_ptr(), *pointer, "borrowed input must become owned");
            }
        }
        for field in [
            Field::Heading,
            Field::FencedInfo,
            Field::FootnoteDefinition,
            Field::InlineCode,
            Field::InlineMath,
            Field::DisplayMath,
            Field::FootnoteReference,
            Field::LinkDestination,
            Field::LinkTitle,
            Field::LinkReference,
            Field::ImageDestination,
            Field::ImageTitle,
            Field::ImageReference,
        ] {
            let work = profile.get(field, representation);
            assert!(work.calls > 0);
            let inline_link = representation != Representation::Boxed
                && matches!(
                    field,
                    Field::LinkDestination
                        | Field::LinkTitle
                        | Field::LinkReference
                        | Field::ImageDestination
                        | Field::ImageTitle
                        | Field::ImageReference
                );
            let expected_capacity = if inline_link {
                15 * work.calls
            } else {
                work.input_bytes
            };
            assert_eq!(
                work.output_capacity, expected_capacity,
                "output capacity must distinguish fixed inline storage from exact owned heap"
            );
        }
        let cloned = nodes.clone();
        drop(nodes);
        assert_eq!(
            cloned.iter().flat_map(metadata_values).collect::<Vec<_>>(),
            expected
        );
    }
}

#[test]
fn metadata_survives_dynamic_source_drop_and_early_fallback_keeps_observer_scope() {
    let backing = String::from("borrowed 한🙂 dynamic input");
    let node = node_from_event(
        Event::InlineMath(CowStr::Borrowed(&backing)),
        TextRange::empty(TextSize::ZERO),
        None,
        #[cfg(feature = "child-payload-profiling")]
        None,
    );
    drop(backing);
    assert_eq!(metadata_values(&node), ["borrowed 한🙂 dynamic input"]);
    let profile = Counters::default();
    let seen = Cell::new(0);
    let events = [
        (
            Event::Start(Tag::Heading {
                level: HeadingLevel::H1,
                id: Some("id".into()),
                classes: Vec::new(),
                attrs: Vec::new(),
            }),
            0..1,
        ),
        (Event::End(TagEnd::Paragraph), 0..1),
        (Event::Code("unconsumed".into()), 0..1),
    ]
    .into_iter()
    .inspect(|_| seen.set(seen.get() + 1));
    let syntax = build_snapshot_impl(Revision::initial(), "x", events, Some(&profile), None);
    assert_eq!(
        syntax.status(),
        crate::ParseStatus::RawFallback(RawFallbackReason::MismatchedEndTag)
    );
    assert_eq!(seen.get(), 2);
    assert_eq!(
        profile.get(Field::Heading, Representation::Borrowed).calls,
        1
    );
    assert_eq!(
        profile
            .get(Field::InlineCode, Representation::Borrowed)
            .calls,
        0
    );
}

#[test]
fn representation_counts_and_nested_observers_are_independent() {
    let outer = Counters::default();
    let inner = Counters::default();
    for (value, representation, expected) in [
        (CowStr::Borrowed("abc"), Representation::Borrowed, "abc"),
        (CowStr::from('한'), Representation::Inlined, "한"),
        (
            CowStr::Boxed("owned long value beyond inline capacity".into()),
            Representation::Boxed,
            "owned long value beyond inline capacity",
        ),
    ] {
        let shape = describe(&value);
        assert_eq!(shape.representation, representation);
        let result = measure(Some(&outer), Field::InlineCode, shape, || {
            let nested = CowStr::Borrowed("inner");
            let result = measure(Some(&inner), Field::Heading, describe(&nested), || {
                nested.to_string()
            });
            assert_eq!(result, "inner");
            value.to_string()
        });
        assert_eq!(result, expected);
        let observed = outer.get(Field::InlineCode, representation);
        assert_eq!(observed.calls, 1);
        assert_eq!(observed.input_bytes, expected.len());
        assert_eq!(observed.output_capacity, result.capacity());
    }
    assert_eq!(inner.get(Field::Heading, Representation::Borrowed).calls, 3);
    assert_eq!(outer.nonzero_cells(), 3);
    assert_eq!(inner.nonzero_cells(), 1);
}
