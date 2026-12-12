//! Concrete private-layout/allocator tradeoff model, never production storage.
use super::{CommonMetadata, SyntaxKind, SyntaxMetadata, SyntaxNode, SyntaxSnapshot, TextRange};
use mdedit_core::TextSize;
use std::collections::BTreeMap;

// All corresponding production fields are represented; the sole change is
// owned Vec -> owned boxed slice. No value of this model enters a public tree.
#[allow(dead_code)]
pub struct BoxedNodeLayout {
    kind: SyntaxKind,
    range: TextRange,
    metadata: Option<Box<SyntaxMetadata>>,
    common_metadata: CommonMetadata,
    children: Box<[BoxedNodeLayout]>,
}
impl BoxedNodeLayout {
    pub fn empty() -> Self {
        Self {
            kind: SyntaxKind::Text,
            range: TextRange::new(TextSize::ZERO, TextSize::ZERO).unwrap(),
            metadata: None,
            common_metadata: CommonMetadata::None,
            children: Box::default(),
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ChildStorageGroup {
    pub len: usize,
    pub capacity: usize,
    pub occurrences: usize,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ChildStorageDesign {
    pub current_node_bytes: usize,
    pub boxed_node_bytes: usize,
    pub nodes: usize,
    pub backing_slots: usize,
    pub used_slots: usize,
    pub shrink_requests: usize,
    pub saved_backing_bytes: usize,
    pub groups: Vec<ChildStorageGroup>,
}

pub fn profile_child_storage_design(tree: &SyntaxSnapshot) -> ChildStorageDesign {
    let current_node_bytes = size_of::<SyntaxNode>();
    let boxed_node_bytes = size_of::<BoxedNodeLayout>();
    let mut result = ChildStorageDesign {
        current_node_bytes,
        boxed_node_bytes,
        nodes: 0,
        backing_slots: 0,
        used_slots: 0,
        shrink_requests: 0,
        saved_backing_bytes: 0,
        groups: Vec::new(),
    };
    let mut groups = BTreeMap::new();
    let mut pending = vec![tree.root()];
    while let Some(node) = pending.pop() {
        let len = node.children.len();
        let capacity = node.children.capacity();
        result.nodes += 1;
        result.backing_slots += capacity;
        result.used_slots += len;
        result.shrink_requests += usize::from(len > 0 && len < capacity);
        *groups.entry((len, capacity)).or_insert(0) += 1;
        pending.extend(node.children());
    }
    result.saved_backing_bytes =
        result.backing_slots * current_node_bytes - result.used_slots * boxed_node_bytes;
    result.groups = groups
        .into_iter()
        .map(|((len, capacity), occurrences)| ChildStorageGroup {
            len,
            capacity,
            occurrences,
        })
        .collect();
    result
}
