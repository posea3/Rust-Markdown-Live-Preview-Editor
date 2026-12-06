//! Feature-only, post-interval census; no counters on the ordinary parse path.
use crate::{SyntaxCodeBlockKind, SyntaxMetadata, SyntaxSnapshot};

pub const STRING_FIELDS: [&str; 10] = [
    "fenced_info",
    "footnote_definition",
    "footnote_reference",
    "inline_code",
    "inline_math",
    "display_math",
    "heading_id",
    "heading_class",
    "attribute_name",
    "attribute_value",
];
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Strings {
    pub fields: usize,
    pub nonempty: usize,
    pub bytes: usize,
    pub capacity: usize,
}
impl Strings {
    fn add(&mut self, value: &String) {
        self.fields += 1;
        self.nonempty += usize::from(!value.is_empty());
        self.bytes += value.len();
        self.capacity += value.capacity();
    }
}
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Children {
    pub nodes: usize,
    pub elements: usize,
    pub slots: usize,
    pub single: usize,
    pub wide: usize,
}
#[derive(Debug, Default)]
pub struct Census {
    pub nodes: usize,
    pub metadata_boxes: usize,
    pub metadata_bytes: usize,
    pub metadata_vector_bytes: usize,
    pub private_text: [usize; 4],
    pub max_depth: usize,
    pub strings: [Strings; 10],
    pub children: [Children; 4],
}
pub fn inspect(syntax: &SyntaxSnapshot) -> Census {
    let mut census = Census::default();
    let mut pending = vec![(syntax.root(), 0_usize)];
    while let Some((node, depth)) = pending.pop() {
        census.nodes += 1;
        census.max_depth = census.max_depth.max(depth);
        let backing = node.metadata_heap_bytes();
        census.metadata_boxes += usize::from(backing != 0);
        census.metadata_bytes += backing;
        match node.metadata() {
            SyntaxMetadata::Table { alignments } => {
                census.metadata_vector_bytes +=
                    alignments.capacity() * size_of::<crate::SyntaxTableAlignment>()
            }
            SyntaxMetadata::Link(value) | SyntaxMetadata::Image(value) => {
                for (slot, value) in census.private_text.iter_mut().zip(value.text_census()) {
                    *slot += value;
                }
            }
            SyntaxMetadata::CodeBlock {
                kind: SyntaxCodeBlockKind::Fenced { info },
            } => census.strings[0].add(info),
            SyntaxMetadata::FootnoteDefinition { label } => census.strings[1].add(label),
            SyntaxMetadata::FootnoteReference { label } => census.strings[2].add(label),
            SyntaxMetadata::InlineCode { content } => census.strings[3].add(content),
            SyntaxMetadata::InlineMath { content } => census.strings[4].add(content),
            SyntaxMetadata::DisplayMath { content } => census.strings[5].add(content),
            SyntaxMetadata::Heading {
                id,
                classes,
                attributes,
            } => {
                census.metadata_vector_bytes += classes.capacity() * size_of::<String>()
                    + attributes.capacity() * size_of::<crate::SyntaxAttribute>();
                if let Some(id) = id {
                    census.strings[6].add(id)
                };
                for value in classes {
                    census.strings[7].add(value)
                }
                for attribute in attributes {
                    let (name, value) = attribute.profile_strings();
                    census.strings[8].add(name);
                    if let Some(value) = value {
                        census.strings[9].add(value)
                    }
                }
            }
            _ => {}
        }
        let bin = match depth {
            0..=7 => 0,
            8..=15 => 1,
            16..=31 => 2,
            _ => 3,
        };
        let row = &mut census.children[bin];
        row.nodes += 1;
        row.elements += node.children().len();
        row.slots += node.child_capacity();
        row.single += usize::from(node.children().len() == 1);
        row.wide += usize::from(node.children().len() > 4);
        pending.extend(node.children().iter().map(|child| (child, depth + 1)));
    }
    census
}
#[cfg(test)]
mod tests {
    use super::*;
    use crate::{SyntaxKind, SyntaxNode};
    use mdedit_core::{Revision, TextRange, TextSize};
    #[test]
    fn metadata_vectors_and_private_text_are_separate_from_public_strings() {
        let r = TextRange::empty(TextSize::ZERO);
        let table = SyntaxNode::new(SyntaxKind::Table, r).with_metadata(SyntaxMetadata::Table {
            alignments: vec![
                crate::SyntaxTableAlignment::Left,
                crate::SyntaxTableAlignment::None,
            ],
        });
        let link = SyntaxNode::new(SyntaxKind::Link, r).with_metadata(SyntaxMetadata::Link(
            crate::SyntaxLinkMetadata::new(
                crate::SyntaxLinkType::Inline,
                "abcdefghijklmnop".to_owned(),
                String::new(),
                String::new(),
            ),
        ));
        let syntax = SyntaxSnapshot::parsed(
            Revision::initial(),
            TextSize::ZERO,
            SyntaxNode::new(SyntaxKind::Document, r).with_children(vec![table, link]),
        );
        let c = inspect(&syntax);
        assert_eq!(
            c.metadata_vector_bytes,
            2 * size_of::<crate::SyntaxTableAlignment>()
        );
        assert_eq!(c.private_text, [0, 1, 0, 16]);
        assert_eq!(c.strings.iter().map(|s| s.fields).sum::<usize>(), 0);
    }
    #[test]
    fn post_interval_census_partitions_public_owned_strings_boxes_and_depth() {
        let range = TextRange::empty(TextSize::ZERO);
        let mut node = SyntaxNode::new(SyntaxKind::InlineCode, range).with_metadata(
            SyntaxMetadata::InlineCode {
                content: "한🙂".into(),
            },
        );
        for _ in 0..17 {
            node = SyntaxNode::new(SyntaxKind::Paragraph, range).with_children(vec![node]);
        }
        let syntax = SyntaxSnapshot::parsed(
            Revision::initial(),
            TextSize::ZERO,
            SyntaxNode::new(SyntaxKind::Document, range).with_children(vec![node]),
        );
        let c = inspect(&syntax);
        assert_eq!(c.nodes, 19);
        assert_eq!(c.max_depth, 18);
        assert_eq!(c.metadata_boxes, 1);
        assert_eq!(c.metadata_bytes, size_of::<SyntaxMetadata>());
        assert_eq!(
            c.strings[3],
            Strings {
                fields: 1,
                nonempty: 1,
                bytes: 7,
                capacity: 7
            }
        );
        assert_eq!(c.children.map(|r| r.nodes), [8, 8, 3, 0]);
        assert_eq!(c.children.iter().map(|r| r.elements).sum::<usize>(), 18);
        assert_eq!(c.children.iter().map(|r| r.slots).sum::<usize>(), 18);
    }
}
