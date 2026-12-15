#![forbid(unsafe_code)]

//! Framework-independent Live Preview projection.
//!
//! Canonical Markdown remains owned by mdedit-core. This crate derives a display
//! projection plus explicit source/projection mappings; it never rewrites source.

mod caret;
mod hit;
mod host_renderer;
mod projection;
mod reflow;

/// Explicit diagnostic hooks; absent from normal builds.
#[cfg(feature = "cost-profiling")]
pub mod cost_profile;

pub use caret::{CaretDirection, ProjectedCaretStop, ProjectedCaretStops};
pub use hit::{HitBias, ProjectedHit, ProjectedSelection, ProjectedSelectionEndpoint};
pub use host_renderer::{
    HostRenderError, HostRenderInput, HostRenderKey, HostRendererRegistrationError,
    HostRendererRegistry,
};
pub use projection::{
    CalloutWidgetData, ConcealSpan, CustomEmbedWidgetData, ImageWidgetData, MathWidgetData,
    ParagraphProjectionCache, ProjectedBlock, ProjectedRange, ProjectedSize, ProjectedSpan,
    ProjectedWidget, Projection, ProjectionBias, ProjectionBuildError, ProjectionFallbackReason,
    ProjectionMap, ProjectionStatus, RevealContext, RevealGroup, RevealGroupId, RevealPolicy,
    StructuralPaddingKind, StructuralPaddingSpan, StyleKind, StyleSpan, TableWidgetData,
    WidgetAction, WidgetKind, WidgetPayload,
};
pub use reflow::{LayoutPosition, ReflowAnchor, ReflowMeasurement, ScrollAdjustment};
