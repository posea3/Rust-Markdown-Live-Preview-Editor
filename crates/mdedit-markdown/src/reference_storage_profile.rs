//! Feature-only layout and owned-move model; no production tree replacement.
use crate::{
    SyntaxAttribute, SyntaxBlockQuoteKind, SyntaxCodeBlockKind, SyntaxLinkMetadata, SyntaxLinkType,
    SyntaxMetadata, SyntaxMetadataBlockKind, SyntaxSnapshot, SyntaxTableAlignment,
    metadata_reference::MetadataReference, metadata_text::MetadataText,
};
use pulldown_cmark::CowStr;
use std::fmt;

pub struct ProfileReferenceInput {
    kind: SyntaxLinkType,
    value: MetadataText,
}
impl ProfileReferenceInput {
    pub fn as_str(&self) -> &str {
        self.value.as_str()
    }
    pub fn is_inline(&self) -> bool {
        matches!(self.value, MetadataText::Inline { .. })
    }
}
#[derive(Clone, PartialEq, Eq)]
pub struct ReferenceStorageModel(MetadataReference);
impl ReferenceStorageModel {
    pub const fn empty(kind: SyntaxLinkType) -> Self {
        Self(MetadataReference::empty(kind))
    }
    pub const fn kind(&self) -> SyntaxLinkType {
        self.0.kind()
    }
    pub fn as_str(&self) -> &str {
        self.0.as_str()
    }
    pub fn census(&self) -> [usize; 4] {
        self.0.census()
    }
}
impl fmt::Debug for ReferenceStorageModel {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("ReferenceStorageModel")
            .field("kind", &self.kind())
            .field("reference", &self.as_str())
            .finish()
    }
}
pub fn profile_prepare_reference(
    kind: SyntaxLinkType,
    value: CowStr<'_>,
    inline: bool,
) -> ProfileReferenceInput {
    ProfileReferenceInput {
        kind,
        value: MetadataText::from_cow(value, inline),
    }
}
pub fn profile_pack_reference(input: ProfileReferenceInput) -> ReferenceStorageModel {
    ReferenceStorageModel(MetadataReference::new(input.kind, input.value))
}

// Exact corresponding legacy/target fields, never installed in an AST.
#[allow(dead_code)]
struct LegacyLinkLayout {
    kind: SyntaxLinkType,
    destination: MetadataText,
    title: MetadataText,
    reference: MetadataText,
}
#[allow(dead_code)]
struct PackedLinkLayout {
    destination: MetadataText,
    title: MetadataText,
    reference: MetadataReference,
}
#[allow(dead_code)]
enum MetadataLayout<L> {
    None,
    Heading {
        id: Option<String>,
        classes: Vec<String>,
        attributes: Vec<SyntaxAttribute>,
    },
    BlockQuote {
        kind: Option<SyntaxBlockQuoteKind>,
    },
    CodeBlock {
        kind: SyntaxCodeBlockKind,
    },
    List {
        start: Option<u64>,
    },
    FootnoteDefinition {
        label: String,
    },
    Table {
        alignments: Vec<SyntaxTableAlignment>,
    },
    Link(L),
    Image(L),
    MetadataBlock {
        kind: SyntaxMetadataBlockKind,
    },
    InlineCode {
        content: String,
    },
    InlineMath {
        content: String,
    },
    DisplayMath {
        content: String,
    },
    FootnoteReference {
        label: String,
    },
}
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ReferenceStorageLayout {
    pub reference_bytes: usize,
    pub legacy_link_bytes: usize,
    pub packed_link_bytes: usize,
    pub legacy_metadata_bytes: usize,
    pub packed_metadata_bytes: usize,
    pub current_public_link_bytes: usize,
    pub current_public_metadata_bytes: usize,
}
pub fn profile_reference_storage_layout() -> ReferenceStorageLayout {
    ReferenceStorageLayout {
        reference_bytes: size_of::<MetadataReference>(),
        legacy_link_bytes: size_of::<LegacyLinkLayout>(),
        packed_link_bytes: size_of::<PackedLinkLayout>(),
        legacy_metadata_bytes: size_of::<MetadataLayout<LegacyLinkLayout>>(),
        packed_metadata_bytes: size_of::<MetadataLayout<PackedLinkLayout>>(),
        current_public_link_bytes: size_of::<SyntaxLinkMetadata>(),
        current_public_metadata_bytes: size_of::<SyntaxMetadata>(),
    }
}
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ReferenceStorageCost {
    pub nodes: usize,
    pub metadata_boxes: usize,
    pub legacy_metadata_bytes: usize,
    pub packed_metadata_bytes: usize,
    pub additional_requests: usize,
    pub projected_bytes_saved: usize,
}
pub fn profile_reference_storage_cost(tree: &SyntaxSnapshot) -> ReferenceStorageCost {
    let mut nodes = 0;
    let mut boxes = 0;
    let mut pending = vec![tree.root()];
    while let Some(node) = pending.pop() {
        nodes += 1;
        boxes += usize::from(node.metadata_heap_bytes() != 0);
        pending.extend(node.children());
    }
    let layout = profile_reference_storage_layout();
    let legacy = layout.legacy_metadata_bytes * boxes;
    let packed = layout.packed_metadata_bytes * boxes;
    ReferenceStorageCost {
        nodes,
        metadata_boxes: boxes,
        legacy_metadata_bytes: legacy,
        packed_metadata_bytes: packed,
        additional_requests: 0,
        projected_bytes_saved: legacy - packed,
    }
}
