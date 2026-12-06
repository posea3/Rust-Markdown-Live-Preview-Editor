//! Post-interval storage census. Values and actual backing are distinct.
use crate::{SyntaxKind, SyntaxMetadata, SyntaxNode, SyntaxSnapshot};

pub(super) const META: [&str; 16] = [
    "heading_empty",
    "heading_other",
    "quote_plain",
    "quote_other",
    "list_unordered",
    "list_other",
    "code",
    "footnote_definition",
    "table",
    "link",
    "image",
    "metadata_block",
    "inline_code",
    "inline_math",
    "display_math",
    "footnote_reference",
];
pub(super) const CHILDREN: [&str; 4] = ["paragraph_math", "paragraph_other", "list_item", "other"];

pub(super) fn classify_metadata(value: &SyntaxMetadata) -> Option<usize> {
    Some(match value {
        SyntaxMetadata::None => return None,
        SyntaxMetadata::Heading {
            id,
            classes,
            attributes,
        } => {
            if id.is_none() && classes.is_empty() && attributes.is_empty() {
                0
            } else {
                1
            }
        }
        SyntaxMetadata::BlockQuote { kind: None } => 2,
        SyntaxMetadata::BlockQuote { .. } => 3,
        SyntaxMetadata::List { start: None } => 4,
        SyntaxMetadata::List { .. } => 5,
        SyntaxMetadata::CodeBlock { .. } => 6,
        SyntaxMetadata::FootnoteDefinition { .. } => 7,
        SyntaxMetadata::Table { .. } => 8,
        SyntaxMetadata::Link(_) => 9,
        SyntaxMetadata::Image(_) => 10,
        SyntaxMetadata::MetadataBlock { .. } => 11,
        SyntaxMetadata::InlineCode { .. } => 12,
        SyntaxMetadata::InlineMath { .. } => 13,
        SyntaxMetadata::DisplayMath { .. } => 14,
        SyntaxMetadata::FootnoteReference { .. } => 15,
    })
}
fn child_category(node: &SyntaxNode) -> usize {
    match node.kind() {
        SyntaxKind::Paragraph
            if node
                .children()
                .first()
                .is_some_and(|n| n.kind() == SyntaxKind::DisplayMath) =>
        {
            0
        }
        SyntaxKind::Paragraph => 1,
        SyntaxKind::ListItem => 2,
        _ => 3,
    }
}
#[derive(Clone, Copy, Default)]
pub(super) struct Metadata {
    pub nodes: usize,
    pub boxes: usize,
    pub bytes: usize,
}
#[derive(Clone, Copy, Default)]
pub(super) struct Children {
    pub nodes: usize,
    pub elements: usize,
    pub slots: usize,
    pub one: usize,
    pub wide: usize,
}
#[derive(Default)]
pub(super) struct Profile {
    pub metadata: [Metadata; 16],
    pub children: [Children; 4],
    pub link_text: [usize; 4],
}
impl Profile {
    pub fn collect(syntax: &SyntaxSnapshot) -> Self {
        let mut result = Self::default();
        let mut pending = vec![syntax.root()];
        while let Some(node) = pending.pop() {
            if let SyntaxMetadata::Link(value) | SyntaxMetadata::Image(value) = node.metadata() {
                for (slot, count) in result.link_text.iter_mut().zip(value.text_census()) {
                    *slot += count;
                }
            }
            if let Some(category) = classify_metadata(node.metadata()) {
                let row = &mut result.metadata[category];
                row.nodes += 1;
                let bytes = node.metadata_heap_bytes();
                row.boxes += usize::from(bytes != 0);
                row.bytes += bytes;
            }
            let row = &mut result.children[child_category(node)];
            let n = node.children().len();
            row.nodes += 1;
            row.elements += n;
            row.slots += node.child_capacity();
            row.one += usize::from(n == 1);
            row.wide += usize::from(n > 1);
            pending.extend(node.children());
        }
        result
    }
    pub fn emit(&self, call: u64) {
        let metas = self.metadata.iter().filter(|r| r.nodes != 0).count();
        let children = self.children.iter().filter(|r| r.nodes != 0).count();
        eprintln!("storage-begin,{call},{metas},{children}");
        for (name, r) in META.into_iter().zip(self.metadata) {
            if r.nodes != 0 {
                eprintln!(
                    "storage-meta,{call},{name},{},{},{}",
                    r.nodes, r.boxes, r.bytes
                );
            }
        }
        for (name, r) in CHILDREN.into_iter().zip(self.children) {
            if r.nodes != 0 {
                eprintln!(
                    "storage-children,{call},{name},{},{},{},{},{}",
                    r.nodes, r.elements, r.slots, r.one, r.wide
                );
            }
        }
        eprintln!("storage-end,{call},complete");
        eprintln!(
            "owned-link-text,{call},{},{},{},{}",
            self.link_text[0], self.link_text[1], self.link_text[2], self.link_text[3]
        );
    }
}
