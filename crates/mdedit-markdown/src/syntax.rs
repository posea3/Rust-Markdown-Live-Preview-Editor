use mdedit_core::{Revision, TextRange, TextSize};
use std::fmt;

use crate::SyntaxMetadata;

mod metadata_storage;
use metadata_storage::CommonMetadata;

#[cfg(test)]
mod metadata_storage_tests;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum RawFallbackReason {
    InvalidSourceRange,
    UnbalancedEvents,
    MismatchedEndTag,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ParseStatus {
    Parsed,
    RawFallback(RawFallbackReason),
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum SyntaxKind {
    Document,
    RawSource,
    Paragraph,
    Heading(u8),
    BlockQuote,
    CodeBlock,
    HtmlBlock,
    List { ordered: bool },
    ListItem,
    FootnoteDefinition,
    DefinitionList,
    DefinitionListTitle,
    DefinitionListDefinition,
    Table,
    TableHead,
    TableRow,
    TableCell,
    Emphasis,
    Strong,
    Strikethrough,
    Superscript,
    Subscript,
    Link,
    Image,
    MetadataBlock,
    Text,
    InlineCode,
    InlineMath,
    DisplayMath,
    Html,
    InlineHtml,
    FootnoteReference,
    SoftBreak,
    HardBreak,
    Rule,
    TaskListMarker { checked: bool },
}

#[derive(Clone, PartialEq, Eq)]
pub struct SyntaxNode {
    kind: SyntaxKind,
    range: TextRange,
    metadata: Option<Box<SyntaxMetadata>>,
    common_metadata: CommonMetadata,
    children: Vec<SyntaxNode>,
}

impl SyntaxNode {
    #[must_use]
    pub const fn new(kind: SyntaxKind, range: TextRange) -> Self {
        Self {
            kind,
            range,
            metadata: None,
            common_metadata: CommonMetadata::None,
            children: Vec::new(),
        }
    }

    #[must_use]
    pub const fn kind(&self) -> SyntaxKind {
        self.kind
    }

    #[must_use]
    pub const fn range(&self) -> TextRange {
        self.range
    }

    #[must_use]
    pub const fn metadata(&self) -> &SyntaxMetadata {
        match &self.metadata {
            Some(metadata) => metadata,
            None => self.common_metadata.value(),
        }
    }

    #[must_use]
    pub fn children(&self) -> &[SyntaxNode] {
        &self.children
    }

    #[cfg(any(
        feature = "parse-profiling",
        feature = "parse-allocation-profiling",
        feature = "payload-diagnostics"
    ))]
    pub(crate) fn child_capacity(&self) -> usize {
        self.children.capacity()
    }

    #[cfg(any(
        feature = "parse-allocation-profiling",
        feature = "payload-diagnostics"
    ))]
    pub(crate) const fn metadata_heap_bytes(&self) -> usize {
        if self.metadata.is_some() {
            size_of::<SyntaxMetadata>()
        } else {
            0
        }
    }

    pub(crate) fn with_metadata(mut self, metadata: SyntaxMetadata) -> Self {
        self.common_metadata = CommonMetadata::classify(&metadata);
        self.metadata = if self.common_metadata != CommonMetadata::None
            || matches!(metadata, SyntaxMetadata::None)
        {
            None
        } else {
            Some(Box::new(metadata))
        };
        self
    }

    pub(crate) fn with_children(mut self, children: Vec<Self>) -> Self {
        debug_assert!(self.children.is_empty());
        self.children = children;
        self
    }

    pub(crate) fn push_child(&mut self, child: SyntaxNode) {
        if self.children.capacity() == 0 {
            // Most inline and leaf-block containers have one child. Keep wide
            // containers on Vec's geometric growth after the initial hint.
            let first_capacity = match self.kind {
                SyntaxKind::Paragraph if child.kind() == SyntaxKind::DisplayMath => 1,
                SyntaxKind::Heading(_)
                | SyntaxKind::BlockQuote
                | SyntaxKind::CodeBlock
                | SyntaxKind::TableCell
                | SyntaxKind::Emphasis
                | SyntaxKind::Strong
                | SyntaxKind::Strikethrough
                | SyntaxKind::Superscript
                | SyntaxKind::Subscript
                | SyntaxKind::Link
                | SyntaxKind::Image => 1,
                SyntaxKind::ListItem
                | SyntaxKind::List { .. }
                | SyntaxKind::Table
                | SyntaxKind::TableHead
                | SyntaxKind::TableRow => 2,
                _ => 0,
            };
            self.children.reserve_exact(first_capacity);
        }
        self.children.push(child);
    }
}

// Preserve the public value/debug shape independently of metadata backing.
impl fmt::Debug for SyntaxNode {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("SyntaxNode")
            .field("kind", &self.kind)
            .field("range", &self.range)
            .field("metadata", self.metadata())
            .field("children", &self.children)
            .finish()
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct SyntaxSnapshot {
    revision: Revision,
    source_len: TextSize,
    status: ParseStatus,
    root: SyntaxNode,
}

fn drop_snapshot_children(root: &mut SyntaxNode) {
    let mut pending = std::mem::take(&mut root.children);
    while let Some(mut node) = pending.pop() {
        // Use only slots already owned by the root. If a subtree does not fit,
        // its ordinary recursive destructor remains responsible for it.
        if node.children.len() <= pending.capacity() - pending.len() {
            pending.append(&mut node.children);
        }
        drop(node);
    }
}

impl Drop for SyntaxSnapshot {
    fn drop(&mut self) {
        drop_snapshot_children(&mut self.root);
    }
}

impl SyntaxSnapshot {
    #[must_use]
    pub(crate) const fn parsed(revision: Revision, source_len: TextSize, root: SyntaxNode) -> Self {
        Self {
            revision,
            source_len,
            status: ParseStatus::Parsed,
            root,
        }
    }

    #[must_use]
    pub(crate) fn raw_fallback(
        revision: Revision,
        source_len: TextSize,
        reason: RawFallbackReason,
    ) -> Self {
        let range = TextRange::new(TextSize::ZERO, source_len)
            .expect("zero-to-source-length range is ordered");
        let mut root = SyntaxNode::new(SyntaxKind::Document, range);
        root.push_child(SyntaxNode::new(SyntaxKind::RawSource, range));
        Self {
            revision,
            source_len,
            status: ParseStatus::RawFallback(reason),
            root,
        }
    }

    #[must_use]
    pub const fn revision(&self) -> Revision {
        self.revision
    }

    #[must_use]
    pub const fn source_len(&self) -> TextSize {
        self.source_len
    }

    #[must_use]
    pub const fn status(&self) -> ParseStatus {
        self.status
    }

    #[must_use]
    pub const fn root(&self) -> &SyntaxNode {
        &self.root
    }
}

#[cfg(test)]
mod storage_tests {
    use super::*;

    #[test]
    fn bounded_snapshot_destruction_handles_spare_slots_fallback_and_deep_chains() {
        let range = TextRange::empty(TextSize::ZERO);
        for capacity in [1, 128] {
            let wide = SyntaxNode::new(SyntaxKind::Paragraph, range).with_children(
                (0..64)
                    .map(|_| SyntaxNode::new(SyntaxKind::Text, range))
                    .collect(),
            );
            let mut children = Vec::with_capacity(capacity);
            children.push(wide);
            let mut root = SyntaxNode::new(SyntaxKind::Document, range).with_children(children);
            drop_snapshot_children(&mut root);
            assert!(root.children().is_empty());
            assert_eq!(root.kind(), SyntaxKind::Document);
            assert_eq!(root.range(), range);
        }
        let mut deep = SyntaxNode::new(SyntaxKind::InlineCode, range).with_metadata(
            SyntaxMetadata::InlineCode {
                content: "owned 한🙂".into(),
            },
        );
        for _ in 0..4096 {
            deep = SyntaxNode::new(SyntaxKind::Paragraph, range).with_children(vec![deep]);
        }
        let mut root = SyntaxNode::new(SyntaxKind::Document, range).with_children(vec![deep]);
        drop_snapshot_children(&mut root);
        assert!(root.children().is_empty());
    }

    #[test]
    fn list_item_child_storage_is_bounded_for_one_or_two_children_and_wide_items_stay_exact() {
        let range = TextRange::empty(TextSize::ZERO);
        let mut slots = 0;
        for index in 0..1024 {
            let mut item = SyntaxNode::new(SyntaxKind::ListItem, range);
            assert_eq!(item.children.capacity(), 0);
            for _ in 0..1 + index % 2 {
                item.push_child(SyntaxNode::new(SyntaxKind::Text, range));
            }
            assert_eq!(item.children.len(), 1 + index % 2);
            slots += item.children.capacity();
        }
        assert!(
            slots <= 2048,
            "one/two-child list items retained {slots} slots"
        );
        for count in [0, 1, 2, 3, 4, 5, 257] {
            let mut item = SyntaxNode::new(SyntaxKind::ListItem, range);
            for index in 0..count {
                item.push_child(SyntaxNode::new(
                    SyntaxKind::Heading((index % 6 + 1) as u8),
                    range,
                ));
            }
            let clone = item.clone();
            drop(item);
            assert_eq!(clone.children().len(), count);
            for (index, node) in clone.children().iter().enumerate() {
                assert_eq!(node.kind(), SyntaxKind::Heading((index % 6 + 1) as u8));
            }
        }
    }

    #[test]
    fn metadata_const_access_and_explicit_none_remain_canonical() {
        static EMPTY: SyntaxNode =
            SyntaxNode::new(SyntaxKind::Document, TextRange::empty(TextSize::ZERO));
        const METADATA: &SyntaxMetadata = EMPTY.metadata();
        assert_eq!(METADATA, &SyntaxMetadata::None);
        let explicit = SyntaxNode::new(SyntaxKind::Document, TextRange::empty(TextSize::ZERO))
            .with_metadata(SyntaxMetadata::None);
        assert_eq!(explicit, EMPTY);
        fn assert_send_sync<T: Send + Sync>() {}
        assert_send_sync::<SyntaxNode>();
        assert_send_sync::<SyntaxSnapshot>();
    }

    #[test]
    fn metadata_storage_preserves_compact_and_pretty_debug_contract() {
        let node = SyntaxNode::new(SyntaxKind::InlineCode, TextRange::empty(TextSize::ZERO))
            .with_metadata(SyntaxMetadata::InlineCode {
                content: "한🙂".to_owned(),
            });
        assert_eq!(
            format!("{node:?}"),
            "SyntaxNode { kind: InlineCode, range: 0..0, metadata: InlineCode { content: \"한🙂\" }, children: [] }"
        );
        assert_eq!(
            format!("{node:#?}"),
            concat!(
                "SyntaxNode {\n    kind: InlineCode,\n    range: 0..0,\n",
                "    metadata: InlineCode {\n        content: \"한🙂\",\n    },\n    children: [],\n}",
            )
        );
    }

    #[test]
    fn cloned_heading_keeps_owned_metadata_after_original_is_dropped() {
        let original = SyntaxNode::new(SyntaxKind::Heading(2), range()).with_metadata(
            SyntaxMetadata::Heading {
                id: Some("한🙂".to_owned()),
                classes: vec!["named".to_owned()],
                attributes: vec![crate::SyntaxAttribute::new(
                    "data-x".to_owned(),
                    Some("owned".to_owned()),
                )],
            },
        );
        let clone = original.clone();
        drop(original);
        let SyntaxMetadata::Heading {
            id,
            classes,
            attributes,
        } = clone.metadata()
        else {
            panic!("owned heading metadata missing")
        };
        assert_eq!(id.as_deref(), Some("한🙂"));
        assert_eq!(classes, &["named"]);
        assert_eq!(attributes.len(), 1);
        assert_eq!(attributes[0].name(), "data-x");
        assert_eq!(attributes[0].value(), Some("owned"));
    }

    fn range() -> TextRange {
        TextRange::new(TextSize::ZERO, TextSize::new(10)).unwrap()
    }
    #[test]
    fn narrow_container_storage_is_bounded_and_const_construction_stays_available() {
        const EMPTY: SyntaxNode =
            SyntaxNode::new(SyntaxKind::Document, TextRange::empty(TextSize::ZERO));
        assert!(EMPTY.children().is_empty());
        let kinds = [
            SyntaxKind::Heading(2),
            SyntaxKind::Strong,
            SyntaxKind::Emphasis,
            SyntaxKind::BlockQuote,
            SyntaxKind::CodeBlock,
            SyntaxKind::TableCell,
        ];
        let mut allocated = 0;
        for index in 0..512 {
            let mut parent = SyntaxNode::new(kinds[index % kinds.len()], range());
            parent.push_child(SyntaxNode::new(SyntaxKind::Text, range()));
            allocated += parent.children.capacity();
            assert_eq!(parent.children.len(), 1);
        }
        assert!(
            allocated <= 1024,
            "512 single-child containers allocated {allocated} slots"
        );
    }
    #[test]
    fn child_hints_preserve_wide_and_mixed_growth_order() {
        for kind in [
            SyntaxKind::TableRow,
            SyntaxKind::Paragraph,
            SyntaxKind::Heading(1),
            SyntaxKind::Strong,
        ] {
            let mut node = SyntaxNode::new(kind, range());
            for index in 0..257 {
                node.push_child(SyntaxNode::new(
                    SyntaxKind::Heading((index % 6 + 1) as u8),
                    range(),
                ));
            }
            assert_eq!(node.children.len(), 257);
            for (index, child) in node.children().iter().enumerate() {
                assert_eq!(child.kind(), SyntaxKind::Heading((index % 6 + 1) as u8));
            }
            assert!(node.children.capacity() < 1024);
        }
    }
}
