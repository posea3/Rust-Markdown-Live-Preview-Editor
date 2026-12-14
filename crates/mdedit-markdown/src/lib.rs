#![forbid(unsafe_code)]

//! Source-mapped Markdown syntax for the native editor.
//!
//! This crate deliberately hides parser-specific types behind project-owned
//! syntax and dialect abstractions. It does not implement Live Preview or
//! conceal Markdown source markers.

mod block;
#[cfg(any(feature = "cost-profiling", feature = "constructor-profiling"))]
#[doc(hidden)]
pub mod copy_profile;
#[cfg(feature = "cost-profiling")]
pub mod cost_profile;
mod delimiter;
mod dialect;
mod extension;
mod fallible;
mod metadata;
#[cfg(feature = "payload-diagnostics")]
mod metadata_reference;
mod metadata_text;
mod obsidian;
mod parser;
#[cfg(feature = "payload-diagnostics")]
#[doc(hidden)]
pub mod payload_profile;
mod pulldown;
mod reconcile;
#[cfg(feature = "payload-diagnostics")]
mod reference_storage_profile;
mod syntax;

pub use block::{
    BlockCache, BlockCacheError, BlockEntry, BlockFingerprint, BlockId, BlockSnapshot,
};
pub use delimiter::{
    DelimiterError, DelimiterIssue, DelimiterIssueReason, DelimiterKind, DelimiterResolver,
    DelimiterSnapshot, DelimiterSpan,
};
pub use dialect::MarkdownDialect;
pub use extension::{
    ExtensionAttribute, ExtensionCandidate, ExtensionConfigId, ExtensionError, ExtensionId,
    ExtensionIssue, ExtensionIssueReason, ExtensionKind, ExtensionMatch, ExtensionOverlapPolicy,
    ExtensionRegistrationError, ExtensionScanContext, ExtensionScanMode, ExtensionSet,
    ExtensionSnapshot, SyntaxExtension,
};
pub use fallible::{ExtensionScanError, FallibleSyntaxExtension};
pub use metadata::{
    SyntaxAttribute, SyntaxBlockQuoteKind, SyntaxCodeBlockKind, SyntaxLinkMetadata, SyntaxLinkType,
    SyntaxMetadata, SyntaxMetadataBlockKind, SyntaxTableAlignment,
};
pub use obsidian::{
    BLOCK_ID as OBSIDIAN_BLOCK_ID, CALLOUT as OBSIDIAN_CALLOUT, COMMENT as OBSIDIAN_COMMENT,
    EMBED as OBSIDIAN_EMBED, HIGHLIGHT as OBSIDIAN_HIGHLIGHT, OBSIDIAN_EXTENSION_ID,
    ObsidianSyntaxExtension, WIKILINK as OBSIDIAN_WIKILINK, obsidian_extension_set,
};
pub use parser::MarkdownParser;
pub use pulldown::PulldownCmarkParser;
#[cfg(feature = "consumer-kernel")]
#[doc(hidden)]
pub use pulldown::build_prepared;
#[cfg(feature = "builder-assembly-profiling")]
#[doc(hidden)]
pub use pulldown::{BuilderAssemblyMetric, BuilderAssemblyProfile, profile_prepared_builder};
#[cfg(feature = "child-payload-profiling")]
#[doc(hidden)]
pub use pulldown::{ChildPayloadProfile, profile_prepared_child_payload};
#[cfg(feature = "consumer-kernel")]
#[doc(hidden)]
pub use pulldown::{ProfileMetadataInput, profile_metadata_heap_bytes, profile_metadata_inputs};
#[cfg(feature = "consumer-kernel")]
#[doc(hidden)]
pub use pulldown::{
    profile_copy_leaf_string_input, profile_leaf_metadata_node, profile_leaf_string_convert,
};
pub use reconcile::{
    ParseConfigEpoch, ParseDiscardReason, ParseReconcileError, ParseReconcileOutcome,
    ParseReconciler, ParseRequestId, ParseTicket,
};
#[cfg(feature = "payload-diagnostics")]
#[doc(hidden)]
pub use reference_storage_profile::{
    ProfileReferenceInput, ReferenceStorageCost, ReferenceStorageLayout, ReferenceStorageModel,
    profile_pack_reference, profile_prepare_reference, profile_reference_storage_cost,
    profile_reference_storage_layout,
};
#[cfg(feature = "payload-diagnostics")]
#[doc(hidden)]
pub use syntax::{
    BoxedNodeLayout, ChildStorageDesign, ChildStorageGroup, profile_child_storage_design,
};
pub use syntax::{ParseStatus, RawFallbackReason, SyntaxKind, SyntaxNode, SyntaxSnapshot};
