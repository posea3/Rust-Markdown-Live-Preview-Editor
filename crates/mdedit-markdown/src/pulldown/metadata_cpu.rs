//! Prepared production metadata operations. No counters or clocks on the normal path.
use super::{node_from_event, node_from_tag, options_for};
use crate::{MarkdownDialect, SyntaxNode};
use mdedit_core::{TextRange, TextSize};
use pulldown_cmark::{CodeBlockKind, CowStr, Event, Parser, Tag, TagEnd};

enum Input<'a> {
    Tag(Tag<'a>),
    Leaf(Event<'a>),
}
#[must_use]
pub fn profile_metadata_heap_bytes(node: &SyntaxNode) -> usize {
    node.metadata_heap_bytes()
}
pub struct ProfileMetadataInput<'a> {
    input: Input<'a>,
    range: TextRange,
}

fn copy<'a>(value: &CowStr<'a>) -> CowStr<'a> {
    super::leaf_string::profile_copy_leaf_string_input(value)
}
fn copy_tag<'a>(tag: &Tag<'a>) -> Tag<'a> {
    match tag {
        Tag::Heading {
            level,
            id,
            classes,
            attrs,
        } => Tag::Heading {
            level: *level,
            id: id.as_ref().map(copy),
            classes: classes.iter().map(copy).collect(),
            attrs: attrs
                .iter()
                .map(|(k, v)| (copy(k), v.as_ref().map(copy)))
                .collect(),
        },
        Tag::BlockQuote(kind) => Tag::BlockQuote(*kind),
        Tag::CodeBlock(CodeBlockKind::Indented) => Tag::CodeBlock(CodeBlockKind::Indented),
        Tag::CodeBlock(CodeBlockKind::Fenced(info)) => {
            Tag::CodeBlock(CodeBlockKind::Fenced(copy(info)))
        }
        Tag::List(start) => Tag::List(*start),
        Tag::FootnoteDefinition(label) => Tag::FootnoteDefinition(copy(label)),
        Tag::Table(alignments) => Tag::Table(alignments.clone()),
        Tag::Link {
            link_type,
            dest_url,
            title,
            id,
        } => Tag::Link {
            link_type: *link_type,
            dest_url: copy(dest_url),
            title: copy(title),
            id: copy(id),
        },
        Tag::Image {
            link_type,
            dest_url,
            title,
            id,
        } => Tag::Image {
            link_type: *link_type,
            dest_url: copy(dest_url),
            title: copy(title),
            id: copy(id),
        },
        Tag::MetadataBlock(kind) => Tag::MetadataBlock(*kind),
        _ => unreachable!("only metadata-bearing tags are prepared"),
    }
}
fn copy_leaf<'a>(event: &Event<'a>) -> Event<'a> {
    match event {
        Event::Code(v) => Event::Code(copy(v)),
        Event::InlineMath(v) => Event::InlineMath(copy(v)),
        Event::DisplayMath(v) => Event::DisplayMath(copy(v)),
        Event::FootnoteReference(v) => Event::FootnoteReference(copy(v)),
        _ => unreachable!("only metadata-bearing leaf events are prepared"),
    }
}
fn selected(tag: &Tag<'_>) -> bool {
    matches!(
        tag,
        Tag::Heading { .. }
            | Tag::BlockQuote(_)
            | Tag::CodeBlock(_)
            | Tag::List(_)
            | Tag::FootnoteDefinition(_)
            | Tag::Table(_)
            | Tag::Link { .. }
            | Tag::Image { .. }
            | Tag::MetadataBlock(_)
    )
}
fn text_range(start: usize, end: usize) -> TextRange {
    TextRange::new(
        TextSize::try_from_usize(start).expect("bounded metadata input start"),
        TextSize::try_from_usize(end).expect("bounded metadata input end"),
    )
    .expect("ordered parser range")
}

impl<'a> ProfileMetadataInput<'a> {
    #[must_use]
    pub fn duplicate_preserving_input(&self) -> Self {
        Self {
            input: match &self.input {
                Input::Tag(tag) => Input::Tag(copy_tag(tag)),
                Input::Leaf(event) => Input::Leaf(copy_leaf(event)),
            },
            range: self.range,
        }
    }
    #[must_use]
    pub fn input_census(&self) -> [u64; 4] {
        let mut counts = [0; 4];
        let mut add = |v: &CowStr<'_>| {
            counts[match v {
                CowStr::Borrowed(_) => 0,
                CowStr::Inlined(_) => 1,
                CowStr::Boxed(_) => 2,
            }] += 1;
            counts[3] += v.len() as u64;
        };
        match &self.input {
            Input::Tag(Tag::Heading {
                id, classes, attrs, ..
            }) => {
                if let Some(v) = id {
                    add(v);
                }
                for v in classes {
                    add(v);
                }
                for (k, v) in attrs {
                    add(k);
                    if let Some(v) = v {
                        add(v);
                    }
                }
            }
            Input::Tag(Tag::CodeBlock(CodeBlockKind::Fenced(v)) | Tag::FootnoteDefinition(v))
            | Input::Leaf(
                Event::Code(v)
                | Event::InlineMath(v)
                | Event::DisplayMath(v)
                | Event::FootnoteReference(v),
            ) => add(v),
            Input::Tag(
                Tag::Link {
                    dest_url,
                    title,
                    id,
                    ..
                }
                | Tag::Image {
                    dest_url,
                    title,
                    id,
                    ..
                },
            ) => {
                add(dest_url);
                add(title);
                add(id);
            }
            _ => {}
        }
        counts
    }
    #[must_use]
    #[inline(always)]
    pub fn assemble(self) -> SyntaxNode {
        match self.input {
            Input::Tag(tag) => node_from_tag(
                tag,
                self.range,
                #[cfg(feature = "parse-allocation-profiling")]
                None,
            ),
            Input::Leaf(event) => node_from_event(
                event,
                self.range,
                #[cfg(feature = "parse-allocation-profiling")]
                None,
                #[cfg(feature = "child-payload-profiling")]
                None,
            ),
        }
    }
}

/// Keep selected work in source preorder, including each container's full end.
#[must_use]
pub fn profile_metadata_inputs(source: &str) -> Vec<ProfileMetadataInput<'_>> {
    let mut result = Vec::new();
    let mut stack: Vec<(TagEnd, Option<usize>, usize)> = Vec::new();
    for (event, range) in
        Parser::new_ext(source, options_for(MarkdownDialect::obsidian())).into_offset_iter()
    {
        match event {
            Event::Start(tag) => {
                let end = tag.to_end();
                let index = if selected(&tag) {
                    let index = result.len();
                    result.push(ProfileMetadataInput {
                        input: Input::Tag(tag),
                        range: text_range(range.start, range.end),
                    });
                    Some(index)
                } else {
                    None
                };
                stack.push((end, index, range.start));
            }
            Event::End(end) => {
                let (expected, index, start) = stack.pop().expect("parser tag has a start");
                assert_eq!(end, expected, "parser tag matching");
                if let Some(index) = index {
                    result[index].range = text_range(start, range.end);
                }
            }
            event @ (Event::Code(_)
            | Event::InlineMath(_)
            | Event::DisplayMath(_)
            | Event::FootnoteReference(_)) => result.push(ProfileMetadataInput {
                input: Input::Leaf(event),
                range: text_range(range.start, range.end),
            }),
            _ => {}
        }
    }
    assert!(stack.is_empty(), "parser tags close");
    result
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{SyntaxKind, SyntaxLinkType, SyntaxMetadata};
    use pulldown_cmark::{InlineStr, LinkType};

    #[test]
    fn manual_all_link_kinds_and_input_representations_retain_value_and_independence() {
        let kinds = [
            (LinkType::Inline, SyntaxLinkType::Inline),
            (LinkType::Reference, SyntaxLinkType::Reference),
            (LinkType::ReferenceUnknown, SyntaxLinkType::ReferenceUnknown),
            (LinkType::Collapsed, SyntaxLinkType::Collapsed),
            (LinkType::CollapsedUnknown, SyntaxLinkType::CollapsedUnknown),
            (LinkType::Shortcut, SyntaxLinkType::Shortcut),
            (LinkType::ShortcutUnknown, SyntaxLinkType::ShortcutUnknown),
            (LinkType::Autolink, SyntaxLinkType::Autolink),
            (LinkType::Email, SyntaxLinkType::Email),
            (
                LinkType::WikiLink { has_pothole: false },
                SyntaxLinkType::WikiLink { has_alias: false },
            ),
            (
                LinkType::WikiLink { has_pothole: true },
                SyntaxLinkType::WikiLink { has_alias: true },
            ),
        ];
        for (upstream, expected) in kinds {
            for value in [
                "",
                "\0",
                "한🙂",
                "123456789012345",
                "1234567890123456",
                "long owned 한🙂 metadata",
            ] {
                for variant in 0..3 {
                    let make = || match variant {
                        0 => Some(CowStr::Borrowed(value)),
                        1 => Some(CowStr::Boxed(value.into())),
                        _ => InlineStr::try_from(value).ok().map(CowStr::Inlined),
                    };
                    let Some(destination) = make() else { continue };
                    let input = ProfileMetadataInput {
                        range: text_range(0, 7),
                        input: Input::Tag(Tag::Link {
                            link_type: upstream,
                            dest_url: destination,
                            title: CowStr::Borrowed(""),
                            id: CowStr::Borrowed(""),
                        }),
                    };
                    let duplicate = input.duplicate_preserving_input();
                    assert_eq!(input.input_census(), duplicate.input_census());
                    let a = input.assemble();
                    let b = duplicate.assemble();
                    assert_eq!(a, b);
                    assert_eq!(a.kind(), SyntaxKind::Link);
                    let SyntaxMetadata::Link(link) = a.metadata() else {
                        panic!("link required")
                    };
                    assert_eq!(link.kind(), expected);
                    assert_eq!(link.destination(), value);
                    drop(a);
                    let SyntaxMetadata::Link(link) = b.metadata() else {
                        panic!("link required")
                    };
                    assert_eq!(link.destination(), value);
                }
            }
        }
    }
}
