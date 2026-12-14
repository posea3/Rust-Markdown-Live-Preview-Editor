//! Independent authority from the unmodified reference parser, not production helpers.
use pulldown_cmark_reference::{
    CodeBlockKind, CowStr, Event, LinkType, MetadataBlockKind, Options, Parser, Tag, TagEnd,
};
use std::{fmt::Write as _, ops::Range};
struct Entry {
    kind: String,
    metadata: String,
    range: Range<usize>,
}
pub struct Reference {
    entries: Vec<Entry>,
    pub input_census: [u64; 4],
    pub boxed: usize,
    pub text_bytes: usize,
}
fn add(c: &mut [u64; 4], v: &CowStr<'_>) {
    c[match v {
        CowStr::Borrowed(_) => 0,
        CowStr::Inlined(_) => 1,
        CowStr::Boxed(_) => 2,
    }] += 1;
    c[3] += v.len() as u64;
}
fn tag_census(tag: &Tag<'_>) -> [u64; 4] {
    let mut c = [0; 4];
    match tag {
        Tag::Heading {
            id, classes, attrs, ..
        } => {
            if let Some(v) = id {
                add(&mut c, v);
            }
            for v in classes {
                add(&mut c, v);
            }
            for (k, v) in attrs {
                add(&mut c, k);
                if let Some(v) = v {
                    add(&mut c, v);
                }
            }
        }
        Tag::CodeBlock(CodeBlockKind::Fenced(v)) | Tag::FootnoteDefinition(v) => add(&mut c, v),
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
        } => {
            for v in [dest_url, title, id] {
                add(&mut c, v);
            }
        }
        _ => {}
    }
    c
}
fn link_kind(kind: LinkType) -> String {
    match kind {
        LinkType::WikiLink { has_pothole } => format!("WikiLink {{ has_alias: {has_pothole} }}"),
        _ => format!("{kind:?}"),
    }
}
fn describe(tag: &Tag<'_>) -> Option<(String, String, bool)> {
    Some(match tag {
        Tag::Heading {
            level,
            id,
            classes,
            attrs,
        } => {
            let level = match level {
                pulldown_cmark_reference::HeadingLevel::H1 => 1,
                pulldown_cmark_reference::HeadingLevel::H2 => 2,
                pulldown_cmark_reference::HeadingLevel::H3 => 3,
                pulldown_cmark_reference::HeadingLevel::H4 => 4,
                pulldown_cmark_reference::HeadingLevel::H5 => 5,
                pulldown_cmark_reference::HeadingLevel::H6 => 6,
            };
            let mut attributes = String::from("[");
            for (index, (name, value)) in attrs.iter().enumerate() {
                if index != 0 {
                    attributes.push_str(", ");
                }
                write!(
                    attributes,
                    "SyntaxAttribute {{ name: {:?}, value: {:?} }}",
                    name.as_ref(),
                    value.as_ref().map(|v| v.as_ref())
                )
                .unwrap();
            }
            attributes.push(']');
            (
                format!("Heading({level})"),
                format!(
                    "Heading {{ id: {:?}, classes: {:?}, attributes: {attributes} }}",
                    id.as_ref().map(|v| v.as_ref()),
                    classes.iter().map(|v| v.as_ref()).collect::<Vec<_>>()
                ),
                id.is_some() || !classes.is_empty() || !attrs.is_empty(),
            )
        }
        Tag::BlockQuote(kind) => (
            "BlockQuote".into(),
            format!("BlockQuote {{ kind: {kind:?} }}"),
            false,
        ),
        Tag::CodeBlock(CodeBlockKind::Indented) => (
            "CodeBlock".into(),
            "CodeBlock { kind: Indented }".into(),
            false,
        ),
        Tag::CodeBlock(CodeBlockKind::Fenced(info)) => (
            "CodeBlock".into(),
            format!(
                "CodeBlock {{ kind: Fenced {{ info: {:?} }} }}",
                info.as_ref()
            ),
            !info.is_empty(),
        ),
        Tag::List(start) => (
            format!("List {{ ordered: {} }}", start.is_some()),
            format!("List {{ start: {start:?} }}"),
            !matches!(start, None | Some(1)),
        ),
        Tag::FootnoteDefinition(label) => (
            "FootnoteDefinition".into(),
            format!("FootnoteDefinition {{ label: {:?} }}", label.as_ref()),
            !label.is_empty(),
        ),
        Tag::Table(alignments) => (
            "Table".into(),
            format!("Table {{ alignments: {alignments:?} }}"),
            !alignments.is_empty(),
        ),
        Tag::Link {
            link_type,
            dest_url,
            title,
            id,
        }
        | Tag::Image {
            link_type,
            dest_url,
            title,
            id,
        } => {
            let kind = if matches!(tag, Tag::Image { .. }) {
                "Image"
            } else {
                "Link"
            };
            (
                kind.into(),
                format!(
                    "{kind}(SyntaxLinkMetadata {{ kind: {}, destination: {:?}, title: {:?}, reference: {:?} }})",
                    link_kind(*link_type),
                    dest_url.as_ref(),
                    title.as_ref(),
                    id.as_ref()
                ),
                true,
            )
        }
        Tag::MetadataBlock(kind) => {
            let name = match kind {
                MetadataBlockKind::YamlStyle => "Yaml",
                MetadataBlockKind::PlusesStyle => "Pluses",
            };
            (
                "MetadataBlock".into(),
                format!("MetadataBlock {{ kind: {name} }}"),
                false,
            )
        }
        _ => return None,
    })
}
impl Reference {
    pub fn from_source(source: &str) -> Self {
        let mut result = Self {
            entries: Vec::new(),
            input_census: [0; 4],
            boxed: 0,
            text_bytes: 0,
        };
        let mut stack: Vec<(TagEnd, Option<usize>, usize)> = Vec::new();
        // Independently pinned Obsidian options, never the production helper.
        let options = Options::from_bits(36254).unwrap();
        for (event, range) in Parser::new_ext(source, options).into_offset_iter() {
            match event {
                Event::Start(tag) => {
                    let (end, start) = (tag.to_end(), range.start);
                    let index = describe(&tag).map(|(kind, metadata, boxed)| {
                        let c = tag_census(&tag);
                        for (a, b) in result.input_census.iter_mut().zip(c) {
                            *a += b;
                        }
                        result.text_bytes += c[3] as usize;
                        result.boxed += usize::from(boxed);
                        let i = result.entries.len();
                        result.entries.push(Entry {
                            kind,
                            metadata,
                            range,
                        });
                        i
                    });
                    stack.push((end, index, start));
                }
                Event::End(end) => {
                    let (expected, index, start) = stack.pop().unwrap();
                    assert_eq!(expected, end);
                    if let Some(index) = index {
                        result.entries[index].range = start..range.end;
                    }
                }
                event @ (Event::Code(_)
                | Event::InlineMath(_)
                | Event::DisplayMath(_)
                | Event::FootnoteReference(_)) => {
                    let (name, field, value) = match &event {
                        Event::Code(v) => ("InlineCode", "content", v),
                        Event::InlineMath(v) => ("InlineMath", "content", v),
                        Event::DisplayMath(v) => ("DisplayMath", "content", v),
                        Event::FootnoteReference(v) => ("FootnoteReference", "label", v),
                        _ => unreachable!(),
                    };
                    add(&mut result.input_census, value);
                    result.text_bytes += value.len();
                    result.boxed += usize::from(!value.is_empty());
                    result.entries.push(Entry {
                        kind: name.into(),
                        metadata: format!("{name} {{ {field}: {:?} }}", value.as_ref()),
                        range,
                    });
                }
                _ => {}
            }
        }
        assert!(stack.is_empty());
        result
    }
    pub fn count(&self) -> usize {
        self.entries.len()
    }
    pub fn fingerprint(&self, repeat: usize) -> u64 {
        struct Fnv(u64);
        impl std::fmt::Write for Fnv {
            fn write_str(&mut self, value: &str) -> std::fmt::Result {
                for b in value.bytes() {
                    self.0 = (self.0 ^ u64::from(b)).wrapping_mul(1099511628211);
                }
                Ok(())
            }
        }
        let mut d = Fnv(14695981039346656037);
        for _ in 0..repeat {
            for e in &self.entries {
                write!(
                    d,
                    "{}@{}..{}:{}\0",
                    e.kind, e.range.start, e.range.end, e.metadata
                )
                .unwrap();
            }
        }
        d.0
    }
}
