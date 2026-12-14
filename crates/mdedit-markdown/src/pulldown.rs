use std::ops::Range;

use crate::syntax::CommonMetadata;

use mdedit_core::{DocumentSnapshot, Revision, TextRange, TextSize};
use pulldown_cmark::{
    Alignment, BlockQuoteKind, CodeBlockKind, Event, HeadingLevel, LinkType, MetadataBlockKind,
    Options, Parser, Tag, TagEnd,
};

use crate::{
    MarkdownDialect, MarkdownParser, RawFallbackReason, SyntaxAttribute, SyntaxBlockQuoteKind,
    SyntaxCodeBlockKind, SyntaxKind, SyntaxLinkMetadata, SyntaxLinkType, SyntaxMetadata,
    SyntaxMetadataBlockKind, SyntaxNode, SyntaxSnapshot, SyntaxTableAlignment,
};

#[derive(Clone, Copy, Debug, Default)]
pub struct PulldownCmarkParser;

#[cfg(all(test, feature = "parse-allocation-profiling"))]
mod builder_tests;
#[cfg(test)]
mod common_metadata_tests;
#[cfg(test)]
mod latency_kernel_tests;
#[cfg(all(test, feature = "parse-allocation-profiling"))]
mod ownership_tests;
#[cfg(test)]
mod reference;
#[cfg(test)]
mod storage_tests;
#[cfg(test)]
mod vendor_tests;

#[cfg(all(
    feature = "streaming-parse-profiling",
    not(feature = "parse-allocation-profiling")
))]
mod latency;
#[cfg(all(
    test,
    feature = "streaming-parse-profiling",
    not(feature = "parse-allocation-profiling")
))]
mod latency_tests;

#[cfg(all(
    feature = "parse-profiling",
    not(any(
        feature = "parse-allocation-profiling",
        feature = "streaming-parse-profiling"
    ))
))]
mod profile;

#[cfg(feature = "parse-allocation-profiling")]
mod allocation;
#[cfg(feature = "builder-assembly-profiling")]
mod assembly;
#[cfg(feature = "builder-assembly-profiling")]
pub use assembly::{BuilderAssemblyMetric, BuilderAssemblyProfile};
#[cfg(feature = "child-payload-profiling")]
mod child_payload;
#[cfg(feature = "child-payload-profiling")]
pub use child_payload::ChildPayloadProfile;
#[cfg(feature = "parse-allocation-profiling")]
mod builder;
#[cfg(feature = "parse-allocation-profiling")]
mod ownership;
#[cfg(feature = "parse-allocation-profiling")]
mod storage;
#[cfg(all(test, feature = "parse-allocation-profiling"))]
mod storage_shape_tests;

macro_rules! assembly_work {
    ($profile:expr, $scope:ident, $work:expr) => {{
        #[cfg(feature = "builder-assembly-profiling")]
        {
            assembly::measure($profile, assembly::Scope::$scope, || $work)
        }
        #[cfg(not(feature = "builder-assembly-profiling"))]
        {
            $work
        }
    }};
}
macro_rules! builder_work {
    ($profile:expr, $scope:ident, $work:expr) => {{
        #[cfg(feature = "parse-allocation-profiling")]
        {
            builder::measure($profile, builder::Scope::$scope, || $work)
        }
        #[cfg(not(feature = "parse-allocation-profiling"))]
        {
            $work
        }
    }};
}
macro_rules! child_work {
    ($profile:expr, $scope:expr, $work:expr) => {{
        #[cfg(feature = "child-payload-profiling")]
        {
            child_payload::measure($profile, $scope, || $work)
        }
        #[cfg(not(feature = "child-payload-profiling"))]
        {
            $work
        }
    }};
}
macro_rules! leaf_string {
    ($profile:expr, $field:ident, $value:ident, $detail:expr) => {
        child_work!($detail, child_payload::Scope::LeafString, {
            #[cfg(feature = "leaf-string-stack-labels")]
            {
                leaf_string::convert($value, |value| metadata_string!($profile, $field, value))
            }
            #[cfg(not(feature = "leaf-string-stack-labels"))]
            {
                leaf_payload_string(|| metadata_string!($profile, $field, $value))
            }
        })
    };
}

macro_rules! metadata_string {
    ($profile:expr, $field:ident, $value:ident) => {{
        #[cfg(feature = "parse-allocation-profiling")]
        {
            ownership::measure(
                $profile,
                ownership::Field::$field,
                ownership::describe(&$value),
                || $value.into_string(),
            )
        }
        #[cfg(not(feature = "parse-allocation-profiling"))]
        {
            $value.into_string()
        }
    }};
}

mod buffered;
#[cfg(feature = "consumer-kernel")]
mod leaf_string;
#[cfg(feature = "consumer-kernel")]
mod metadata_cpu;
#[cfg(feature = "consumer-kernel")]
pub use leaf_string::profile_copy_leaf_string_input;
#[cfg(feature = "consumer-kernel")]
pub use metadata_cpu::{
    ProfileMetadataInput, profile_metadata_heap_bytes, profile_metadata_inputs,
};

// Diagnostic entry points call the same conversion and metadata construction as
// leaf events. Preparation, output reservation and destruction belong to callers.
#[cfg(feature = "consumer-kernel")]
#[doc(hidden)]
#[inline(always)]
pub fn profile_leaf_string_convert(value: pulldown_cmark::CowStr<'_>) -> String {
    value.into_string()
}

#[cfg(feature = "consumer-kernel")]
#[doc(hidden)]
#[inline(always)]
pub fn profile_leaf_metadata_node(
    kind: SyntaxKind,
    range: TextRange,
    content: String,
) -> SyntaxNode {
    let metadata = match kind {
        SyntaxKind::InlineCode => SyntaxMetadata::InlineCode { content },
        SyntaxKind::InlineMath => SyntaxMetadata::InlineMath { content },
        SyntaxKind::DisplayMath => SyntaxMetadata::DisplayMath { content },
        SyntaxKind::FootnoteReference => SyntaxMetadata::FootnoteReference { label: content },
        _ => panic!("leaf metadata kind required"),
    };
    leaf_payload_metadata(kind, range, metadata)
}

impl MarkdownParser for PulldownCmarkParser {
    fn parse(&self, snapshot: &DocumentSnapshot, dialect: &MarkdownDialect) -> SyntaxSnapshot {
        #[cfg(feature = "parse-allocation-profiling")]
        {
            allocation::parse(snapshot, dialect)
        }
        #[cfg(all(
            feature = "streaming-parse-profiling",
            not(feature = "parse-allocation-profiling")
        ))]
        {
            latency::parse(snapshot, dialect)
        }
        #[cfg(all(
            feature = "parse-profiling",
            not(any(
                feature = "parse-allocation-profiling",
                feature = "streaming-parse-profiling"
            ))
        ))]
        {
            let profile = profile::ParseProfile::new();
            let source = profile.measure("source_text", || snapshot.text());
            let parser = profile.measure("parser_init", || {
                Parser::new_ext(&source, options_for(*dialect))
            });
            let events = profile.measure("decode_events", || {
                parser.into_offset_iter().collect::<Vec<_>>()
            });
            let count = events.len();
            let syntax = profile.measure("build_tree", || {
                build_snapshot(snapshot.revision(), &source, events)
            });
            profile.stats(&syntax, count);
            syntax
        }
        #[cfg(not(any(
            feature = "parse-profiling",
            feature = "parse-allocation-profiling",
            feature = "streaming-parse-profiling"
        )))]
        {
            #[cfg(feature = "cost-profiling")]
            let source = crate::cost_profile::measure("parse.source_text", || snapshot.text());
            #[cfg(not(feature = "cost-profiling"))]
            let source = snapshot.text();
            #[cfg(feature = "cost-profiling")]
            let parser = crate::cost_profile::measure("parse.parser_init", || {
                Parser::new_ext(&source, options_for(*dialect)).into_offset_iter()
            });
            #[cfg(not(feature = "cost-profiling"))]
            let parser = Parser::new_ext(&source, options_for(*dialect)).into_offset_iter();
            #[cfg(feature = "cost-profiling")]
            {
                let result = crate::cost_profile::measure("parse.stream_build", || {
                    build_snapshot(snapshot.revision(), &source, parser)
                });
                crate::cost_profile::measure("parse.source_drop", || drop(source));
                result
            }
            #[cfg(not(feature = "cost-profiling"))]
            build_snapshot(snapshot.revision(), &source, parser)
        }
    }
}

struct OpenNode {
    node: SyntaxNode,
    expected_end: Option<TagEnd>,
}

/// Diagnostic adapter to the production builder; source must fit Document limits.
#[cfg(feature = "consumer-kernel")]
#[doc(hidden)]
pub fn build_prepared<'a>(
    revision: Revision,
    source: &'a str,
    events: impl IntoIterator<Item = (Event<'a>, Range<usize>)>,
) -> SyntaxSnapshot {
    build_snapshot_impl(
        revision,
        source,
        events,
        #[cfg(feature = "parse-allocation-profiling")]
        None,
        #[cfg(feature = "parse-allocation-profiling")]
        None,
    )
}

/// Diagnostic only: the dedicated caller installs `stats_alloc::INSTRUMENTED_SYSTEM`.
/// Prepared event storage and retained-tree destruction are outside these scopes.
#[cfg(feature = "builder-assembly-profiling")]
#[doc(hidden)]
pub fn profile_prepared_builder<'a>(
    revision: Revision,
    source: &'a str,
    events: impl IntoIterator<Item = (Event<'a>, Range<usize>)>,
) -> (SyntaxSnapshot, BuilderAssemblyProfile) {
    let counters = assembly::Counters::default();
    let before = stats_alloc::INSTRUMENTED_SYSTEM.stats();
    let tree = buffered::build(
        revision,
        source,
        events,
        #[cfg(feature = "parse-allocation-profiling")]
        None,
        #[cfg(feature = "parse-allocation-profiling")]
        None,
        Some(&counters),
        #[cfg(feature = "child-payload-profiling")]
        None,
    );
    let total = stats_alloc::INSTRUMENTED_SYSTEM.stats() - before;
    (tree, counters.finish(total))
}

#[cfg(feature = "child-payload-profiling")]
#[doc(hidden)]
pub fn profile_prepared_child_payload<'a>(
    revision: Revision,
    source: &'a str,
    events: impl IntoIterator<Item = (Event<'a>, Range<usize>)>,
) -> (SyntaxSnapshot, ChildPayloadProfile) {
    let outer = assembly::Counters::default();
    let detail = child_payload::Counters::default();
    let before = stats_alloc::INSTRUMENTED_SYSTEM.stats();
    let tree = buffered::build(
        revision,
        source,
        events,
        #[cfg(feature = "parse-allocation-profiling")]
        None,
        #[cfg(feature = "parse-allocation-profiling")]
        None,
        Some(&outer),
        Some(&detail),
    );
    let total = stats_alloc::INSTRUMENTED_SYSTEM.stats() - before;
    (tree, detail.finish(outer.finish(total)))
}

#[cfg(any(test, not(feature = "parse-allocation-profiling")))]
fn build_snapshot<'a>(
    revision: Revision,
    source: &'a str,
    events: impl IntoIterator<Item = (Event<'a>, Range<usize>)>,
) -> SyntaxSnapshot {
    build_snapshot_impl(
        revision,
        source,
        events,
        #[cfg(feature = "parse-allocation-profiling")]
        None,
        #[cfg(feature = "parse-allocation-profiling")]
        None,
    )
}

fn build_snapshot_impl<'a>(
    revision: Revision,
    source: &'a str,
    events: impl IntoIterator<Item = (Event<'a>, Range<usize>)>,
    #[cfg(feature = "parse-allocation-profiling")] profile: Option<&ownership::Counters>,
    #[cfg(feature = "parse-allocation-profiling")] builder_profile: Option<&builder::Counters>,
) -> SyntaxSnapshot {
    #[cfg(feature = "cost-profiling")]
    let baseline = crate::cost_profile::is_parser_baseline();
    #[cfg(not(feature = "cost-profiling"))]
    let baseline = false;
    if baseline {
        build_snapshot_legacy(
            revision,
            source,
            events,
            #[cfg(feature = "parse-allocation-profiling")]
            profile,
            #[cfg(feature = "parse-allocation-profiling")]
            builder_profile,
        )
    } else {
        buffered::build(
            revision,
            source,
            events,
            #[cfg(feature = "parse-allocation-profiling")]
            profile,
            #[cfg(feature = "parse-allocation-profiling")]
            builder_profile,
            #[cfg(feature = "builder-assembly-profiling")]
            None,
            #[cfg(feature = "child-payload-profiling")]
            None,
        )
    }
}

fn build_snapshot_legacy<'a>(
    revision: Revision,
    source: &'a str,
    events: impl IntoIterator<Item = (Event<'a>, Range<usize>)>,
    #[cfg(feature = "parse-allocation-profiling")] profile: Option<&ownership::Counters>,
    #[cfg(feature = "parse-allocation-profiling")] builder_profile: Option<&builder::Counters>,
) -> SyntaxSnapshot {
    #[cfg(feature = "cost-profiling")]
    let mut work = crate::cost_profile::ParseWork {
        events: 0,
        nodes: 1,
    };
    let Ok(source_len) = TextSize::try_from_usize(source.len()) else {
        unreachable!("DocumentSnapshot already enforces the mdedit source-size limit");
    };
    let whole_range =
        TextRange::new(TextSize::ZERO, source_len).expect("zero-to-source-length range is ordered");
    let mut stack = builder_work!(
        builder_profile,
        Stack,
        vec![OpenNode {
            node: SyntaxNode::new(SyntaxKind::Document, whole_range),
            expected_end: None,
        }]
    );

    for (event, byte_range) in events {
        #[cfg(feature = "cost-profiling")]
        {
            work.events += 1;
        }
        let Some(range) = checked_range(source, byte_range) else {
            return SyntaxSnapshot::raw_fallback(
                revision,
                source_len,
                RawFallbackReason::InvalidSourceRange,
            );
        };

        match event {
            Event::Start(tag) => {
                #[cfg(feature = "cost-profiling")]
                {
                    work.nodes += 1;
                }
                let expected_end = tag.to_end();
                let node = builder_work!(
                    builder_profile,
                    Payload,
                    node_from_tag(
                        tag,
                        range,
                        #[cfg(feature = "parse-allocation-profiling")]
                        profile,
                    )
                );
                builder_work!(
                    builder_profile,
                    Stack,
                    stack.push(OpenNode {
                        node,
                        expected_end: Some(expected_end),
                    })
                );
            }
            Event::End(end) => {
                if stack.len() == 1 {
                    return SyntaxSnapshot::raw_fallback(
                        revision,
                        source_len,
                        RawFallbackReason::UnbalancedEvents,
                    );
                }

                let open = stack.pop().expect("non-root open node exists");
                if open.expected_end != Some(end) {
                    return SyntaxSnapshot::raw_fallback(
                        revision,
                        source_len,
                        RawFallbackReason::MismatchedEndTag,
                    );
                }
                builder_work!(
                    builder_profile,
                    Children,
                    stack
                        .last_mut()
                        .expect("document root remains")
                        .node
                        .push_child(open.node)
                );
            }
            leaf => {
                #[cfg(feature = "cost-profiling")]
                {
                    work.nodes += 1;
                }
                let node = builder_work!(
                    builder_profile,
                    Payload,
                    node_from_event(
                        leaf,
                        range,
                        #[cfg(feature = "parse-allocation-profiling")]
                        profile,
                        #[cfg(feature = "child-payload-profiling")]
                        None,
                    )
                );
                builder_work!(
                    builder_profile,
                    Children,
                    stack
                        .last_mut()
                        .expect("document root remains")
                        .node
                        .push_child(node)
                );
            }
        }
    }

    if stack.len() != 1 {
        return SyntaxSnapshot::raw_fallback(
            revision,
            source_len,
            RawFallbackReason::UnbalancedEvents,
        );
    }

    let root = stack.pop().expect("document root exists").node;
    SyntaxSnapshot::parsed(revision, source_len, root)
}

fn checked_range(source: &str, range: Range<usize>) -> Option<TextRange> {
    if range.start > range.end
        || range.end > source.len()
        || !source.is_char_boundary(range.start)
        || !source.is_char_boundary(range.end)
    {
        return None;
    }

    let start = TextSize::try_from_usize(range.start).ok()?;
    let end = TextSize::try_from_usize(range.end).ok()?;
    TextRange::new(start, end).ok()
}

#[cfg_attr(feature = "builder-stack-labels", inline(never))]
fn node_from_tag(
    tag: Tag<'_>,
    range: TextRange,
    #[cfg(feature = "parse-allocation-profiling")] profile: Option<&ownership::Counters>,
) -> SyntaxNode {
    match tag {
        Tag::Paragraph => SyntaxNode::new(SyntaxKind::Paragraph, range),
        Tag::Heading {
            level,
            id: None,
            classes,
            attrs,
        } if classes.is_empty() && attrs.is_empty() => {
            SyntaxNode::new(SyntaxKind::Heading(heading_level(level)), range)
                .with_common_metadata(CommonMetadata::Heading)
        }
        Tag::Heading {
            level,
            id,
            classes,
            attrs,
        } => SyntaxNode::new(SyntaxKind::Heading(heading_level(level)), range).with_metadata(
            SyntaxMetadata::Heading {
                id: id.map(|value| metadata_string!(profile, Heading, value)),
                classes: classes
                    .into_iter()
                    .map(|value| metadata_string!(profile, Heading, value))
                    .collect(),
                attributes: attrs
                    .into_iter()
                    .map(|(name, value)| {
                        SyntaxAttribute::new(
                            metadata_string!(profile, Heading, name),
                            value.map(|value| metadata_string!(profile, Heading, value)),
                        )
                    })
                    .collect(),
            },
        ),
        Tag::BlockQuote(kind) => SyntaxNode::new(SyntaxKind::BlockQuote, range)
            .with_common_metadata(CommonMetadata::from_quote(kind.map(block_quote_kind))),
        Tag::CodeBlock(kind) => {
            SyntaxNode::new(SyntaxKind::CodeBlock, range).with_metadata(SyntaxMetadata::CodeBlock {
                kind: match kind {
                    CodeBlockKind::Indented => SyntaxCodeBlockKind::Indented,
                    CodeBlockKind::Fenced(info) => SyntaxCodeBlockKind::Fenced {
                        info: metadata_string!(profile, FencedInfo, info),
                    },
                },
            })
        }
        Tag::HtmlBlock => SyntaxNode::new(SyntaxKind::HtmlBlock, range),
        Tag::List(start @ (None | Some(1))) => SyntaxNode::new(
            SyntaxKind::List {
                ordered: start.is_some(),
            },
            range,
        )
        .with_common_metadata(if start.is_some() {
            CommonMetadata::OrderedOne
        } else {
            CommonMetadata::List
        }),
        Tag::List(start) => SyntaxNode::new(
            SyntaxKind::List {
                ordered: start.is_some(),
            },
            range,
        )
        .with_metadata(SyntaxMetadata::List { start }),
        Tag::Item => SyntaxNode::new(SyntaxKind::ListItem, range),
        Tag::FootnoteDefinition(label) => SyntaxNode::new(SyntaxKind::FootnoteDefinition, range)
            .with_metadata(SyntaxMetadata::FootnoteDefinition {
                label: metadata_string!(profile, FootnoteDefinition, label),
            }),
        Tag::DefinitionList => SyntaxNode::new(SyntaxKind::DefinitionList, range),
        Tag::DefinitionListTitle => SyntaxNode::new(SyntaxKind::DefinitionListTitle, range),
        Tag::DefinitionListDefinition => {
            SyntaxNode::new(SyntaxKind::DefinitionListDefinition, range)
        }
        Tag::Table(alignments) => {
            SyntaxNode::new(SyntaxKind::Table, range).with_metadata(SyntaxMetadata::Table {
                alignments: alignments.into_iter().map(table_alignment).collect(),
            })
        }
        Tag::TableHead => SyntaxNode::new(SyntaxKind::TableHead, range),
        Tag::TableRow => SyntaxNode::new(SyntaxKind::TableRow, range),
        Tag::TableCell => SyntaxNode::new(SyntaxKind::TableCell, range),
        Tag::Emphasis => SyntaxNode::new(SyntaxKind::Emphasis, range),
        Tag::Strong => SyntaxNode::new(SyntaxKind::Strong, range),
        Tag::Strikethrough => SyntaxNode::new(SyntaxKind::Strikethrough, range),
        Tag::Superscript => SyntaxNode::new(SyntaxKind::Superscript, range),
        Tag::Subscript => SyntaxNode::new(SyntaxKind::Subscript, range),
        Tag::Link {
            link_type,
            dest_url,
            title,
            id,
        } => {
            let metadata = link_metadata(
                link_type,
                dest_url,
                title,
                id,
                #[cfg(feature = "parse-allocation-profiling")]
                profile,
                #[cfg(feature = "parse-allocation-profiling")]
                false,
            );
            SyntaxNode::new(SyntaxKind::Link, range).with_metadata(SyntaxMetadata::Link(metadata))
        }
        Tag::Image {
            link_type,
            dest_url,
            title,
            id,
        } => {
            let metadata = link_metadata(
                link_type,
                dest_url,
                title,
                id,
                #[cfg(feature = "parse-allocation-profiling")]
                profile,
                #[cfg(feature = "parse-allocation-profiling")]
                true,
            );
            SyntaxNode::new(SyntaxKind::Image, range).with_metadata(SyntaxMetadata::Image(metadata))
        }
        Tag::MetadataBlock(kind) => SyntaxNode::new(SyntaxKind::MetadataBlock, range)
            .with_metadata(SyntaxMetadata::MetadataBlock {
                kind: metadata_block_kind(kind),
            }),
    }
}

#[cfg(not(feature = "leaf-string-stack-labels"))]
#[cfg_attr(feature = "child-payload-stack-labels", inline(never))]
#[cfg_attr(not(feature = "child-payload-stack-labels"), inline(always))]
fn leaf_payload_string(work: impl FnOnce() -> String) -> String {
    work()
}
#[cfg_attr(feature = "child-payload-stack-labels", inline(never))]
#[cfg_attr(not(feature = "child-payload-stack-labels"), inline(always))]
fn leaf_payload_metadata(kind: SyntaxKind, range: TextRange, value: SyntaxMetadata) -> SyntaxNode {
    SyntaxNode::new(kind, range).with_metadata(value)
}
#[cfg_attr(feature = "builder-stack-labels", inline(never))]
fn node_from_event(
    event: Event<'_>,
    range: TextRange,
    #[cfg(feature = "parse-allocation-profiling")] profile: Option<&ownership::Counters>,
    #[cfg(feature = "child-payload-profiling")] detail_profile: Option<&child_payload::Counters>,
) -> SyntaxNode {
    macro_rules! payload {
        ($kind:ident, $variant:ident, $field:ident, $value:expr) => {
            child_work!(
                detail_profile,
                child_payload::Scope::LeafMetadata,
                leaf_payload_metadata(
                    SyntaxKind::$kind,
                    range,
                    SyntaxMetadata::$variant { $field: $value }
                )
            )
        };
    }
    match event {
        Event::Text(_) => SyntaxNode::new(SyntaxKind::Text, range),
        Event::Code(content) => {
            let content = leaf_string!(profile, InlineCode, content, detail_profile);
            payload!(InlineCode, InlineCode, content, content)
        }
        Event::InlineMath(content) => {
            let content = leaf_string!(profile, InlineMath, content, detail_profile);
            payload!(InlineMath, InlineMath, content, content)
        }
        Event::DisplayMath(content) => {
            let content = leaf_string!(profile, DisplayMath, content, detail_profile);
            payload!(DisplayMath, DisplayMath, content, content)
        }
        Event::FootnoteReference(label) => {
            let label = leaf_string!(profile, FootnoteReference, label, detail_profile);
            payload!(FootnoteReference, FootnoteReference, label, label)
        }
        Event::Html(_) => SyntaxNode::new(SyntaxKind::Html, range),
        Event::InlineHtml(_) => SyntaxNode::new(SyntaxKind::InlineHtml, range),
        Event::SoftBreak => SyntaxNode::new(SyntaxKind::SoftBreak, range),
        Event::HardBreak => SyntaxNode::new(SyntaxKind::HardBreak, range),
        Event::Rule => SyntaxNode::new(SyntaxKind::Rule, range),
        Event::TaskListMarker(checked) => {
            SyntaxNode::new(SyntaxKind::TaskListMarker { checked }, range)
        }
        Event::Start(_) | Event::End(_) => unreachable!("container events are handled separately"),
    }
}
fn link_kind(link_type: LinkType) -> SyntaxLinkType {
    match link_type {
        LinkType::Inline => SyntaxLinkType::Inline,
        LinkType::Reference => SyntaxLinkType::Reference,
        LinkType::ReferenceUnknown => SyntaxLinkType::ReferenceUnknown,
        LinkType::Collapsed => SyntaxLinkType::Collapsed,
        LinkType::CollapsedUnknown => SyntaxLinkType::CollapsedUnknown,
        LinkType::Shortcut => SyntaxLinkType::Shortcut,
        LinkType::ShortcutUnknown => SyntaxLinkType::ShortcutUnknown,
        LinkType::Autolink => SyntaxLinkType::Autolink,
        LinkType::Email => SyntaxLinkType::Email,
        LinkType::WikiLink { has_pothole } => SyntaxLinkType::WikiLink {
            has_alias: has_pothole,
        },
    }
}

fn link_metadata(
    link_type: LinkType,
    destination: pulldown_cmark::CowStr<'_>,
    title: pulldown_cmark::CowStr<'_>,
    reference: pulldown_cmark::CowStr<'_>,
    #[cfg(feature = "parse-allocation-profiling")] profile: Option<&ownership::Counters>,
    #[cfg(feature = "parse-allocation-profiling")] image: bool,
) -> SyntaxLinkMetadata {
    use crate::metadata_text::MetadataText;
    let inline = {
        #[cfg(feature = "cost-profiling")]
        {
            !crate::cost_profile::is_text_baseline() && !crate::cost_profile::is_parser_baseline()
        }
        #[cfg(not(feature = "cost-profiling"))]
        {
            true
        }
    };
    #[cfg(feature = "parse-allocation-profiling")]
    {
        use ownership::Field;
        let fields = if image {
            [
                Field::ImageDestination,
                Field::ImageTitle,
                Field::ImageReference,
            ]
        } else {
            [
                Field::LinkDestination,
                Field::LinkTitle,
                Field::LinkReference,
            ]
        };
        SyntaxLinkMetadata::new(
            link_kind(link_type),
            ownership::measure(
                profile,
                fields[0],
                ownership::describe(&destination),
                || MetadataText::from_cow(destination, inline),
            ),
            ownership::measure(profile, fields[1], ownership::describe(&title), || {
                MetadataText::from_cow(title, inline)
            }),
            ownership::measure(profile, fields[2], ownership::describe(&reference), || {
                MetadataText::from_cow(reference, inline)
            }),
        )
    }
    #[cfg(not(feature = "parse-allocation-profiling"))]
    {
        SyntaxLinkMetadata::new(
            link_kind(link_type),
            MetadataText::from_cow(destination, inline),
            MetadataText::from_cow(title, inline),
            MetadataText::from_cow(reference, inline),
        )
    }
}

const fn block_quote_kind(kind: BlockQuoteKind) -> SyntaxBlockQuoteKind {
    match kind {
        BlockQuoteKind::Note => SyntaxBlockQuoteKind::Note,
        BlockQuoteKind::Tip => SyntaxBlockQuoteKind::Tip,
        BlockQuoteKind::Important => SyntaxBlockQuoteKind::Important,
        BlockQuoteKind::Warning => SyntaxBlockQuoteKind::Warning,
        BlockQuoteKind::Caution => SyntaxBlockQuoteKind::Caution,
    }
}

const fn table_alignment(alignment: Alignment) -> SyntaxTableAlignment {
    match alignment {
        Alignment::None => SyntaxTableAlignment::None,
        Alignment::Left => SyntaxTableAlignment::Left,
        Alignment::Center => SyntaxTableAlignment::Center,
        Alignment::Right => SyntaxTableAlignment::Right,
    }
}

const fn metadata_block_kind(kind: MetadataBlockKind) -> SyntaxMetadataBlockKind {
    match kind {
        MetadataBlockKind::YamlStyle => SyntaxMetadataBlockKind::Yaml,
        MetadataBlockKind::PlusesStyle => SyntaxMetadataBlockKind::Pluses,
    }
}

const fn heading_level(level: HeadingLevel) -> u8 {
    match level {
        HeadingLevel::H1 => 1,
        HeadingLevel::H2 => 2,
        HeadingLevel::H3 => 3,
        HeadingLevel::H4 => 4,
        HeadingLevel::H5 => 5,
        HeadingLevel::H6 => 6,
    }
}

#[cfg(test)]
#[allow(dead_code)]
#[path = "../examples/support/secondpass_kernel.rs"]
mod secondpass_kernel_reference;

pub(crate) fn options_for(dialect: MarkdownDialect) -> Options {
    let mut options = Options::empty();

    if dialect.tables() {
        options.insert(Options::ENABLE_TABLES);
    }
    if dialect.footnotes() {
        options.insert(Options::ENABLE_FOOTNOTES);
    }
    if dialect.strikethrough() {
        options.insert(Options::ENABLE_STRIKETHROUGH);
    }
    if dialect.task_lists() {
        options.insert(Options::ENABLE_TASKLISTS);
    }
    if dialect.gfm_extensions() {
        options.insert(Options::ENABLE_GFM);
    }
    if dialect.heading_attributes() {
        options.insert(Options::ENABLE_HEADING_ATTRIBUTES);
    }
    if dialect.math() {
        options.insert(Options::ENABLE_MATH);
    }
    if dialect.wikilinks() {
        options.insert(Options::ENABLE_WIKILINKS);
    }
    if dialect.definition_lists() {
        options.insert(Options::ENABLE_DEFINITION_LIST);
    }
    if dialect.metadata_blocks() {
        options.insert(Options::ENABLE_YAML_STYLE_METADATA_BLOCKS);
        options.insert(Options::ENABLE_PLUSES_DELIMITED_METADATA_BLOCKS);
    }
    if dialect.superscript() {
        options.insert(Options::ENABLE_SUPERSCRIPT);
    }
    if dialect.subscript() {
        options.insert(Options::ENABLE_SUBSCRIPT);
    }

    options
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::ParseStatus;
    use mdedit_core::Document;

    #[test]
    fn secondpass_kernel_uses_the_same_obsidian_options_and_complete_event_stream() {
        assert_eq!(
            secondpass_kernel_reference::options(),
            options_for(MarkdownDialect::obsidian())
        );
        for source in [
            "",
            "한🙂 **bold** and $x$",
            "- x\n- y\r\n",
            "|a|b|\n|-|-|\n|c|d|\n",
        ] {
            let proof = secondpass_kernel_reference::event_proof(source);
            let events: Vec<_> = Parser::new_ext(source, options_for(MarkdownDialect::obsidian()))
                .into_offset_iter()
                .collect();
            assert_eq!(proof.events, events.len() as u64);
            assert_eq!(
                proof.ends,
                events
                    .iter()
                    .filter(|(event, _)| matches!(event, Event::End(_)))
                    .count() as u64
            );
            assert_eq!(
                proof.options,
                options_for(MarkdownDialect::obsidian()).bits()
            );
        }
    }

    fn parse(source: &str, dialect: MarkdownDialect) -> SyntaxSnapshot {
        let document = Document::new(source).unwrap();
        PulldownCmarkParser.parse(&document.snapshot(), &dialect)
    }

    fn find_first<'a>(
        node: &'a SyntaxNode,
        predicate: &impl Fn(SyntaxKind) -> bool,
    ) -> Option<&'a SyntaxNode> {
        if predicate(node.kind()) {
            return Some(node);
        }
        node.children()
            .iter()
            .find_map(|child| find_first(child, predicate))
    }

    fn assert_ranges_are_valid(node: &SyntaxNode, source: &str) {
        let range = node.range().as_usize_range();
        assert!(range.start <= range.end);
        assert!(range.end <= source.len());
        assert!(source.is_char_boundary(range.start));
        assert!(source.is_char_boundary(range.end));
        for child in node.children() {
            assert_ranges_are_valid(child, source);
        }
    }

    #[test]
    fn commonmark_builds_nested_source_mapped_tree() {
        let source = "# Hello **world** and [site](https://example.com)\n";
        let snapshot = parse(source, MarkdownDialect::commonmark());

        assert_eq!(snapshot.status(), ParseStatus::Parsed);
        assert!(find_first(snapshot.root(), &|kind| kind == SyntaxKind::Heading(1)).is_some());
        assert!(find_first(snapshot.root(), &|kind| kind == SyntaxKind::Strong).is_some());

        let link =
            find_first(snapshot.root(), &|kind| kind == SyntaxKind::Link).expect("link node");
        assert_eq!(
            &source[link.range().as_usize_range()],
            "[site](https://example.com)"
        );
        assert_ranges_are_valid(snapshot.root(), source);
    }

    #[test]
    fn gfm_dialect_enables_tables_tasks_and_strikethrough() {
        let source = "| a | b |\n| --- | --- |\n| x | y |\n\n- [x] done\n\n~~gone~~\n";
        let snapshot = parse(source, MarkdownDialect::gfm());

        assert_eq!(snapshot.status(), ParseStatus::Parsed);
        assert!(find_first(snapshot.root(), &|kind| kind == SyntaxKind::Table).is_some());
        assert!(
            find_first(snapshot.root(), &|kind| {
                kind == SyntaxKind::TaskListMarker { checked: true }
            })
            .is_some()
        );
        assert!(find_first(snapshot.root(), &|kind| kind == SyntaxKind::Strikethrough).is_some());
    }

    #[test]
    fn parser_owned_metadata_is_preserved_without_pulldown_types() {
        let source = concat!(
            "7. ordered\n\n",
            "~~~ rust\nfn main() {}\n~~~\n\n",
            "[site](https://example.com \"Example\")\n"
        );
        let snapshot = parse(source, MarkdownDialect::commonmark());

        let list = find_first(snapshot.root(), &|kind| {
            kind == SyntaxKind::List { ordered: true }
        })
        .expect("ordered list");
        assert!(matches!(
            list.metadata(),
            SyntaxMetadata::List { start: Some(7) }
        ));

        let code =
            find_first(snapshot.root(), &|kind| kind == SyntaxKind::CodeBlock).expect("code block");
        assert!(matches!(
            code.metadata(),
            SyntaxMetadata::CodeBlock {
                kind: SyntaxCodeBlockKind::Fenced { info }
            } if info == "rust"
        ));

        let link = find_first(snapshot.root(), &|kind| kind == SyntaxKind::Link).expect("link");
        assert!(matches!(
            link.metadata(),
            SyntaxMetadata::Link(metadata)
                if metadata.kind() == SyntaxLinkType::Inline
                    && metadata.destination() == "https://example.com"
                    && metadata.title() == "Example"
        ));
    }

    #[test]
    fn math_nodes_keep_exact_source_ranges_and_content() {
        let source = concat!("inline $x^2$\n\n", "$", "$", "\\frac{a}{b}", "$", "$", "\n");
        let snapshot = parse(source, MarkdownDialect::obsidian());

        let inline = find_first(snapshot.root(), &|kind| kind == SyntaxKind::InlineMath)
            .expect("inline math");
        assert_eq!(&source[inline.range().as_usize_range()], "$x^2$");
        assert!(matches!(
            inline.metadata(),
            SyntaxMetadata::InlineMath { content } if content == "x^2"
        ));

        let display = find_first(snapshot.root(), &|kind| kind == SyntaxKind::DisplayMath)
            .expect("display math");
        assert_eq!(
            &source[display.range().as_usize_range()],
            concat!("$", "$", "\\frac{a}{b}", "$", "$")
        );
        assert!(matches!(
            display.metadata(),
            SyntaxMetadata::DisplayMath { content } if content == "\\frac{a}{b}"
        ));
    }

    #[test]
    fn image_nodes_keep_exact_source_and_link_metadata() {
        let source = "![blue square](fixtures/phase-06-image.png \"fixture\")\n";
        let snapshot = parse(source, MarkdownDialect::commonmark());

        let image =
            find_first(snapshot.root(), &|kind| kind == SyntaxKind::Image).expect("image node");

        assert_eq!(
            &source[image.range().as_usize_range()],
            "![blue square](fixtures/phase-06-image.png \"fixture\")"
        );
        assert!(matches!(
            image.metadata(),
            SyntaxMetadata::Image(metadata)
                if metadata.destination() == "fixtures/phase-06-image.png"
                    && metadata.title() == "fixture"
        ));
        let alt = image
            .children()
            .iter()
            .find(|child| child.kind() == SyntaxKind::Text)
            .expect("image alt text");
        assert_eq!(&source[alt.range().as_usize_range()], "blue square");
    }

    #[test]
    fn task_list_markers_keep_exact_source_ranges_and_checked_state() {
        let source = "- [ ] todo\n- [x] done\n";
        let snapshot = parse(source, MarkdownDialect::gfm());

        let mut markers = Vec::new();
        fn collect(node: &SyntaxNode, output: &mut Vec<(bool, TextRange)>) {
            if let SyntaxKind::TaskListMarker { checked } = node.kind() {
                output.push((checked, node.range()));
            }
            for child in node.children() {
                collect(child, output);
            }
        }
        collect(snapshot.root(), &mut markers);

        assert_eq!(markers.len(), 2);
        assert_eq!(&source[markers[0].1.as_usize_range()], "[ ]");
        assert!(!markers[0].0);
        assert_eq!(&source[markers[1].1.as_usize_range()], "[x]");
        assert!(markers[1].0);
    }

    #[test]
    fn horizontal_rule_keeps_an_exact_source_mapped_leaf() {
        let source = "above\n\n---\n\nbelow\n";
        let snapshot = parse(source, MarkdownDialect::commonmark());

        let rule =
            find_first(snapshot.root(), &|kind| kind == SyntaxKind::Rule).expect("horizontal rule");
        let raw = &source[rule.range().as_usize_range()];

        assert_eq!(raw.trim_end_matches(&['\r', '\n'][..]), "---");
        assert_ranges_are_valid(snapshot.root(), source);
    }

    #[test]
    fn malformed_markdown_remains_safe_and_source_mapped() {
        let source = "**unterminated [link](\n한글 👨‍👩‍👧‍👦";
        let snapshot = parse(source, MarkdownDialect::extended());

        assert_eq!(snapshot.status(), ParseStatus::Parsed);
        assert_ranges_are_valid(snapshot.root(), source);
    }

    #[test]
    fn invalid_adapter_range_falls_back_to_raw_source() {
        let source = "x";
        let snapshot = build_snapshot(
            Revision::initial(),
            source,
            [(Event::Text("x".into()), 0..2)],
        );

        assert_eq!(
            snapshot.status(),
            ParseStatus::RawFallback(RawFallbackReason::InvalidSourceRange)
        );
        assert_eq!(snapshot.root().children().len(), 1);
        assert_eq!(snapshot.root().children()[0].kind(), SyntaxKind::RawSource);
        assert_eq!(
            snapshot.root().children()[0].range().as_usize_range(),
            0..source.len()
        );
    }

    #[test]
    fn mismatched_end_event_falls_back_instead_of_panicking() {
        let source = "x";
        let snapshot = build_snapshot(
            Revision::initial(),
            source,
            [
                (Event::Start(Tag::Paragraph), 0..1),
                (Event::End(TagEnd::Strong), 0..1),
            ],
        );

        assert_eq!(
            snapshot.status(),
            ParseStatus::RawFallback(RawFallbackReason::MismatchedEndTag)
        );
    }
}
