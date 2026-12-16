#[cfg(any(test, feature = "cost-profiling"))]
use std::collections::BTreeMap;
use std::{error::Error, fmt};

use mdedit_core::{DocumentSnapshot, Revision, TextRange, TextSize};
use mdedit_markdown::{
    BlockId, BlockSnapshot, DelimiterKind, DelimiterSnapshot, DelimiterSpan, ExtensionConfigId,
    ExtensionSet, ExtensionSnapshot, OBSIDIAN_CALLOUT, OBSIDIAN_EMBED, OBSIDIAN_EXTENSION_ID,
    ParseStatus, SyntaxKind, SyntaxMetadata, SyntaxNode, SyntaxSnapshot, SyntaxTableAlignment,
};

#[cfg(all(test, feature = "cost-profiling"))]
mod cost_tests;
mod delimiter_storage;
mod ownership;
mod paragraph;
use delimiter_storage::DelimiterStorage;
pub use paragraph::ParagraphProjectionCache;
#[cfg(any(feature = "projection-profiling", feature = "cost-profiling"))]
mod profile;
macro_rules! projection_stage {
    ($profile:expr, $stage:literal, $work:expr $(,)?) => {{
        #[cfg(any(feature = "projection-profiling", feature = "cost-profiling"))]
        {
            $profile.measure($stage, $work)
        }
        #[cfg(not(any(feature = "projection-profiling", feature = "cost-profiling")))]
        {
            ($work)()
        }
    }};
}

use ownership::{ContainmentSet, OwnerLookup};

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Hash, PartialOrd, Ord)]
#[repr(transparent)]
pub struct ProjectedSize(u32);

impl ProjectedSize {
    pub const ZERO: Self = Self(0);

    #[must_use]
    pub const fn new(value: u32) -> Self {
        Self(value)
    }

    #[must_use]
    pub const fn get(self) -> u32 {
        self.0
    }

    #[must_use]
    pub fn to_usize(self) -> usize {
        self.0 as usize
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub struct ProjectedRange {
    start: ProjectedSize,
    end: ProjectedSize,
}

impl ProjectedRange {
    fn new(start: ProjectedSize, end: ProjectedSize) -> Result<Self, ProjectionBuildError> {
        if start <= end {
            Ok(Self { start, end })
        } else {
            Err(ProjectionBuildError::ReversedProjectedRange { start, end })
        }
    }

    #[must_use]
    pub const fn start(self) -> ProjectedSize {
        self.start
    }

    #[must_use]
    pub const fn end(self) -> ProjectedSize {
        self.end
    }

    #[must_use]
    pub const fn is_empty(self) -> bool {
        self.start.0 == self.end.0
    }

    #[must_use]
    pub const fn len(self) -> ProjectedSize {
        ProjectedSize(self.end.0 - self.start.0)
    }

    #[must_use]
    pub fn as_usize_range(self) -> std::ops::Range<usize> {
        self.start.to_usize()..self.end.to_usize()
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ProjectionBias {
    Before,
    After,
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum RevealPolicy {
    #[default]
    SourceVisible,
    ConcealInactive,
}

#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct RevealContext {
    carets: Vec<TextSize>,
    selections: Vec<TextRange>,
    compositions: Vec<TextRange>,
}

impl RevealContext {
    #[must_use]
    pub const fn new() -> Self {
        Self {
            carets: Vec::new(),
            selections: Vec::new(),
            compositions: Vec::new(),
        }
    }

    #[must_use]
    pub fn with_caret(mut self, caret: TextSize) -> Self {
        self.carets.push(caret);
        self
    }

    #[must_use]
    pub fn with_selection(mut self, selection: TextRange) -> Self {
        self.selections.push(selection);
        self
    }

    #[must_use]
    pub fn with_composition(mut self, composition: TextRange) -> Self {
        self.compositions.push(composition);
        self
    }

    #[must_use]
    pub fn carets(&self) -> &[TextSize] {
        &self.carets
    }

    #[must_use]
    pub fn selections(&self) -> &[TextRange] {
        &self.selections
    }

    #[must_use]
    pub fn compositions(&self) -> &[TextRange] {
        &self.compositions
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash, PartialOrd, Ord)]
#[repr(transparent)]
pub struct RevealGroupId(u32);

impl RevealGroupId {
    #[must_use]
    pub const fn get(self) -> u32 {
        self.0
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct RevealGroup {
    id: RevealGroupId,
    owner: SyntaxKind,
    source_range: TextRange,
    delimiters: DelimiterStorage,
    revealed: bool,
}

impl RevealGroup {
    #[must_use]
    pub const fn id(&self) -> RevealGroupId {
        self.id
    }

    #[must_use]
    pub const fn owner(&self) -> SyntaxKind {
        self.owner
    }

    #[must_use]
    pub const fn source_range(&self) -> TextRange {
        self.source_range
    }

    #[must_use]
    pub fn delimiters(&self) -> &[DelimiterSpan] {
        &self.delimiters
    }

    #[must_use]
    pub const fn revealed(&self) -> bool {
        self.revealed
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct ConcealSpan {
    kind: DelimiterKind,
    source_range: TextRange,
    group: RevealGroupId,
}

impl ConcealSpan {
    #[must_use]
    pub const fn kind(self) -> DelimiterKind {
        self.kind
    }

    #[must_use]
    pub const fn source_range(self) -> TextRange {
        self.source_range
    }

    #[must_use]
    pub const fn group(self) -> RevealGroupId {
        self.group
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum StructuralPaddingKind {
    HeadingIndent,
    HeadingSeparator,
    HeadingClosingSeparator,
    SetextIndent,
    SetextLineEnding,
    BlockQuoteSeparator,
    ListSeparator,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct StructuralPaddingSpan {
    kind: StructuralPaddingKind,
    source_range: TextRange,
    group: RevealGroupId,
}

impl StructuralPaddingSpan {
    #[must_use]
    pub const fn kind(self) -> StructuralPaddingKind {
        self.kind
    }

    #[must_use]
    pub const fn source_range(self) -> TextRange {
        self.source_range
    }

    #[must_use]
    pub const fn group(self) -> RevealGroupId {
        self.group
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct ProjectedSpan {
    source_range: TextRange,
    projected_range: ProjectedRange,
}

impl ProjectedSpan {
    #[must_use]
    pub const fn source_range(self) -> TextRange {
        self.source_range
    }

    #[must_use]
    pub const fn projected_range(self) -> ProjectedRange {
        self.projected_range
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct ProjectedBlock {
    id: BlockId,
    source_range: TextRange,
    projected_range: ProjectedRange,
}

impl ProjectedBlock {
    #[must_use]
    pub const fn id(self) -> BlockId {
        self.id
    }

    #[must_use]
    pub const fn source_range(self) -> TextRange {
        self.source_range
    }

    #[must_use]
    pub const fn projected_range(self) -> ProjectedRange {
        self.projected_range
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum StyleKind {
    Heading(u8),
    BlockQuote,
    CodeBlock,
    Emphasis,
    Strong,
    Strikethrough,
    Link,
    InlineCode,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct StyleSpan {
    kind: StyleKind,
    source_range: TextRange,
    projected_range: ProjectedRange,
}

impl StyleSpan {
    #[must_use]
    pub const fn kind(self) -> StyleKind {
        self.kind
    }

    #[must_use]
    pub const fn source_range(self) -> TextRange {
        self.source_range
    }

    #[must_use]
    pub const fn projected_range(self) -> ProjectedRange {
        self.projected_range
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum WidgetKind {
    HorizontalRule,
    TaskCheckbox,
    Image,
    DisplayMath,
    Table,
    Callout,
    CustomEmbed,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ImageWidgetData {
    destination: String,
    title: String,
    alt: String,
}

impl ImageWidgetData {
    #[must_use]
    pub fn destination(&self) -> &str {
        &self.destination
    }

    #[must_use]
    pub fn title(&self) -> &str {
        &self.title
    }

    #[must_use]
    pub fn alt(&self) -> &str {
        &self.alt
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct MathWidgetData {
    tex: String,
}

impl MathWidgetData {
    #[must_use]
    pub fn tex(&self) -> &str {
        &self.tex
    }
}

// Projection snapshots can share immutable payloads while retaining their own
// ranges. Keep the historical allocation auditor on the original deep-owned
// representation so its baseline, clone, and capacity counters stay comparable.
#[cfg(feature = "cost-profiling")]
type WidgetContents<T> = T;
#[cfg(not(feature = "cost-profiling"))]
type WidgetContents<T> = std::sync::Arc<T>;

fn store_widget_contents<T>(contents: T) -> WidgetContents<T> {
    #[cfg(feature = "cost-profiling")]
    {
        contents
    }
    #[cfg(not(feature = "cost-profiling"))]
    {
        std::sync::Arc::new(contents)
    }
}

// Only used while compacting a newly built, unpublished candidate. Paragraph
// updates never mutate category data on either projection.
fn widget_contents_mut<T: Clone>(contents: &mut WidgetContents<T>) -> &mut T {
    #[cfg(feature = "cost-profiling")]
    {
        contents
    }
    #[cfg(not(feature = "cost-profiling"))]
    {
        std::sync::Arc::make_mut(contents)
    }
}

#[derive(Clone, PartialEq, Eq)]
struct TableContents {
    alignments: Vec<SyntaxTableAlignment>,
    header: Vec<String>,
    rows: Vec<Vec<String>>,
}

#[derive(Clone, PartialEq, Eq)]
pub struct TableWidgetData {
    contents: WidgetContents<TableContents>,
    source_newlines: Option<u32>,
}

impl fmt::Debug for TableWidgetData {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("TableWidgetData")
            .field("alignments", &self.contents.alignments)
            .field("header", &self.contents.header)
            .field("rows", &self.contents.rows)
            .field("source_newlines", &self.source_newlines)
            .finish()
    }
}

impl TableWidgetData {
    fn new(
        alignments: Vec<SyntaxTableAlignment>,
        header: Vec<String>,
        rows: Vec<Vec<String>>,
        source_newlines: Option<u32>,
    ) -> Self {
        Self {
            contents: store_widget_contents(TableContents {
                alignments,
                header,
                rows,
            }),
            source_newlines,
        }
    }

    #[must_use]
    pub fn alignments(&self) -> &[SyntaxTableAlignment] {
        &self.contents.alignments
    }

    #[must_use]
    pub fn header(&self) -> &[String] {
        &self.contents.header
    }

    #[must_use]
    pub fn rows(&self) -> &[Vec<String>] {
        &self.contents.rows
    }
}

#[derive(Clone, PartialEq, Eq)]
struct CalloutContents {
    callout_type: String,
    title: String,
    body: String,
}

#[derive(Clone, PartialEq, Eq)]
pub struct CalloutWidgetData {
    contents: WidgetContents<CalloutContents>,
    fold: Option<char>,
    source_newlines: Option<u32>,
}

impl fmt::Debug for CalloutWidgetData {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("CalloutWidgetData")
            .field("callout_type", &self.contents.callout_type)
            .field("title", &self.contents.title)
            .field("fold", &self.fold)
            .field("body", &self.contents.body)
            .field("source_newlines", &self.source_newlines)
            .finish()
    }
}

impl CalloutWidgetData {
    fn new(
        callout_type: String,
        title: String,
        fold: Option<char>,
        body: String,
        source_newlines: Option<u32>,
    ) -> Self {
        Self {
            contents: store_widget_contents(CalloutContents {
                callout_type,
                title,
                body,
            }),
            fold,
            source_newlines,
        }
    }

    #[must_use]
    pub fn callout_type(&self) -> &str {
        &self.contents.callout_type
    }

    #[must_use]
    pub fn title(&self) -> &str {
        &self.contents.title
    }

    #[must_use]
    pub const fn fold(&self) -> Option<char> {
        self.fold
    }

    #[must_use]
    pub fn body(&self) -> &str {
        &self.contents.body
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct CustomEmbedWidgetData {
    target: String,
    path: String,
    fragment: Option<String>,
    display: Option<String>,
}

impl CustomEmbedWidgetData {
    #[must_use]
    pub fn target(&self) -> &str {
        &self.target
    }

    #[must_use]
    pub fn path(&self) -> &str {
        &self.path
    }

    #[must_use]
    pub fn fragment(&self) -> Option<&str> {
        self.fragment.as_deref()
    }

    #[must_use]
    pub fn display(&self) -> Option<&str> {
        self.display.as_deref()
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum WidgetPayload {
    None,
    TaskCheckbox { checked: bool },
    Image(ImageWidgetData),
    DisplayMath(MathWidgetData),
    Table(TableWidgetData),
    Callout(CalloutWidgetData),
    CustomEmbed(CustomEmbedWidgetData),
}

/// Source-relative action without document identity or revision provenance.
/// Hosts retaining it must also retain the originating document identity and
/// projection revision. Build the eventual transaction with that captured
/// revision; using the latest document revision can apply a stale range to
/// unrelated text. Reject/recompute stale actions before applying them.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum WidgetAction {
    SetTaskChecked {
        marker_range: TextRange,
        checked: bool,
    },
}

impl WidgetAction {
    #[must_use]
    pub const fn replacement_text(self) -> &'static str {
        match self {
            Self::SetTaskChecked { checked: true, .. } => "[x]",
            Self::SetTaskChecked { checked: false, .. } => "[ ]",
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ProjectedWidget {
    kind: WidgetKind,
    payload: WidgetPayload,
    source_range: TextRange,
    projected_range: ProjectedRange,
}

impl ProjectedWidget {
    #[must_use]
    pub const fn kind(&self) -> WidgetKind {
        self.kind
    }

    #[must_use]
    pub const fn payload(&self) -> &WidgetPayload {
        &self.payload
    }

    #[must_use]
    pub const fn source_range(&self) -> TextRange {
        self.source_range
    }

    #[must_use]
    pub const fn projected_range(&self) -> ProjectedRange {
        self.projected_range
    }

    /// Number of LF bytes in a table or callout's canonical source range.
    /// Unlike the visible text, this includes delimiters and any line ending
    /// in the source range. A verified paragraph splice cannot edit an
    /// existing widget, so moving its source range preserves this count.
    #[must_use]
    pub fn source_newline_count(&self) -> Option<usize> {
        let count = match &self.payload {
            WidgetPayload::Table(data) => data.source_newlines,
            WidgetPayload::Callout(data) => data.source_newlines,
            _ => None,
        }?;
        usize::try_from(count).ok()
    }

    #[must_use]
    pub const fn task_checked(&self) -> Option<bool> {
        match &self.payload {
            WidgetPayload::TaskCheckbox { checked } => Some(*checked),
            WidgetPayload::None
            | WidgetPayload::Image(_)
            | WidgetPayload::DisplayMath(_)
            | WidgetPayload::Table(_)
            | WidgetPayload::Callout(_)
            | WidgetPayload::CustomEmbed(_) => None,
        }
    }

    #[must_use]
    pub fn image(&self) -> Option<&ImageWidgetData> {
        match &self.payload {
            WidgetPayload::Image(image) => Some(image),
            WidgetPayload::None
            | WidgetPayload::TaskCheckbox { .. }
            | WidgetPayload::DisplayMath(_)
            | WidgetPayload::Table(_)
            | WidgetPayload::Callout(_)
            | WidgetPayload::CustomEmbed(_) => None,
        }
    }

    #[must_use]
    pub fn display_math(&self) -> Option<&MathWidgetData> {
        match &self.payload {
            WidgetPayload::DisplayMath(math) => Some(math),
            WidgetPayload::None
            | WidgetPayload::TaskCheckbox { .. }
            | WidgetPayload::Image(_)
            | WidgetPayload::Table(_)
            | WidgetPayload::Callout(_)
            | WidgetPayload::CustomEmbed(_) => None,
        }
    }

    #[must_use]
    pub fn table(&self) -> Option<&TableWidgetData> {
        match &self.payload {
            WidgetPayload::Table(table) => Some(table),
            WidgetPayload::None
            | WidgetPayload::TaskCheckbox { .. }
            | WidgetPayload::Image(_)
            | WidgetPayload::DisplayMath(_)
            | WidgetPayload::Callout(_)
            | WidgetPayload::CustomEmbed(_) => None,
        }
    }

    #[must_use]
    pub fn callout(&self) -> Option<&CalloutWidgetData> {
        match &self.payload {
            WidgetPayload::Callout(callout) => Some(callout),
            WidgetPayload::None
            | WidgetPayload::TaskCheckbox { .. }
            | WidgetPayload::Image(_)
            | WidgetPayload::DisplayMath(_)
            | WidgetPayload::Table(_)
            | WidgetPayload::CustomEmbed(_) => None,
        }
    }

    #[must_use]
    pub fn custom_embed(&self) -> Option<&CustomEmbedWidgetData> {
        match &self.payload {
            WidgetPayload::CustomEmbed(embed) => Some(embed),
            WidgetPayload::None
            | WidgetPayload::TaskCheckbox { .. }
            | WidgetPayload::Image(_)
            | WidgetPayload::DisplayMath(_)
            | WidgetPayload::Table(_)
            | WidgetPayload::Callout(_) => None,
        }
    }

    #[must_use]
    pub const fn primary_action(&self) -> Option<WidgetAction> {
        match &self.payload {
            WidgetPayload::TaskCheckbox { checked } => Some(WidgetAction::SetTaskChecked {
                marker_range: self.source_range,
                checked: !*checked,
            }),
            WidgetPayload::None
            | WidgetPayload::Image(_)
            | WidgetPayload::DisplayMath(_)
            | WidgetPayload::Table(_)
            | WidgetPayload::Callout(_)
            | WidgetPayload::CustomEmbed(_) => None,
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
struct WidgetCandidate {
    kind: WidgetKind,
    payload: WidgetPayload,
    source_range: TextRange,
    conceal_range: TextRange,
    active: bool,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ProjectionFallbackReason {
    SyntaxRawFallback,
    UnownedDelimiter,
    OverlappingConcealment,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ProjectionStatus {
    Projected,
    RawFallback(ProjectionFallbackReason),
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ProjectionMap {
    source_len: TextSize,
    projected_len: ProjectedSize,
    concealed: Vec<TextRange>,
    visible_spans: Vec<ProjectedSpan>,
}

impl ProjectionMap {
    fn identity(source_len: TextSize) -> Self {
        let projected_len = ProjectedSize(source_len.get());
        let visible_spans = if source_len == TextSize::ZERO {
            Vec::new()
        } else {
            vec![ProjectedSpan {
                source_range: TextRange::new(TextSize::ZERO, source_len)
                    .expect("zero-to-length source range is ordered"),
                projected_range: ProjectedRange {
                    start: ProjectedSize::ZERO,
                    end: projected_len,
                },
            }]
        };
        Self {
            source_len,
            projected_len,
            concealed: Vec::new(),
            visible_spans,
        }
    }

    #[cfg(test)]
    fn from_concealed(
        source_len: TextSize,
        mut concealed: Vec<TextRange>,
    ) -> Result<Self, ProjectionBuildError> {
        concealed.sort_by_key(|range| (range.start(), range.end()));
        Self::from_sorted_concealed(source_len, concealed)
    }

    fn from_sorted_concealed(
        source_len: TextSize,
        concealed: Vec<TextRange>,
    ) -> Result<Self, ProjectionBuildError> {
        let concealed = merge_concealed(concealed)?;
        let removed = concealed
            .iter()
            .try_fold(0_u32, |sum, range| sum.checked_add(range.len().get()))
            .ok_or(ProjectionBuildError::ProjectedLengthOverflow)?;
        let projected_len = ProjectedSize(
            source_len
                .get()
                .checked_sub(removed)
                .ok_or(ProjectionBuildError::ConcealmentExceedsSource)?,
        );

        let mut visible_spans = Vec::new();
        let mut source_cursor = TextSize::ZERO;
        let mut projected_cursor = ProjectedSize::ZERO;

        for range in &concealed {
            if source_cursor < range.start() {
                let source_range = TextRange::new(source_cursor, range.start())
                    .expect("visible source range is ordered");
                let len = source_range.len().get();
                let end = ProjectedSize(
                    projected_cursor
                        .get()
                        .checked_add(len)
                        .ok_or(ProjectionBuildError::ProjectedLengthOverflow)?,
                );
                visible_spans.push(ProjectedSpan {
                    source_range,
                    projected_range: ProjectedRange::new(projected_cursor, end)?,
                });
                projected_cursor = end;
            }
            source_cursor = range.end();
        }

        if source_cursor < source_len {
            let source_range = TextRange::new(source_cursor, source_len)
                .expect("trailing visible source range is ordered");
            visible_spans.push(ProjectedSpan {
                source_range,
                projected_range: ProjectedRange::new(projected_cursor, projected_len)?,
            });
        }

        Ok(Self {
            source_len,
            projected_len,
            concealed,
            visible_spans,
        })
    }

    #[must_use]
    pub const fn source_len(&self) -> TextSize {
        self.source_len
    }

    #[must_use]
    pub const fn projected_len(&self) -> ProjectedSize {
        self.projected_len
    }

    #[must_use]
    pub fn concealed_ranges(&self) -> &[TextRange] {
        &self.concealed
    }

    #[must_use]
    pub fn visible_spans(&self) -> &[ProjectedSpan] {
        &self.visible_spans
    }

    #[must_use]
    pub fn source_to_projected(&self, source: TextSize) -> Option<ProjectedSize> {
        if source > self.source_len {
            return None;
        }
        let index = self
            .visible_spans
            .partition_point(|span| span.source_range.end() < source);
        self.project_source_at(source, index)
    }

    fn project_source_at(&self, source: TextSize, index: usize) -> Option<ProjectedSize> {
        let Some(span) = self.visible_spans.get(index) else {
            return Some(self.projected_len);
        };
        // Positions in a concealed gap collapse to the next visible start.
        let offset = source.get().saturating_sub(span.source_range.start().get());
        span.projected_range
            .start()
            .get()
            .checked_add(offset)
            .map(ProjectedSize::new)
    }

    #[must_use]
    pub fn projected_to_source(
        &self,
        projected: ProjectedSize,
        bias: ProjectionBias,
    ) -> Option<TextSize> {
        if projected > self.projected_len {
            return None;
        }

        let index = self
            .visible_spans
            .partition_point(|span| span.projected_range.end() < projected);
        let (before, after) = self.projected_source_bounds(projected, index)?;
        Some(match bias {
            ProjectionBias::Before => before,
            ProjectionBias::After => after,
        })
    }

    // The selected span ends at/after `projected`; an exact end keeps the
    // previous visible source endpoint for Before and the next one for After.
    fn projected_source_bounds(
        &self,
        projected: ProjectedSize,
        index: usize,
    ) -> Option<(TextSize, TextSize)> {
        if projected > self.projected_len {
            return None;
        }
        let span = self.visible_spans.get(index);
        let source = if let Some(span) = span {
            let offset = projected
                .get()
                .checked_sub(span.projected_range.start().get())?;
            TextSize::new(span.source_range.start().get().checked_add(offset)?)
        } else {
            self.source_len
        };
        let before = if projected == ProjectedSize::ZERO {
            TextSize::ZERO
        } else {
            source
        };
        let after = if span.is_some_and(|span| span.projected_range.end() == projected) {
            self.visible_spans
                .get(index + 1)
                .map_or(self.source_len, |next| next.source_range.start())
        } else {
            source
        };
        Some((before, after))
    }

    /// Map nondecreasing projected boundaries with one forward span cursor.
    /// Caret construction supplies unique grapheme ends; repeated positions are
    /// also supported. This stays crate-private so ordering is a caller contract.
    pub(crate) fn projected_source_boundaries<'a>(
        &'a self,
        positions: impl Iterator<Item = ProjectedSize> + 'a,
    ) -> impl Iterator<Item = (ProjectedSize, TextSize, TextSize)> + 'a {
        let mut index = 0;
        let mut previous = ProjectedSize::ZERO;
        positions.filter_map(move |projected| {
            debug_assert!(
                previous <= projected,
                "projected boundaries must be ordered"
            );
            previous = projected;
            while self
                .visible_spans
                .get(index)
                .is_some_and(|span| span.projected_range.end() < projected)
            {
                index += 1;
            }
            let (before, after) = self.projected_source_bounds(projected, index)?;
            Some((projected, before, after))
        })
    }

    #[cfg(any(test, feature = "cost-profiling"))]
    fn source_range_to_projected(
        &self,
        source: TextRange,
    ) -> Result<ProjectedRange, ProjectionBuildError> {
        let start = self
            .source_to_projected(source.start())
            .ok_or(ProjectionBuildError::SourceRangeOutsideMap(source))?;
        let end = self
            .source_to_projected(source.end())
            .ok_or(ProjectionBuildError::SourceRangeOutsideMap(source))?;
        ProjectedRange::new(start, end)
    }
}

/// Most block/style/widget endpoints advance by only a few spans. The
/// previous partition is a hint, never an ordering requirement. Limit the
/// scan and use binary search for large jumps and inverted nested ranges.
fn nearby_partition_point<T>(items: &[T], previous: usize, before: impl Fn(&T) -> bool) -> usize {
    if previous != 0 && !before(&items[previous - 1]) {
        return items[..previous].partition_point(before);
    }
    let limit = (previous + 8).min(items.len());
    for (offset, item) in items[previous..limit].iter().enumerate() {
        if !before(item) {
            return previous + offset;
        }
    }
    limit + items[limit..].partition_point(before)
}

struct RangeProjector<'a> {
    map: &'a ProjectionMap,
    index: usize,
}

impl<'a> RangeProjector<'a> {
    fn new(map: &'a ProjectionMap) -> Self {
        Self { map, index: 0 }
    }

    fn endpoint(&mut self, source: TextSize) -> Option<ProjectedSize> {
        self.index = nearby_partition_point(&self.map.visible_spans, self.index, |span| {
            span.source_range.end() < source
        });
        self.map.project_source_at(source, self.index)
    }

    fn project(&mut self, source: TextRange) -> Result<ProjectedRange, ProjectionBuildError> {
        let outside = || ProjectionBuildError::SourceRangeOutsideMap(source);
        if source.end() > self.map.source_len {
            return Err(outside());
        }
        let start = self.endpoint(source.start()).ok_or_else(outside)?;
        let end = self.endpoint(source.end()).ok_or_else(outside)?;
        ProjectedRange::new(start, end)
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Projection {
    revision: Revision,
    source_len: TextSize,
    text: String,
    status: ProjectionStatus,
    map: ProjectionMap,
    blocks: Vec<ProjectedBlock>,
    styles: Vec<StyleSpan>,
    widgets: Vec<ProjectedWidget>,
    reveal_groups: Vec<RevealGroup>,
    concealed: Vec<ConcealSpan>,
    structural_padding: Vec<StructuralPaddingSpan>,
}

impl Projection {
    pub fn build(
        document: &DocumentSnapshot,
        syntax: &SyntaxSnapshot,
        blocks: &BlockSnapshot,
        delimiters: &DelimiterSnapshot,
        policy: RevealPolicy,
        context: &RevealContext,
    ) -> Result<Self, ProjectionBuildError> {
        Self::build_internal(document, syntax, blocks, delimiters, None, policy, context)
    }

    /// Build from a fresh extension scan. This validates source metadata but
    /// has no current scanner set with which to check cached configuration.
    /// Use `Self::build_with_current_extensions` when reusing scan snapshots.
    pub fn build_with_extensions(
        document: &DocumentSnapshot,
        syntax: &SyntaxSnapshot,
        blocks: &BlockSnapshot,
        delimiters: &DelimiterSnapshot,
        extensions: &ExtensionSnapshot,
        policy: RevealPolicy,
        context: &RevealContext,
    ) -> Result<Self, ProjectionBuildError> {
        Self::build_internal(
            document,
            syntax,
            blocks,
            delimiters,
            Some(extensions),
            policy,
            context,
        )
    }

    /// Build only if cached extension data belongs to the current scanner
    /// configuration, then validate the usual document revision and length.
    #[allow(clippy::too_many_arguments)]
    pub fn build_with_current_extensions(
        document: &DocumentSnapshot,
        syntax: &SyntaxSnapshot,
        blocks: &BlockSnapshot,
        delimiters: &DelimiterSnapshot,
        extensions: &ExtensionSnapshot,
        current_extensions: &ExtensionSet,
        policy: RevealPolicy,
        context: &RevealContext,
    ) -> Result<Self, ProjectionBuildError> {
        let expected = current_extensions.configuration_id();
        let snapshot = extensions.configuration_id();
        if expected != snapshot {
            return Err(ProjectionBuildError::ExtensionConfigurationMismatch {
                expected,
                snapshot,
            });
        }
        Self::build_with_extensions(
            document, syntax, blocks, delimiters, extensions, policy, context,
        )
    }

    fn build_internal(
        document: &DocumentSnapshot,
        syntax: &SyntaxSnapshot,
        blocks: &BlockSnapshot,
        delimiters: &DelimiterSnapshot,
        extensions: Option<&ExtensionSnapshot>,
        policy: RevealPolicy,
        context: &RevealContext,
    ) -> Result<Self, ProjectionBuildError> {
        #[cfg(any(feature = "projection-profiling", feature = "cost-profiling"))]
        let profile = profile::BuildProfile::new();
        projection_stage!(profile, "validation", || {
            validate_inputs(document, syntax, blocks, delimiters)?;
            if let Some(extensions) = extensions {
                validate_extension_input(document, extensions)?;
            }
            Ok::<_, ProjectionBuildError>(())
        })?;
        let source = projection_stage!(profile, "source_text", || document.text_view());

        if matches!(syntax.status(), ParseStatus::RawFallback(_)) {
            return Self::raw(
                document.revision(),
                syntax.source_len(),
                source.into_owned(),
                blocks,
                syntax,
                ProjectionFallbackReason::SyntaxRawFallback,
            );
        }

        let owners = projection_stage!(profile, "owner_index", || OwnerLookup::for_kinds(
            syntax.root(),
            delimiters
                .spans()
                .iter()
                .map(|span| span.owner())
                .chain(std::iter::once(SyntaxKind::BlockQuote))
        ));
        let reveal_groups =
            match projection_stage!(profile, "reveal_grouping", || group_reveal_delimiters(
                &owners,
                delimiters.spans()
            ))
            .and_then(|grouped| {
                projection_stage!(profile, "reveal_materialize", || materialize_reveal_groups(
                    &source, grouped, policy, context
                ))
            }) {
                Ok(groups) => groups,
                Err(ProjectionFallbackReason::UnownedDelimiter) => {
                    return Self::raw(
                        document.revision(),
                        syntax.source_len(),
                        source.into_owned(),
                        blocks,
                        syntax,
                        ProjectionFallbackReason::UnownedDelimiter,
                    );
                }
                Err(reason) => {
                    return Self::raw(
                        document.revision(),
                        syntax.source_len(),
                        source.into_owned(),
                        blocks,
                        syntax,
                        reason,
                    );
                }
            };

        let mut concealed = projection_stage!(profile, "conceal_spans", || {
            reveal_groups
                .iter()
                .filter(|group| !group.revealed)
                .flat_map(|group| {
                    group.delimiters.iter().map(|delimiter| ConcealSpan {
                        kind: delimiter.kind(),
                        source_range: delimiter.range(),
                        group: group.id,
                    })
                })
                .collect::<Vec<_>>()
        });

        let mut structural_padding = projection_stage!(profile, "structural_padding", || {
            build_structural_padding(&source, &reveal_groups)
        })?;
        let mut widget_candidates = projection_stage!(profile, "builtin_candidates", || {
            build_widget_candidates(&source, syntax.root(), policy, context)
        })?;
        if let Some(extensions) = extensions {
            widget_candidates.extend(projection_stage!(profile, "extension_candidates", || {
                build_extension_widget_candidates(&source, &owners, extensions, policy, context)
            })?);
            widget_candidates = projection_stage!(profile, "normalize_ownership", || {
                normalize_widget_candidate_ownership(widget_candidates)
            });
        }
        projection_stage!(profile, "shadow_filter", || {
            let mut shadowed = ContainmentSet::new(widget_candidates.iter().flat_map(|widget| {
                let concealed = (!widget.active).then_some(widget.conceal_range);
                let owner = matches!(widget.kind, WidgetKind::Callout | WidgetKind::CustomEmbed)
                    .then_some(widget.source_range);
                concealed.into_iter().chain(owner)
            }));
            concealed.retain(|span| !shadowed.contains(span.source_range));
            structural_padding.retain(|span| !shadowed.contains(span.source_range));
        });

        let Some(omitted_ranges) = projection_stage!(profile, "overlap_check", || {
            sorted_omissions(&concealed, &structural_padding, &widget_candidates)
        }) else {
            return Self::raw(
                document.revision(),
                syntax.source_len(),
                source.into_owned(),
                blocks,
                syntax,
                ProjectionFallbackReason::OverlappingConcealment,
            );
        };

        let map = projection_stage!(profile, "map", || {
            ProjectionMap::from_sorted_concealed(syntax.source_len(), omitted_ranges)
        })?;
        let text = projection_stage!(profile, "materialize", || {
            materialize_projection(&source, map.concealed_ranges())
        });
        let projected_blocks =
            projection_stage!(profile, "project_blocks", || project_blocks(blocks, &map))?;
        let styles = projection_stage!(profile, "project_styles", || project_styles(
            syntax.root(),
            &map
        ))?;
        let widgets = projection_stage!(profile, "project_widgets", || {
            project_widgets(widget_candidates, &map)
        })?;

        Ok(Self {
            revision: syntax.revision(),
            source_len: syntax.source_len(),
            text,
            status: ProjectionStatus::Projected,
            map,
            blocks: projected_blocks,
            styles,
            widgets,
            reveal_groups,
            concealed,
            structural_padding,
        })
    }

    fn raw(
        revision: Revision,
        source_len: TextSize,
        source: String,
        blocks: &BlockSnapshot,
        syntax: &SyntaxSnapshot,
        reason: ProjectionFallbackReason,
    ) -> Result<Self, ProjectionBuildError> {
        let map = ProjectionMap::identity(source_len);
        let projected_blocks = project_blocks(blocks, &map)?;
        let styles = project_styles(syntax.root(), &map)?;

        Ok(Self {
            revision,
            source_len,
            text: source,
            status: ProjectionStatus::RawFallback(reason),
            map,
            blocks: projected_blocks,
            styles,
            widgets: Vec::new(),
            reveal_groups: Vec::new(),
            concealed: Vec::new(),
            structural_padding: Vec::new(),
        })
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
    pub fn text(&self) -> &str {
        &self.text
    }

    /// Requested String capacity, not physical allocator usage.
    #[cfg(feature = "cost-profiling")]
    #[must_use]
    pub fn profile_text_capacity(&self) -> usize {
        self.text.capacity()
    }

    /// Requested outer/group delimiter capacities; excludes unrelated projection storage.
    #[cfg(feature = "cost-profiling")]
    #[must_use]
    pub fn profile_reveal_heap_capacity(&self) -> usize {
        capacity_sum(
            std::iter::once(capacity_bytes::<RevealGroup>(self.reveal_groups.capacity())).chain(
                self.reveal_groups
                    .iter()
                    .map(|g| capacity_bytes::<DelimiterSpan>(g.delimiters.capacity())),
            ),
        )
    }
    /// Requested widget Vec and recursively owned payload capacities. Excludes
    /// allocator overhead, other projection vectors and the source AST.
    #[cfg(feature = "cost-profiling")]
    #[must_use]
    pub fn profile_widget_heap_capacity(&self) -> usize {
        capacity_sum(
            std::iter::once(capacity_bytes::<ProjectedWidget>(self.widgets.capacity())).chain(
                self.widgets
                    .iter()
                    .map(|widget| payload_heap_capacity(&widget.payload)),
            ),
        )
    }

    #[must_use]
    pub const fn status(&self) -> ProjectionStatus {
        self.status
    }

    #[must_use]
    pub const fn map(&self) -> &ProjectionMap {
        &self.map
    }

    #[must_use]
    pub fn blocks(&self) -> &[ProjectedBlock] {
        &self.blocks
    }

    #[must_use]
    pub fn styles(&self) -> &[StyleSpan] {
        &self.styles
    }

    #[must_use]
    pub fn widgets(&self) -> &[ProjectedWidget] {
        &self.widgets
    }

    #[must_use]
    pub fn reveal_groups(&self) -> &[RevealGroup] {
        &self.reveal_groups
    }

    #[must_use]
    pub fn concealed_spans(&self) -> &[ConcealSpan] {
        &self.concealed
    }

    #[must_use]
    pub fn structural_padding_spans(&self) -> &[StructuralPaddingSpan] {
        &self.structural_padding
    }
}

fn validate_extension_input(
    document: &DocumentSnapshot,
    extensions: &ExtensionSnapshot,
) -> Result<(), ProjectionBuildError> {
    let revision = document.revision();
    if extensions.revision() != revision {
        return Err(ProjectionBuildError::RevisionMismatch {
            input: "extensions",
            document: revision,
            other: extensions.revision(),
        });
    }
    let document_len = document
        .len()
        .map_err(|_| ProjectionBuildError::DocumentTooLarge)?;
    if extensions.source_len() != document_len {
        return Err(ProjectionBuildError::SourceLengthMismatch {
            input: "extensions",
            document: document_len,
            other: extensions.source_len(),
        });
    }
    Ok(())
}

fn validate_inputs(
    document: &DocumentSnapshot,
    syntax: &SyntaxSnapshot,
    blocks: &BlockSnapshot,
    delimiters: &DelimiterSnapshot,
) -> Result<(), ProjectionBuildError> {
    let revision = document.revision();
    if syntax.revision() != revision {
        return Err(ProjectionBuildError::RevisionMismatch {
            input: "syntax",
            document: revision,
            other: syntax.revision(),
        });
    }
    if blocks.revision() != revision {
        return Err(ProjectionBuildError::RevisionMismatch {
            input: "blocks",
            document: revision,
            other: blocks.revision(),
        });
    }
    if delimiters.revision() != revision {
        return Err(ProjectionBuildError::RevisionMismatch {
            input: "delimiters",
            document: revision,
            other: delimiters.revision(),
        });
    }

    let document_len = document
        .len()
        .map_err(|_| ProjectionBuildError::DocumentTooLarge)?;
    for (input, len) in [
        ("syntax", syntax.source_len()),
        ("blocks", blocks.source_len()),
        ("delimiters", delimiters.source_len()),
    ] {
        if len != document_len {
            return Err(ProjectionBuildError::SourceLengthMismatch {
                input,
                document: document_len,
                other: len,
            });
        }
    }

    Ok(())
}

type RevealGroupKey = (u32, u32, u32);
#[cfg(any(test, feature = "cost-profiling"))]
type PendingRevealGroup = (SyntaxKind, TextRange, Vec<DelimiterSpan>);
type PackedRevealGroup = (SyntaxKind, TextRange, DelimiterStorage);

enum GroupedReveal {
    #[cfg(feature = "cost-profiling")]
    BTree(BTreeMap<RevealGroupKey, PendingRevealGroup>),
    Sorted(Vec<PackedRevealGroup>),
}

fn group_reveal_delimiters(
    owners: &OwnerLookup<'_>,
    delimiters: &[DelimiterSpan],
) -> Result<GroupedReveal, ProjectionFallbackReason> {
    #[cfg(feature = "cost-profiling")]
    if crate::cost_profile::is_traversal_baseline() {
        return group_reveal_btree(owners, delimiters).map(GroupedReveal::BTree);
    }
    // Resolve in original order so the first invalid owner still triggers
    // the same fallback. Ordinals preserve stable equal-range delimiter order.
    let mut entries = {
        #[cfg(feature = "cost-profiling")]
        let _scope = crate::cost_profile::DetailScope::new("reveal.assign");
        let mut entries: Vec<(RevealGroupKey, DelimiterSpan, usize)> =
            Vec::with_capacity(delimiters.len());
        for (ordinal, delimiter) in delimiters.iter().enumerate() {
            let owner = owners.smallest_containing(delimiter.owner(), delimiter.range());
            let Some(owner) = owner else {
                #[cfg(feature = "cost-profiling")]
                crate::cost_profile::record_grouping(ordinal + 1, 0, 0);
                return Err(ProjectionFallbackReason::UnownedDelimiter);
            };
            let owner_range = owner.range();
            let key = (
                owner_range.start().get(),
                owner_range.end().get(),
                syntax_kind_order(delimiter.owner()),
            );
            entries.push((key, *delimiter, ordinal));
        }
        #[cfg(feature = "cost-profiling")]
        crate::cost_profile::record_grouping(entries.len(), 0, 0);
        entries
    };
    {
        #[cfg(feature = "cost-profiling")]
        let _scope = crate::cost_profile::DetailScope::new("reveal.sort");
        entries.sort_unstable_by_key(|(key, delimiter, ordinal)| {
            (
                *key,
                delimiter.range().start().get(),
                delimiter.range().end().get(),
                *ordinal,
            )
        });
    }
    let grouped = {
        #[cfg(feature = "cost-profiling")]
        let _scope = crate::cost_profile::DetailScope::new("reveal.collect");
        let count = entries
            .iter()
            .enumerate()
            .filter(|(i, e)| *i == 0 || entries[*i - 1].0 != e.0)
            .count();
        let mut grouped = Vec::with_capacity(count);
        #[cfg(feature = "cost-profiling")]
        let force_heap = crate::cost_profile::is_group_baseline();
        #[cfg(not(feature = "cost-profiling"))]
        let force_heap = false;
        // A linear pass over equal-key runs avoids a binary search through the
        // rest of the document for every one- or two-delimiter group.
        for run in entries.chunk_by(|a, b| a.0 == b.0) {
            let key = run[0].0;
            let range = TextRange::new(TextSize::new(key.0), TextSize::new(key.1))
                .expect("validated owner range");
            let spans = if !force_heap && run.len() == 1 {
                DelimiterStorage::One(run[0].1)
            } else {
                DelimiterStorage::from(run.iter().map(|entry| entry.1).collect::<Vec<_>>())
            };
            grouped.push((run[0].1.owner(), range, spans));
        }
        #[cfg(feature = "cost-profiling")]
        crate::cost_profile::record_grouping(
            0,
            grouped.len(),
            grouped.iter().map(|g| g.2.capacity()).sum(),
        );
        #[cfg(feature = "cost-profiling")]
        crate::cost_profile::record_inline_groups(
            grouped.iter().filter(|g| g.2.is_inline()).count(),
        );
        grouped
    };
    Ok(GroupedReveal::Sorted(grouped))
}

#[cfg(feature = "cost-profiling")]
fn group_reveal_btree(
    owners: &OwnerLookup<'_>,
    delimiters: &[DelimiterSpan],
) -> Result<BTreeMap<RevealGroupKey, PendingRevealGroup>, ProjectionFallbackReason> {
    #[cfg(feature = "cost-profiling")]
    let _scope = crate::cost_profile::DetailScope::new("reveal.btree");
    let mut grouped: BTreeMap<RevealGroupKey, PendingRevealGroup> = BTreeMap::new();

    for (ordinal, delimiter) in delimiters.iter().enumerate() {
        let Some(owner_range) = owners
            .smallest_containing(delimiter.owner(), delimiter.range())
            .map(SyntaxNode::range)
        else {
            crate::cost_profile::record_grouping(
                ordinal + 1,
                grouped.len(),
                grouped.values().map(|g| g.2.capacity()).sum(),
            );
            return Err(ProjectionFallbackReason::UnownedDelimiter);
        };
        let key = (
            owner_range.start().get(),
            owner_range.end().get(),
            syntax_kind_order(delimiter.owner()),
        );
        grouped
            .entry(key)
            .or_insert_with(|| (delimiter.owner(), owner_range, Vec::new()))
            .2
            .push(*delimiter);
    }

    #[cfg(feature = "cost-profiling")]
    crate::cost_profile::record_grouping(
        delimiters.len(),
        grouped.len(),
        grouped.values().map(|g| g.2.capacity()).sum(),
    );
    Ok(grouped)
}

fn materialize_reveal_groups(
    source: &str,
    grouped: GroupedReveal,
    policy: RevealPolicy,
    context: &RevealContext,
) -> Result<Vec<RevealGroup>, ProjectionFallbackReason> {
    match grouped {
        #[cfg(feature = "cost-profiling")]
        GroupedReveal::BTree(groups) => materialize_reveal_iter(
            source,
            groups
                .into_values()
                .map(|(kind, range, spans)| (kind, range, spans.into())),
            false,
            policy,
            context,
        ),
        GroupedReveal::Sorted(groups) => {
            materialize_reveal_iter(source, groups, true, policy, context)
        }
    }
}

fn materialize_reveal_iter(
    source: &str,
    grouped: impl IntoIterator<Item = PackedRevealGroup>,
    sorted: bool,
    policy: RevealPolicy,
    context: &RevealContext,
) -> Result<Vec<RevealGroup>, ProjectionFallbackReason> {
    let mut groups = grouped
        .into_iter()
        .enumerate()
        .map(|(index, (owner, source_range, mut delimiters))| {
            if !sorted {
                delimiters.sort_by_key(|delimiter| {
                    (
                        delimiter.range().start().get(),
                        delimiter.range().end().get(),
                    )
                });
            }
            let id = RevealGroupId(
                u32::try_from(index + 1)
                    .map_err(|_| ProjectionFallbackReason::OverlappingConcealment)?,
            );
            Ok(RevealGroup {
                id,
                owner,
                source_range,
                delimiters,
                revealed: policy == RevealPolicy::SourceVisible,
            })
        })
        .collect::<Result<Vec<_>, ProjectionFallbackReason>>()?;

    if policy == RevealPolicy::ConcealInactive {
        apply_reveal_context(source, &mut groups, context);
    }

    Ok(groups)
}

fn apply_reveal_context(source: &str, groups: &mut [RevealGroup], context: &RevealContext) {
    for caret in context.carets() {
        reveal_point(source, groups, *caret);
    }
    for selection in context.selections() {
        reveal_interaction_range(source, groups, *selection);
    }
    for composition in context.compositions() {
        reveal_interaction_range(source, groups, *composition);
    }
}

fn reveal_point(source: &str, groups: &mut [RevealGroup], point: TextSize) {
    let ranges = groups
        .iter()
        .map(|group| trim_trailing_line_break(source, group.source_range))
        .collect::<Vec<_>>();
    let candidates = ranges
        .iter()
        .enumerate()
        .filter_map(|(index, range)| range_contains_point(*range, point).then_some(index))
        .collect::<Vec<_>>();

    let reveal = candidates
        .iter()
        .copied()
        .filter(|candidate| {
            !candidates.iter().copied().any(|other| {
                other != *candidate
                    && strictly_contains(ranges[*candidate], ranges[other])
                    && range_contains_point(ranges[other], point)
            })
        })
        .collect::<Vec<_>>();

    for index in reveal {
        groups[index].revealed = true;
    }
}

fn reveal_interaction_range(source: &str, groups: &mut [RevealGroup], interaction: TextRange) {
    if interaction.is_empty() {
        reveal_point(source, groups, interaction.start());
        return;
    }

    // A group is shadowed only by a strictly nested range containing the
    // *entire* interaction. Both grouping paths sort by (start, end, kind).
    // Walk later starts first, but shorter ends first within a shared start:
    // every possible shadow then precedes its outer group. Trimming CR/LF
    // preserves that end order (possibly creating ties).
    //
    // Of the containing ranges seen so far, only the least end matters.
    // Keep the later start on equal ends so a strict inner range wins over
    // an exact tie. Equal ranges alone must never shadow one another.
    let mut tightest: Option<TextRange> = None;
    for shared_start in groups
        .chunk_by_mut(|a, b| a.source_range.start() == b.source_range.start())
        .rev()
    {
        for group in shared_start {
            #[cfg(test)]
            reveal_tests::record_visit();
            let range = trim_trailing_line_break(source, group.source_range);
            if !ranges_overlap_nonempty(range, interaction) {
                continue;
            }
            if !tightest.is_some_and(|inner| strictly_contains(range, inner)) {
                group.revealed = true;
            }
            if range_contains(range, interaction)
                && tightest.is_none_or(|inner| range.end() < inner.end())
            {
                tightest = Some(range);
            }
        }
    }
}

fn trim_trailing_line_break(source: &str, range: TextRange) -> TextRange {
    let bytes = source.as_bytes();
    let start = range.start().to_usize();
    let mut end = range.end().to_usize().min(bytes.len());
    if end > start && bytes[end - 1] == b'\n' {
        end -= 1;
        if end > start && bytes[end - 1] == b'\r' {
            end -= 1;
        }
    } else if end > start && bytes[end - 1] == b'\r' {
        end -= 1;
    }
    TextSize::try_from_usize(end)
        .ok()
        .and_then(|trimmed_end| TextRange::new(range.start(), trimmed_end).ok())
        .unwrap_or(range)
}

const fn range_contains_point(range: TextRange, point: TextSize) -> bool {
    range.start().get() <= point.get() && point.get() <= range.end().get()
}

const fn strictly_contains(outer: TextRange, inner: TextRange) -> bool {
    range_contains(outer, inner)
        && (outer.start().get() < inner.start().get() || inner.end().get() < outer.end().get())
}

const fn ranges_overlap_nonempty(left: TextRange, right: TextRange) -> bool {
    left.start().get() < right.end().get() && right.start().get() < left.end().get()
}

fn build_structural_padding(
    source: &str,
    groups: &[RevealGroup],
) -> Result<Vec<StructuralPaddingSpan>, ProjectionBuildError> {
    let mut padding = Vec::new();

    for group in groups.iter().filter(|group| !group.revealed) {
        for delimiter in &group.delimiters {
            let range = delimiter.range().as_usize_range();
            match delimiter.kind() {
                DelimiterKind::HeadingPrefix => {
                    let line_start = source[..range.start]
                        .rfind('\n')
                        .map_or(0, |index| index + 1);
                    if source.as_bytes()[line_start..range.start]
                        .iter()
                        .all(|byte| *byte == b' ')
                    {
                        push_structural_padding(
                            &mut padding,
                            source,
                            group.id,
                            StructuralPaddingKind::HeadingIndent,
                            line_start,
                            range.start,
                        )?;
                    }

                    let end = horizontal_whitespace_end(source, range.end, source.len());
                    push_structural_padding(
                        &mut padding,
                        source,
                        group.id,
                        StructuralPaddingKind::HeadingSeparator,
                        range.end,
                        end,
                    )?;
                }
                DelimiterKind::HeadingSuffix => {
                    let start = horizontal_whitespace_start(source, range.start, 0);
                    push_structural_padding(
                        &mut padding,
                        source,
                        group.id,
                        StructuralPaddingKind::HeadingClosingSeparator,
                        start,
                        range.start,
                    )?;
                }
                DelimiterKind::SetextUnderline => {
                    let line_start = source[..range.start]
                        .rfind('\n')
                        .map_or(0, |index| index + 1);
                    if source.as_bytes()[line_start..range.start]
                        .iter()
                        .all(|byte| matches!(byte, b' ' | b'\t'))
                    {
                        push_structural_padding(
                            &mut padding,
                            source,
                            group.id,
                            StructuralPaddingKind::SetextIndent,
                            line_start,
                            range.start,
                        )?;
                    }

                    let mut end = horizontal_whitespace_end(source, range.end, source.len());
                    if source.as_bytes().get(end) == Some(&b'\r')
                        && source.as_bytes().get(end + 1) == Some(&b'\n')
                    {
                        end += 2;
                    } else if source.as_bytes().get(end) == Some(&b'\n') {
                        end += 1;
                    }
                    push_structural_padding(
                        &mut padding,
                        source,
                        group.id,
                        StructuralPaddingKind::SetextLineEnding,
                        range.end,
                        end,
                    )?;
                }
                DelimiterKind::BlockQuoteMarker => {
                    let end = match source.as_bytes().get(range.end) {
                        Some(b' ' | b'\t') => range.end + 1,
                        _ => range.end,
                    };
                    push_structural_padding(
                        &mut padding,
                        source,
                        group.id,
                        StructuralPaddingKind::BlockQuoteSeparator,
                        range.end,
                        end,
                    )?;
                }
                DelimiterKind::ListMarker => {
                    let end = list_separator_end(source, range.end);
                    push_structural_padding(
                        &mut padding,
                        source,
                        group.id,
                        StructuralPaddingKind::ListSeparator,
                        range.end,
                        end,
                    )?;
                }
                _ => {}
            }
        }
    }

    padding.sort_by_key(|span| {
        (
            span.source_range.start().get(),
            span.source_range.end().get(),
            structural_padding_kind_code(span.kind),
        )
    });
    padding.dedup_by(|left, right| {
        left.kind == right.kind
            && left.source_range == right.source_range
            && left.group == right.group
    });
    Ok(padding)
}

fn push_structural_padding(
    output: &mut Vec<StructuralPaddingSpan>,
    source: &str,
    group: RevealGroupId,
    kind: StructuralPaddingKind,
    start: usize,
    end: usize,
) -> Result<(), ProjectionBuildError> {
    if start == end {
        return Ok(());
    }
    if start > end
        || end > source.len()
        || !source.is_char_boundary(start)
        || !source.is_char_boundary(end)
    {
        return Err(ProjectionBuildError::InvalidStructuralPaddingBounds { start, end });
    }

    let start =
        TextSize::try_from_usize(start).map_err(|_| ProjectionBuildError::DocumentTooLarge)?;
    let end = TextSize::try_from_usize(end).map_err(|_| ProjectionBuildError::DocumentTooLarge)?;
    let source_range = TextRange::new(start, end).map_err(|_| {
        ProjectionBuildError::InvalidStructuralPaddingBounds {
            start: start.to_usize(),
            end: end.to_usize(),
        }
    })?;
    output.push(StructuralPaddingSpan {
        kind,
        source_range,
        group,
    });
    Ok(())
}

fn horizontal_whitespace_end(source: &str, start: usize, limit: usize) -> usize {
    let mut cursor = start;
    let bytes = source.as_bytes();
    while cursor < limit && matches!(bytes[cursor], b' ' | b'\t') {
        cursor += 1;
    }
    cursor
}

fn horizontal_whitespace_start(source: &str, end: usize, limit: usize) -> usize {
    let mut cursor = end;
    let bytes = source.as_bytes();
    while cursor > limit && matches!(bytes[cursor - 1], b' ' | b'\t') {
        cursor -= 1;
    }
    cursor
}

fn list_separator_end(source: &str, start: usize) -> usize {
    let bytes = source.as_bytes();
    match bytes.get(start) {
        Some(b'\t') => start + 1,
        Some(b' ') => {
            let mut cursor = start;
            while cursor < bytes.len() && bytes[cursor] == b' ' {
                cursor += 1;
            }
            let count = cursor - start;
            if count <= 4 { cursor } else { start + 1 }
        }
        _ => start,
    }
}

const fn structural_padding_kind_code(kind: StructuralPaddingKind) -> u8 {
    match kind {
        StructuralPaddingKind::HeadingIndent => 0,
        StructuralPaddingKind::HeadingSeparator => 1,
        StructuralPaddingKind::HeadingClosingSeparator => 2,
        StructuralPaddingKind::SetextIndent => 3,
        StructuralPaddingKind::SetextLineEnding => 4,
        StructuralPaddingKind::BlockQuoteSeparator => 5,
        StructuralPaddingKind::ListSeparator => 6,
    }
}

#[cfg(test)]
fn has_overlapping_projection_ranges(
    concealed: &[ConcealSpan],
    structural_padding: &[StructuralPaddingSpan],
    widgets: &[WidgetCandidate],
) -> bool {
    sorted_omissions(concealed, structural_padding, widgets).is_none()
}

// Use the exact same sorted ranges for overlap detection and map creation.
fn sorted_omissions(
    concealed: &[ConcealSpan],
    structural_padding: &[StructuralPaddingSpan],
    widgets: &[WidgetCandidate],
) -> Option<Vec<TextRange>> {
    let mut ranges = concealed
        .iter()
        .map(|span| span.source_range)
        .chain(structural_padding.iter().map(|span| span.source_range))
        .chain(
            widgets
                .iter()
                .filter(|widget| !widget.active)
                .map(|widget| widget.conceal_range),
        )
        .collect::<Vec<_>>();
    ranges.sort_by_key(|range| (range.start().get(), range.end().get()));

    let overlaps = ranges
        .windows(2)
        .any(|pair| pair[0].end() > pair[1].start());
    (!overlaps).then_some(ranges)
}

fn merge_concealed(ranges: Vec<TextRange>) -> Result<Vec<TextRange>, ProjectionBuildError> {
    let mut merged: Vec<TextRange> = Vec::new();

    for range in ranges {
        if range.is_empty() {
            continue;
        }
        match merged.last_mut() {
            Some(last) if range.start() <= last.end() => {
                if range.end() > last.end() {
                    *last = TextRange::new(last.start(), range.end())
                        .expect("merged conceal range is ordered");
                }
            }
            _ => merged.push(range),
        }
    }

    Ok(merged)
}

fn materialize_projection(source: &str, concealed: &[TextRange]) -> String {
    if concealed.is_empty() {
        return source.to_owned();
    }

    let removed = concealed
        .iter()
        .map(|range| range.len().to_usize())
        .sum::<usize>();
    let mut output = String::with_capacity(source.len().saturating_sub(removed));
    let mut cursor = 0;

    for range in concealed {
        let source_range = range.as_usize_range();
        output.push_str(&source[cursor..source_range.start]);
        cursor = source_range.end;
    }
    output.push_str(&source[cursor..]);
    output
}

fn project_blocks(
    blocks: &BlockSnapshot,
    map: &ProjectionMap,
) -> Result<Vec<ProjectedBlock>, ProjectionBuildError> {
    let mut projector = RangeProjector::new(map);
    blocks
        .blocks()
        .iter()
        .map(|block| {
            Ok(ProjectedBlock {
                id: block.id(),
                source_range: block.range(),
                projected_range: projector.project(block.range())?,
            })
        })
        .collect()
}

fn build_widget_candidates(
    source: &str,
    root: &SyntaxNode,
    policy: RevealPolicy,
    context: &RevealContext,
) -> Result<Vec<WidgetCandidate>, ProjectionBuildError> {
    let mut widgets = Vec::new();
    collect_widget_candidates(source, root, policy, context, &mut widgets)?;
    widgets.sort_by_key(|widget| {
        (
            widget.source_range.start().get(),
            widget.source_range.end().get(),
        )
    });
    Ok(widgets)
}

fn collect_widget_candidates(
    source: &str,
    node: &SyntaxNode,
    policy: RevealPolicy,
    context: &RevealContext,
    output: &mut Vec<WidgetCandidate>,
) -> Result<(), ProjectionBuildError> {
    match node.kind() {
        SyntaxKind::Rule => {
            let source_range = node.range();
            let conceal_range = horizontal_rule_conceal_range(source, source_range)?;
            let active = policy == RevealPolicy::SourceVisible
                || context_touches_range(source, context, conceal_range);
            output.push(WidgetCandidate {
                kind: WidgetKind::HorizontalRule,
                payload: WidgetPayload::None,
                source_range,
                conceal_range,
                active,
            });
        }
        SyntaxKind::TaskListMarker { checked } => {
            let source_range = node.range();
            let active = policy == RevealPolicy::SourceVisible
                || context_touches_range(source, context, source_range);
            output.push(WidgetCandidate {
                kind: WidgetKind::TaskCheckbox,
                payload: WidgetPayload::TaskCheckbox { checked },
                source_range,
                conceal_range: source_range,
                active,
            });
        }
        SyntaxKind::Table => {
            let source_range = node.range();
            let active = policy == RevealPolicy::SourceVisible
                || context_touches_range(source, context, source_range);
            if let Some(table) = table_widget_data(source, node) {
                output.push(WidgetCandidate {
                    kind: WidgetKind::Table,
                    payload: WidgetPayload::Table(table),
                    source_range,
                    conceal_range: source_range,
                    active,
                });
                if !active {
                    return Ok(());
                }
            }
        }
        SyntaxKind::Image if image_is_standalone(source, node.range()) => {
            let source_range = node.range();
            let active = policy == RevealPolicy::SourceVisible
                || context_touches_range(source, context, source_range);
            if let Some(image) = image_widget_data(source, node) {
                output.push(WidgetCandidate {
                    kind: WidgetKind::Image,
                    payload: WidgetPayload::Image(image),
                    source_range,
                    conceal_range: source_range,
                    active,
                });
            }
        }
        SyntaxKind::DisplayMath => {
            let source_range = node.range();
            let active = policy == RevealPolicy::SourceVisible
                || context_touches_range(source, context, source_range);
            if let SyntaxMetadata::DisplayMath { content } = node.metadata() {
                output.push(WidgetCandidate {
                    kind: WidgetKind::DisplayMath,
                    payload: WidgetPayload::DisplayMath(MathWidgetData {
                        tex: content.clone(),
                    }),
                    source_range,
                    conceal_range: source_range,
                    active,
                });
            }
        }
        _ => {}
    }

    for child in node.children() {
        collect_widget_candidates(source, child, policy, context, output)?;
    }
    Ok(())
}

fn build_extension_widget_candidates(
    source: &str,
    owners: &OwnerLookup<'_>,
    extensions: &ExtensionSnapshot,
    policy: RevealPolicy,
    context: &RevealContext,
) -> Result<Vec<WidgetCandidate>, ProjectionBuildError> {
    let mut widgets = Vec::new();

    for extension in extensions.matches() {
        if extension.kind().extension() != OBSIDIAN_EXTENSION_ID {
            continue;
        }
        match extension.kind().name() {
            OBSIDIAN_CALLOUT => {
                let marker_range = extension.range();
                let Some(blockquote) =
                    owners.smallest_containing(SyntaxKind::BlockQuote, marker_range)
                else {
                    continue;
                };
                let source_range = extend_range_to_line_ending(source, blockquote.range())?;
                let active = policy == RevealPolicy::SourceVisible
                    || context_touches_range(source, context, source_range);
                let callout_type = extension.attribute("type").unwrap_or("note").to_owned();
                let title = extension.attribute("title").unwrap_or("").to_owned();
                let fold = extension
                    .attribute("fold")
                    .and_then(|value| value.chars().next());
                let body = callout_body_visible_text(source, blockquote, source_range);

                widgets.push(WidgetCandidate {
                    kind: WidgetKind::Callout,
                    payload: WidgetPayload::Callout(CalloutWidgetData::new(
                        callout_type,
                        title,
                        fold,
                        body,
                        widget_source_newlines(source, source_range),
                    )),
                    source_range,
                    conceal_range: source_range,
                    active,
                });
            }
            OBSIDIAN_EMBED if image_is_standalone(source, extension.range()) => {
                let source_range = extension.range();
                let active = policy == RevealPolicy::SourceVisible
                    || context_touches_range(source, context, source_range);
                widgets.push(WidgetCandidate {
                    kind: WidgetKind::CustomEmbed,
                    payload: WidgetPayload::CustomEmbed(CustomEmbedWidgetData {
                        target: extension.attribute("target").unwrap_or("").to_owned(),
                        path: extension.attribute("path").unwrap_or("").to_owned(),
                        fragment: extension.attribute("fragment").map(str::to_owned),
                        display: extension.attribute("display").map(str::to_owned),
                    }),
                    source_range,
                    conceal_range: source_range,
                    active,
                });
            }
            _ => {}
        }
    }

    widgets.sort_by_key(|widget| {
        (
            widget.source_range.start().get(),
            widget.source_range.end().get(),
        )
    });
    Ok(widgets)
}

fn normalize_widget_candidate_ownership(mut widgets: Vec<WidgetCandidate>) -> Vec<WidgetCandidate> {
    let mut extension_owner_ranges = ContainmentSet::new(
        widgets
            .iter()
            .filter(|widget| matches!(widget.kind, WidgetKind::Callout | WidgetKind::CustomEmbed))
            .map(|widget| widget.source_range),
    );

    widgets.retain(|widget| {
        if matches!(widget.kind, WidgetKind::Callout | WidgetKind::CustomEmbed) {
            return true;
        }

        !extension_owner_ranges.contains(widget.source_range)
    });
    widgets.sort_by_key(|widget| {
        (
            widget.source_range.start().get(),
            widget.source_range.end().get(),
        )
    });
    widgets
}

fn extend_range_to_line_ending(
    source: &str,
    range: TextRange,
) -> Result<TextRange, ProjectionBuildError> {
    let bytes = range.as_usize_range();
    if bytes.end > source.len()
        || !source.is_char_boundary(bytes.start)
        || !source.is_char_boundary(bytes.end)
    {
        return Err(ProjectionBuildError::InvalidWidgetBounds {
            start: bytes.start,
            end: bytes.end,
        });
    }

    let mut end = bytes.end;
    let already_has_line_ending =
        end > bytes.start && matches!(source.as_bytes()[end - 1], b'\r' | b'\n');
    if !already_has_line_ending && end < source.len() {
        if source.as_bytes()[end] == b'\r' {
            end += 1;
        }
        if end < source.len() && source.as_bytes()[end] == b'\n' {
            end += 1;
        }
    }

    TextRange::new(
        TextSize::try_from_usize(bytes.start)
            .map_err(|_| ProjectionBuildError::DocumentTooLarge)?,
        TextSize::try_from_usize(end).map_err(|_| ProjectionBuildError::DocumentTooLarge)?,
    )
    .map_err(|_| ProjectionBuildError::InvalidWidgetBounds {
        start: bytes.start,
        end,
    })
}

fn callout_body_visible_text(source: &str, blockquote: &SyntaxNode, range: TextRange) -> String {
    let source_range = range.as_usize_range();
    let Some(block_source) = source.get(source_range.clone()) else {
        return String::new();
    };
    let Some(first_line_break) = block_source.find('\n') else {
        return String::new();
    };
    let body_start = source_range.start + first_line_break + 1;
    let Ok(body_start) = TextSize::try_from_usize(body_start) else {
        return String::new();
    };

    let mut body = String::new();
    collect_visible_callout_text(source, blockquote, body_start, &mut body);
    body.trim().to_owned()
}

fn collect_visible_callout_text(
    source: &str,
    node: &SyntaxNode,
    body_start: TextSize,
    output: &mut String,
) {
    if node.range().end() <= body_start {
        return;
    }

    match node.kind() {
        SyntaxKind::Text | SyntaxKind::Html | SyntaxKind::InlineHtml => {
            if let Some(text) = source_text(source, node.range()) {
                output.push_str(text);
            }
            return;
        }
        SyntaxKind::InlineCode => {
            if let SyntaxMetadata::InlineCode { content } = node.metadata() {
                output.push_str(content);
            }
            return;
        }
        SyntaxKind::InlineMath => {
            if let SyntaxMetadata::InlineMath { content } = node.metadata() {
                output.push_str(content);
            }
            return;
        }
        SyntaxKind::FootnoteReference => {
            if let SyntaxMetadata::FootnoteReference { label } = node.metadata() {
                output.push_str(label);
            }
            return;
        }
        SyntaxKind::SoftBreak | SyntaxKind::HardBreak => {
            output.push('\n');
            return;
        }
        _ => {}
    }

    for child in node.children() {
        collect_visible_callout_text(source, child, body_start, output);
    }
}

fn table_widget_data(source: &str, node: &SyntaxNode) -> Option<TableWidgetData> {
    let SyntaxMetadata::Table { alignments } = node.metadata() else {
        return None;
    };

    let header = node
        .children()
        .iter()
        .find(|child| child.kind() == SyntaxKind::TableHead)
        .map_or_else(Vec::new, |head| table_cells(source, head));
    let rows = node
        .children()
        .iter()
        .filter(|child| child.kind() == SyntaxKind::TableRow)
        .map(|row| table_cells(source, row))
        .collect::<Vec<_>>();

    if header.is_empty() && rows.is_empty() {
        return None;
    }

    Some(TableWidgetData::new(
        alignments.clone(),
        header,
        rows,
        widget_source_newlines(source, node.range()),
    ))
}

fn table_cells(source: &str, row: &SyntaxNode) -> Vec<String> {
    row.children()
        .iter()
        .filter(|child| child.kind() == SyntaxKind::TableCell)
        .map(|cell| {
            let mut text = String::new();
            collect_table_cell_visible_text(source, cell, &mut text);
            text.trim().to_owned()
        })
        .collect()
}

fn collect_table_cell_visible_text(source: &str, node: &SyntaxNode, output: &mut String) {
    match node.kind() {
        SyntaxKind::Text | SyntaxKind::Html | SyntaxKind::InlineHtml => {
            if let Some(text) = source_text(source, node.range()) {
                output.push_str(text);
            }
            return;
        }
        SyntaxKind::InlineCode => {
            if let SyntaxMetadata::InlineCode { content } = node.metadata() {
                output.push_str(content);
            }
            return;
        }
        SyntaxKind::InlineMath => {
            if let SyntaxMetadata::InlineMath { content } = node.metadata() {
                output.push_str(content);
            }
            return;
        }
        SyntaxKind::FootnoteReference => {
            if let SyntaxMetadata::FootnoteReference { label } = node.metadata() {
                output.push_str(label);
            }
            return;
        }
        SyntaxKind::SoftBreak | SyntaxKind::HardBreak => {
            output.push(' ');
            return;
        }
        _ => {}
    }

    for child in node.children() {
        collect_table_cell_visible_text(source, child, output);
    }
}

fn widget_source_newlines(source: &str, range: TextRange) -> Option<u32> {
    let bytes = source_text(source, range)?.bytes();
    u32::try_from(bytes.filter(|byte| *byte == b'\n').count()).ok()
}

fn source_text(source: &str, range: TextRange) -> Option<&str> {
    let range = range.as_usize_range();
    (range.end <= source.len()
        && source.is_char_boundary(range.start)
        && source.is_char_boundary(range.end))
    .then(|| &source[range])
}

fn image_widget_data(source: &str, node: &SyntaxNode) -> Option<ImageWidgetData> {
    let SyntaxMetadata::Image(metadata) = node.metadata() else {
        return None;
    };

    let mut alt = String::new();
    collect_image_alt_text(source, node, &mut alt);

    Some(ImageWidgetData {
        destination: metadata.destination().to_owned(),
        title: metadata.title().to_owned(),
        alt,
    })
}

fn collect_image_alt_text(source: &str, node: &SyntaxNode, output: &mut String) {
    for child in node.children() {
        if child.kind() == SyntaxKind::Text {
            let range = child.range().as_usize_range();
            if range.end <= source.len()
                && source.is_char_boundary(range.start)
                && source.is_char_boundary(range.end)
            {
                output.push_str(&source[range]);
            }
        } else {
            collect_image_alt_text(source, child, output);
        }
    }
}

fn image_is_standalone(source: &str, source_range: TextRange) -> bool {
    let range = source_range.as_usize_range();
    if range.end > source.len()
        || !source.is_char_boundary(range.start)
        || !source.is_char_boundary(range.end)
    {
        return false;
    }

    let line_start = source[..range.start]
        .rfind('\n')
        .map_or(0, |index| index + 1);
    let line_end = source[range.end..]
        .find('\n')
        .map_or(source.len(), |relative| range.end + relative);

    source[line_start..line_end].trim() == source[range].trim()
}

fn horizontal_rule_conceal_range(
    source: &str,
    source_range: TextRange,
) -> Result<TextRange, ProjectionBuildError> {
    let range = source_range.as_usize_range();
    if range.end > source.len()
        || !source.is_char_boundary(range.start)
        || !source.is_char_boundary(range.end)
    {
        return Err(ProjectionBuildError::InvalidWidgetBounds {
            start: range.start,
            end: range.end,
        });
    }

    let bytes = source.as_bytes();
    let mut end = range.end;
    while end > range.start && matches!(bytes[end - 1], b'\r' | b'\n') {
        end -= 1;
    }
    if end == range.start {
        return Err(ProjectionBuildError::InvalidWidgetBounds {
            start: range.start,
            end: range.end,
        });
    }

    let start = TextSize::try_from_usize(range.start)
        .map_err(|_| ProjectionBuildError::DocumentTooLarge)?;
    let end = TextSize::try_from_usize(end).map_err(|_| ProjectionBuildError::DocumentTooLarge)?;
    TextRange::new(start, end).map_err(|_| ProjectionBuildError::InvalidWidgetBounds {
        start: range.start,
        end: range.end,
    })
}

fn context_touches_range(source: &str, context: &RevealContext, range: TextRange) -> bool {
    let active_range = trim_trailing_line_break(source, range);
    context
        .carets()
        .iter()
        .any(|caret| range_contains_point(active_range, *caret))
        || context.selections().iter().any(|selection| {
            if selection.is_empty() {
                range_contains_point(active_range, selection.start())
            } else {
                ranges_overlap_nonempty(active_range, *selection)
            }
        })
        || context.compositions().iter().any(|composition| {
            if composition.is_empty() {
                range_contains_point(active_range, composition.start())
            } else {
                ranges_overlap_nonempty(active_range, *composition)
            }
        })
}

#[cfg(feature = "cost-profiling")]
fn capacity_bytes<T>(capacity: usize) -> usize {
    capacity
        .checked_mul(std::mem::size_of::<T>())
        .expect("diagnostic capacity overflow")
}
#[cfg(feature = "cost-profiling")]
fn capacity_sum(values: impl IntoIterator<Item = usize>) -> usize {
    values
        .into_iter()
        .try_fold(0_usize, usize::checked_add)
        .expect("diagnostic capacity total overflow")
}
#[cfg(feature = "cost-profiling")]
fn payload_heap_capacity(payload: &WidgetPayload) -> usize {
    match payload {
        WidgetPayload::None | WidgetPayload::TaskCheckbox { .. } => 0,
        WidgetPayload::Image(data) => capacity_sum([
            data.destination.capacity(),
            data.title.capacity(),
            data.alt.capacity(),
        ]),
        WidgetPayload::DisplayMath(data) => data.tex.capacity(),
        WidgetPayload::Callout(data) => capacity_sum([
            data.contents.callout_type.capacity(),
            data.contents.title.capacity(),
            data.contents.body.capacity(),
        ]),
        WidgetPayload::CustomEmbed(data) => capacity_sum([
            data.target.capacity(),
            data.path.capacity(),
            data.fragment.as_ref().map_or(0, String::capacity),
            data.display.as_ref().map_or(0, String::capacity),
        ]),
        WidgetPayload::Table(data) => {
            let data = &data.contents;
            let fixed = [
                capacity_bytes::<SyntaxTableAlignment>(data.alignments.capacity()),
                capacity_bytes::<String>(data.header.capacity()),
                capacity_bytes::<Vec<String>>(data.rows.capacity()),
            ];
            capacity_sum(
                fixed
                    .into_iter()
                    .chain(data.header.iter().map(String::capacity))
                    .chain(data.rows.iter().map(|row| {
                        capacity_sum(
                            std::iter::once(capacity_bytes::<String>(row.capacity()))
                                .chain(row.iter().map(String::capacity)),
                        )
                    })),
            )
        }
    }
}

fn project_widgets(
    candidates: Vec<WidgetCandidate>,
    map: &ProjectionMap,
) -> Result<Vec<ProjectedWidget>, ProjectionBuildError> {
    #[cfg(feature = "cost-profiling")]
    if crate::cost_profile::is_baseline() {
        return candidates
            .iter()
            .filter(|widget| !widget.active)
            .map(|widget| {
                Ok(ProjectedWidget {
                    kind: widget.kind,
                    payload: widget.payload.clone(),
                    source_range: widget.source_range,
                    projected_range: map.source_range_to_projected(widget.conceal_range)?,
                })
            })
            .collect();
    }
    // Do not reuse the larger candidate Vec's storage or retain slack inside
    // nested payloads: the old deep clone kept only their logical lengths.
    let count = candidates.iter().filter(|widget| !widget.active).count();
    let mut projector = RangeProjector::new(map);
    let mut projected = Vec::with_capacity(count);
    for mut widget in candidates.into_iter().filter(|widget| !widget.active) {
        let range = projector.project(widget.conceal_range)?;
        compact_widget_payload(&mut widget.payload);
        projected.push(ProjectedWidget {
            kind: widget.kind,
            payload: widget.payload,
            source_range: widget.source_range,
            projected_range: range,
        });
    }
    Ok(projected)
}

fn compact_widget_payload(payload: &mut WidgetPayload) {
    match payload {
        WidgetPayload::None | WidgetPayload::TaskCheckbox { .. } => {}
        WidgetPayload::Image(data) => {
            data.destination.shrink_to_fit();
            data.title.shrink_to_fit();
            data.alt.shrink_to_fit();
        }
        WidgetPayload::DisplayMath(data) => data.tex.shrink_to_fit(),
        WidgetPayload::Callout(data) => {
            let data = widget_contents_mut(&mut data.contents);
            data.callout_type.shrink_to_fit();
            data.title.shrink_to_fit();
            data.body.shrink_to_fit();
        }
        WidgetPayload::CustomEmbed(data) => {
            data.target.shrink_to_fit();
            data.path.shrink_to_fit();
            if let Some(text) = &mut data.fragment {
                text.shrink_to_fit();
            }
            if let Some(text) = &mut data.display {
                text.shrink_to_fit();
            }
        }
        WidgetPayload::Table(data) => {
            let data = widget_contents_mut(&mut data.contents);
            data.alignments.shrink_to_fit();
            for text in &mut data.header {
                text.shrink_to_fit();
            }
            data.header.shrink_to_fit();
            for row in &mut data.rows {
                for text in row.iter_mut() {
                    text.shrink_to_fit();
                }
                row.shrink_to_fit();
            }
            data.rows.shrink_to_fit();
        }
    }
}

fn project_styles(
    root: &SyntaxNode,
    map: &ProjectionMap,
) -> Result<Vec<StyleSpan>, ProjectionBuildError> {
    let mut styles = Vec::new();
    project_styles_into(root, &mut RangeProjector::new(map), &mut styles)?;
    styles.sort_by_key(|style| {
        (
            style.source_range.start().get(),
            style.source_range.end().get(),
        )
    });
    Ok(styles)
}

fn project_styles_into(
    node: &SyntaxNode,
    projector: &mut RangeProjector<'_>,
    styles: &mut Vec<StyleSpan>,
) -> Result<(), ProjectionBuildError> {
    if let Some(kind) = style_kind(node.kind()) {
        styles.push(StyleSpan {
            kind,
            source_range: node.range(),
            projected_range: projector.project(node.range())?,
        });
    }

    for child in node.children() {
        project_styles_into(child, projector, styles)?;
    }
    Ok(())
}

const fn style_kind(kind: SyntaxKind) -> Option<StyleKind> {
    match kind {
        SyntaxKind::Heading(level) => Some(StyleKind::Heading(level)),
        SyntaxKind::BlockQuote => Some(StyleKind::BlockQuote),
        SyntaxKind::CodeBlock => Some(StyleKind::CodeBlock),
        SyntaxKind::Emphasis => Some(StyleKind::Emphasis),
        SyntaxKind::Strong => Some(StyleKind::Strong),
        SyntaxKind::Strikethrough => Some(StyleKind::Strikethrough),
        SyntaxKind::Link => Some(StyleKind::Link),
        SyntaxKind::InlineCode => Some(StyleKind::InlineCode),
        _ => None,
    }
}

const fn syntax_kind_order(kind: SyntaxKind) -> u32 {
    match kind {
        SyntaxKind::Document => 0,
        SyntaxKind::RawSource => 1,
        SyntaxKind::Paragraph => 2,
        SyntaxKind::Heading(level) => 10 + level as u32,
        SyntaxKind::BlockQuote => 20,
        SyntaxKind::CodeBlock => 21,
        SyntaxKind::HtmlBlock => 22,
        SyntaxKind::List { ordered: false } => 23,
        SyntaxKind::List { ordered: true } => 24,
        SyntaxKind::ListItem => 25,
        SyntaxKind::FootnoteDefinition => 26,
        SyntaxKind::DefinitionList => 27,
        SyntaxKind::DefinitionListTitle => 28,
        SyntaxKind::DefinitionListDefinition => 29,
        SyntaxKind::Table => 30,
        SyntaxKind::TableHead => 31,
        SyntaxKind::TableRow => 32,
        SyntaxKind::TableCell => 33,
        SyntaxKind::Emphasis => 40,
        SyntaxKind::Strong => 41,
        SyntaxKind::Strikethrough => 42,
        SyntaxKind::Superscript => 43,
        SyntaxKind::Subscript => 44,
        SyntaxKind::Link => 45,
        SyntaxKind::Image => 46,
        SyntaxKind::MetadataBlock => 47,
        SyntaxKind::Text => 50,
        SyntaxKind::InlineCode => 51,
        SyntaxKind::InlineMath => 52,
        SyntaxKind::DisplayMath => 53,
        SyntaxKind::Html => 54,
        SyntaxKind::InlineHtml => 55,
        SyntaxKind::FootnoteReference => 56,
        SyntaxKind::SoftBreak => 57,
        SyntaxKind::HardBreak => 58,
        SyntaxKind::Rule => 59,
        SyntaxKind::TaskListMarker { checked: false } => 60,
        SyntaxKind::TaskListMarker { checked: true } => 61,
    }
}

const fn range_contains(outer: TextRange, inner: TextRange) -> bool {
    outer.start().get() <= inner.start().get() && inner.end().get() <= outer.end().get()
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum ProjectionBuildError {
    ExtensionConfigurationMismatch {
        expected: ExtensionConfigId,
        snapshot: ExtensionConfigId,
    },
    RevisionMismatch {
        input: &'static str,
        document: Revision,
        other: Revision,
    },
    SourceLengthMismatch {
        input: &'static str,
        document: TextSize,
        other: TextSize,
    },
    SourceRangeOutsideMap(TextRange),
    ReversedProjectedRange {
        start: ProjectedSize,
        end: ProjectedSize,
    },
    ProjectedLengthOverflow,
    ConcealmentExceedsSource,
    InvalidStructuralPaddingBounds {
        start: usize,
        end: usize,
    },
    InvalidWidgetBounds {
        start: usize,
        end: usize,
    },
    DocumentTooLarge,
}

impl fmt::Display for ProjectionBuildError {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::ExtensionConfigurationMismatch { expected, snapshot } => write!(
                formatter,
                "extension snapshot configuration {} does not match current configuration {}",
                snapshot.get(),
                expected.get()
            ),
            Self::RevisionMismatch {
                input,
                document,
                other,
            } => write!(
                formatter,
                "{input} revision {} does not match document revision {}",
                other.get(),
                document.get()
            ),
            Self::SourceLengthMismatch {
                input,
                document,
                other,
            } => write!(
                formatter,
                "{input} source length {} does not match document length {}",
                other.get(),
                document.get()
            ),
            Self::SourceRangeOutsideMap(range) => {
                write!(
                    formatter,
                    "source range {range:?} is outside the projection map"
                )
            }
            Self::ReversedProjectedRange { start, end } => write!(
                formatter,
                "projected range is reversed: {}..{}",
                start.get(),
                end.get()
            ),
            Self::ProjectedLengthOverflow => write!(formatter, "projected length overflow"),
            Self::ConcealmentExceedsSource => {
                write!(formatter, "concealment exceeds the canonical source length")
            }
            Self::InvalidStructuralPaddingBounds { start, end } => {
                write!(
                    formatter,
                    "structural padding bounds {start}..{end} are invalid"
                )
            }
            Self::InvalidWidgetBounds { start, end } => {
                write!(formatter, "widget bounds {start}..{end} are invalid")
            }
            Self::DocumentTooLarge => {
                write!(formatter, "document exceeds the supported source size")
            }
        }
    }
}

impl Error for ProjectionBuildError {}

#[cfg(test)]
mod mapping_tests;

#[cfg(test)]
mod reveal_tests;

#[cfg(test)]
mod ownership_reference;
#[cfg(test)]
mod ownership_tests;

#[cfg(test)]
mod tests {
    use mdedit_core::{Document, TextRange, TextSize};
    use mdedit_markdown::{
        BlockCache, DelimiterResolver, MarkdownDialect, MarkdownParser, PulldownCmarkParser,
        obsidian_extension_set,
    };

    use super::*;

    #[test]
    fn widget_source_newlines_distinguish_crlf_eof_and_invalid_bounds() {
        let source = "\u{ac00}\r\n\u{4e2d}\u{2028}b";
        let range = |start, end| TextRange::new(TextSize::new(start), TextSize::new(end)).unwrap();
        assert_eq!(widget_source_newlines(source, range(0, 5)), Some(1));
        assert_eq!(widget_source_newlines(source, range(5, 12)), Some(0));
        assert_eq!(widget_source_newlines(source, range(12, 12)), Some(0));
        assert_eq!(widget_source_newlines(source, range(1, 5)), None);
        assert_eq!(widget_source_newlines(source, range(5, 13)), None);
    }

    fn build(source: &str, policy: RevealPolicy, context: &RevealContext) -> Projection {
        build_with_dialect(source, MarkdownDialect::gfm(), policy, context)
    }

    fn build_with_dialect(
        source: &str,
        dialect: MarkdownDialect,
        policy: RevealPolicy,
        context: &RevealContext,
    ) -> Projection {
        let document = Document::new(source).unwrap();
        let snapshot = document.snapshot();
        let syntax = PulldownCmarkParser.parse(&snapshot, &dialect);
        let mut block_cache = BlockCache::new();
        let blocks = block_cache.reconcile(&snapshot, &syntax).unwrap();
        let delimiters = DelimiterResolver.resolve(&snapshot, &syntax).unwrap();

        Projection::build(&snapshot, &syntax, &blocks, &delimiters, policy, context).unwrap()
    }

    fn build_with_obsidian_extensions(
        source: &str,
        policy: RevealPolicy,
        context: &RevealContext,
    ) -> Projection {
        let document = Document::new(source).unwrap();
        let snapshot = document.snapshot();
        let dialect = MarkdownDialect::obsidian();
        let syntax = PulldownCmarkParser.parse(&snapshot, &dialect);
        let extensions = obsidian_extension_set().scan(&snapshot, &syntax).unwrap();
        let mut block_cache = BlockCache::new();
        let blocks = block_cache.reconcile(&snapshot, &syntax).unwrap();
        let delimiters = DelimiterResolver.resolve(&snapshot, &syntax).unwrap();

        Projection::build_with_extensions(
            &snapshot,
            &syntax,
            &blocks,
            &delimiters,
            &extensions,
            policy,
            context,
        )
        .unwrap()
    }

    #[test]
    fn inactive_obsidian_callout_becomes_native_widget_with_full_block_payload() {
        let source = concat!(
            "before\n\n",
            "> [!warning]- Custom title\n",
            "> Be careful.\n",
            "> Second line.\n",
            "\nafter\n",
        );
        let projection = build_with_obsidian_extensions(
            source,
            RevealPolicy::ConcealInactive,
            &RevealContext::new().with_caret(TextSize::ZERO),
        );

        let widget = projection
            .widgets()
            .iter()
            .find(|widget| widget.kind() == WidgetKind::Callout)
            .expect("callout widget");
        let callout = widget.callout().expect("callout payload");

        assert_eq!(callout.callout_type(), "warning");
        assert_eq!(callout.title(), "Custom title");
        assert_eq!(callout.fold(), Some('-'));
        assert_eq!(callout.body(), "Be careful.\nSecond line.");
        assert_eq!(
            &source[widget.source_range().as_usize_range()],
            "> [!warning]- Custom title\n> Be careful.\n> Second line.\n"
        );
        assert!(widget.projected_range().is_empty());
        assert!(!projection.text().contains("[!warning]"));
        assert!(!projection.text().contains("Be careful."));
    }

    #[test]
    fn callout_payload_uses_visible_body_text_without_inline_markdown_markers() {
        let source = concat!(
            "> [!note] Rendered body\n",
            "> **bold** [link](https://example.com) `code`\n",
        );
        let projection = build_with_obsidian_extensions(
            source,
            RevealPolicy::ConcealInactive,
            &RevealContext::new(),
        );

        let callout = projection
            .widgets()
            .iter()
            .find_map(ProjectedWidget::callout)
            .expect("callout payload");

        assert_eq!(callout.body(), "bold link code");
    }

    #[test]
    fn callout_source_reveals_when_caret_enters_callout_body() {
        let source = "> [!note] Title\n> Body text.\n";
        let marker = source.find("Body").unwrap();
        let projection = build_with_obsidian_extensions(
            source,
            RevealPolicy::ConcealInactive,
            &RevealContext::new().with_caret(TextSize::try_from_usize(marker).unwrap()),
        );

        assert_eq!(projection.text(), source);
        assert!(
            projection
                .widgets()
                .iter()
                .all(|widget| widget.kind() != WidgetKind::Callout)
        );
    }

    #[test]
    fn callout_source_reveal_restores_nested_markers_and_widgets() {
        let source = concat!("> [!note] Title\n", "> - [ ] **Task**\n",);
        let marker = source.find("Title").unwrap();
        let projection = build_with_obsidian_extensions(
            source,
            RevealPolicy::ConcealInactive,
            &RevealContext::new().with_caret(TextSize::try_from_usize(marker).unwrap()),
        );

        assert_eq!(
            projection.text(),
            source,
            "activating the callout must reveal nested delimiter, quote, list, and task markers across the owned source range",
        );
        assert!(projection.widgets().iter().all(|widget| {
            !matches!(
                widget.kind(),
                WidgetKind::Callout | WidgetKind::TaskCheckbox
            )
        }));
    }

    #[test]
    fn inactive_obsidian_embed_becomes_custom_embed_widget() {
        let source = concat!(
            "before\n\n",
            "![[diagram.svg#Overview|Architecture]]\n",
            "\nafter\n",
        );
        let projection = build_with_obsidian_extensions(
            source,
            RevealPolicy::ConcealInactive,
            &RevealContext::new().with_caret(TextSize::ZERO),
        );

        let widget = projection
            .widgets()
            .iter()
            .find(|widget| widget.kind() == WidgetKind::CustomEmbed)
            .expect("custom embed widget");
        let embed = widget.custom_embed().expect("embed payload");

        assert_eq!(embed.target(), "diagram.svg#Overview");
        assert_eq!(embed.path(), "diagram.svg");
        assert_eq!(embed.fragment(), Some("Overview"));
        assert_eq!(embed.display(), Some("Architecture"));
        assert_eq!(
            &source[widget.source_range().as_usize_range()],
            "![[diagram.svg#Overview|Architecture]]"
        );
        assert!(widget.projected_range().is_empty());
        assert!(!projection.text().contains("diagram.svg"));
    }

    #[test]
    fn inline_obsidian_embed_remains_source_visible_without_inline_width_reservation() {
        let source = "before ![[diagram.svg|Architecture]] after";
        let projection = build_with_obsidian_extensions(
            source,
            RevealPolicy::ConcealInactive,
            &RevealContext::new().with_caret(TextSize::ZERO),
        );

        assert_eq!(projection.text(), source);
        assert!(
            projection
                .widgets()
                .iter()
                .all(|widget| widget.kind() != WidgetKind::CustomEmbed)
        );
    }

    #[test]
    fn custom_embed_source_reveals_when_caret_enters_embed_range() {
        let source = "prefix ![[Note#Heading]] suffix";
        let marker = source.find("Note").unwrap();
        let projection = build_with_obsidian_extensions(
            source,
            RevealPolicy::ConcealInactive,
            &RevealContext::new().with_caret(TextSize::try_from_usize(marker).unwrap()),
        );

        assert_eq!(projection.text(), source);
        assert!(
            projection
                .widgets()
                .iter()
                .all(|widget| widget.kind() != WidgetKind::CustomEmbed)
        );
    }

    #[test]
    fn inactive_horizontal_rule_becomes_projected_widget_without_removing_line_break() {
        let source = "above\n\n---\n\nbelow\n";
        let projection = build(
            source,
            RevealPolicy::ConcealInactive,
            &RevealContext::new().with_caret(TextSize::ZERO),
        );

        assert!(!projection.text().contains("---"));
        assert_eq!(
            projection.text().matches('\n').count(),
            source.matches('\n').count()
        );
        assert_eq!(projection.widgets().len(), 1);
        let widget = &projection.widgets()[0];
        assert_eq!(widget.kind(), WidgetKind::HorizontalRule);
        assert!(widget.projected_range().is_empty());
    }

    #[test]
    fn horizontal_rule_reveals_source_when_caret_enters_widget_range() {
        let source = "above\n\n---\n\nbelow\n";
        let marker = source.find("---").unwrap();
        let projection = build(
            source,
            RevealPolicy::ConcealInactive,
            &RevealContext::new().with_caret(TextSize::try_from_usize(marker + 1).unwrap()),
        );

        assert!(projection.text().contains("---"));
        assert!(projection.widgets().is_empty());
    }

    #[test]
    fn inactive_task_markers_become_checkbox_widgets_with_toggle_actions() {
        let source = "- [ ] todo\n- [x] done\n";
        let projection = build(
            source,
            RevealPolicy::ConcealInactive,
            &RevealContext::new().with_caret(TextSize::try_from_usize(source.len()).unwrap()),
        );

        assert_eq!(projection.widgets().len(), 2);
        assert_eq!(projection.widgets()[0].kind(), WidgetKind::TaskCheckbox);
        assert_eq!(projection.widgets()[1].kind(), WidgetKind::TaskCheckbox);
        assert!(projection.widgets().iter().all(|widget| {
            widget.projected_range().is_empty()
                && matches!(
                    &source[widget.source_range().as_usize_range()],
                    "[ ]" | "[x]"
                )
        }));

        assert_eq!(projection.widgets()[0].task_checked(), Some(false));
        assert_eq!(projection.widgets()[1].task_checked(), Some(true));
        assert_eq!(
            projection.widgets()[0].primary_action(),
            Some(WidgetAction::SetTaskChecked {
                marker_range: projection.widgets()[0].source_range(),
                checked: true,
            })
        );
        assert_eq!(
            projection.widgets()[0]
                .primary_action()
                .unwrap()
                .replacement_text(),
            "[x]"
        );
        assert_eq!(
            projection.widgets()[1]
                .primary_action()
                .unwrap()
                .replacement_text(),
            "[ ]"
        );
    }

    #[test]
    fn task_marker_source_is_revealed_when_caret_enters_it() {
        let source = "- [ ] todo\n- [x] done\n";
        let marker = source.find("[ ]").unwrap();
        let projection = build(
            source,
            RevealPolicy::ConcealInactive,
            &RevealContext::new().with_caret(TextSize::try_from_usize(marker + 1).unwrap()),
        );

        assert!(projection.text().contains("[ ]"));
        assert_eq!(
            projection
                .widgets()
                .iter()
                .filter(|widget| widget.kind() == WidgetKind::TaskCheckbox)
                .count(),
            1
        );
        assert_eq!(
            projection
                .widgets()
                .iter()
                .find(|widget| widget.kind() == WidgetKind::TaskCheckbox)
                .unwrap()
                .kind(),
            WidgetKind::TaskCheckbox
        );
    }

    #[test]
    fn standalone_image_becomes_projected_widget_with_link_metadata() {
        let source = "before\n\n![blue square](fixtures/phase-06-image.png \"fixture\")\n\nafter\n";
        let projection = build(
            source,
            RevealPolicy::ConcealInactive,
            &RevealContext::new().with_caret(TextSize::ZERO),
        );

        let image = projection
            .widgets()
            .iter()
            .find(|widget| widget.kind() == WidgetKind::Image)
            .expect("standalone image widget");
        assert!(image.projected_range().is_empty());
        assert!(!projection.text().contains("![blue square]"));

        let data = image.image().expect("image payload");
        assert_eq!(data.destination(), "fixtures/phase-06-image.png");
        assert_eq!(data.title(), "fixture");
        assert_eq!(data.alt(), "blue square");
    }

    #[test]
    fn image_source_reveals_when_caret_enters_image_range() {
        let source = "![alt](image.png)\n";
        let marker = source.find("image.png").unwrap();
        let projection = build(
            source,
            RevealPolicy::ConcealInactive,
            &RevealContext::new().with_caret(TextSize::try_from_usize(marker).unwrap()),
        );

        assert_eq!(projection.text(), source);
        assert!(
            projection
                .widgets()
                .iter()
                .all(|widget| widget.kind() != WidgetKind::Image)
        );
    }

    #[test]
    fn inline_image_remains_source_visible_until_inline_reservation_exists() {
        let source = "prefix ![alt](image.png) suffix";
        let projection = build(source, RevealPolicy::ConcealInactive, &RevealContext::new());

        assert_eq!(projection.text(), source);
        assert!(
            projection
                .widgets()
                .iter()
                .all(|widget| widget.kind() != WidgetKind::Image)
        );
    }

    #[test]
    fn inactive_table_becomes_block_widget_with_alignment_and_cell_data() {
        let source = concat!(
            "before\n\n",
            "| Name | Score |\n",
            "| :--- | ---: |\n",
            "| Ada | 42 |\n",
            "| Bob | 7 |\n",
            "\nafter\n",
        );
        let projection = build_with_dialect(
            source,
            MarkdownDialect::obsidian(),
            RevealPolicy::ConcealInactive,
            &RevealContext::new().with_caret(TextSize::ZERO),
        );

        let widget = projection
            .widgets()
            .iter()
            .find(|widget| widget.kind() == WidgetKind::Table)
            .expect("table widget");
        assert!(widget.projected_range().is_empty());
        assert!(!projection.text().contains("| Name | Score |"));

        let table = widget.table().expect("table payload");
        assert_eq!(
            table.alignments(),
            &[
                mdedit_markdown::SyntaxTableAlignment::Left,
                mdedit_markdown::SyntaxTableAlignment::Right,
            ]
        );
        assert_eq!(table.header(), &["Name", "Score"]);
        assert_eq!(table.rows(), &[vec!["Ada", "42"], vec!["Bob", "7"]]);
    }

    #[test]
    fn table_payload_uses_visible_cell_text_without_inline_markdown_markers() {
        let source = concat!(
            "| Name | Detail |\n",
            "| --- | --- |\n",
            "| **Ada** | [site](https://example.com) and `code` |\n",
        );
        let projection = build_with_dialect(
            source,
            MarkdownDialect::obsidian(),
            RevealPolicy::ConcealInactive,
            &RevealContext::new(),
        );

        let table = projection
            .widgets()
            .iter()
            .find_map(ProjectedWidget::table)
            .expect("table payload");

        assert_eq!(table.header(), &["Name", "Detail"]);
        assert_eq!(table.rows(), &[vec!["Ada", "site and code"]]);
    }

    #[test]
    fn table_source_reveals_when_caret_enters_table_range() {
        let source = concat!(
            "before\n\n",
            "| Name | Score |\n",
            "| --- | ---: |\n",
            "| Ada | 42 |\n",
            "\nafter\n",
        );
        let marker = source.find("Ada").unwrap();
        let projection = build_with_dialect(
            source,
            MarkdownDialect::obsidian(),
            RevealPolicy::ConcealInactive,
            &RevealContext::new().with_caret(TextSize::try_from_usize(marker).unwrap()),
        );

        assert_eq!(projection.text(), source);
        assert!(
            projection
                .widgets()
                .iter()
                .all(|widget| widget.kind() != WidgetKind::Table)
        );
    }

    #[test]
    fn inactive_display_math_becomes_block_widget_with_tex_payload() {
        let source = concat!(
            "before\n\n",
            "$",
            "$",
            "\\frac{a}{b} + \\sqrt{x}",
            "$",
            "$",
            "\n\nafter\n"
        );
        let projection = build_with_dialect(
            source,
            MarkdownDialect::obsidian(),
            RevealPolicy::ConcealInactive,
            &RevealContext::new().with_caret(TextSize::ZERO),
        );

        let widget = projection
            .widgets()
            .iter()
            .find(|widget| widget.kind() == WidgetKind::DisplayMath)
            .expect("display math widget");

        assert!(widget.projected_range().is_empty());
        assert_eq!(
            widget.display_math().expect("math payload").tex(),
            "\\frac{a}{b} + \\sqrt{x}"
        );
        assert!(!projection.text().contains("$"));
    }

    #[test]
    fn display_math_source_reveals_when_caret_enters_range() {
        let source = concat!("$", "$", "x^2 + y^2", "$", "$", "\n");
        let marker = source.find("x^2").unwrap();
        let projection = build_with_dialect(
            source,
            MarkdownDialect::obsidian(),
            RevealPolicy::ConcealInactive,
            &RevealContext::new().with_caret(TextSize::try_from_usize(marker).unwrap()),
        );

        assert_eq!(projection.text(), source);
        assert!(
            projection
                .widgets()
                .iter()
                .all(|widget| widget.kind() != WidgetKind::DisplayMath)
        );
    }

    #[test]
    fn inline_math_stays_source_visible_until_inline_width_is_reserved() {
        let source = "prefix $x^2 + y^2$ suffix";
        let projection = build_with_dialect(
            source,
            MarkdownDialect::obsidian(),
            RevealPolicy::ConcealInactive,
            &RevealContext::new(),
        );

        assert_eq!(projection.text(), source);
        assert!(
            projection
                .widgets()
                .iter()
                .all(|widget| widget.kind() != WidgetKind::DisplayMath)
        );
    }

    #[test]
    fn quoted_fenced_code_preserves_literal_quote_characters() {
        let source = "> ```\n> > literal\n> >> more\n> ```\n";
        let projection = build(source, RevealPolicy::ConcealInactive, &RevealContext::new());
        assert_eq!(projection.text(), "```\n> literal\n>> more\n```\n");

        let nested = "> > ```\r\n> > > literal\r\n> > ```\r\n";
        let projection = build(nested, RevealPolicy::ConcealInactive, &RevealContext::new());
        assert_eq!(projection.text(), "```\r\n> literal\r\n```\r\n");
    }

    #[test]
    fn unsupported_wikilinks_stay_source_visible_next_to_supported_markup() {
        let source = "[[Note]] and **bold** and [[Note|Alias]]";
        let document = Document::new(source).unwrap();
        let snapshot = document.snapshot();
        let syntax = PulldownCmarkParser.parse(&snapshot, &MarkdownDialect::obsidian());
        let blocks = BlockCache::new().reconcile(&snapshot, &syntax).unwrap();
        let delimiters = DelimiterResolver.resolve(&snapshot, &syntax).unwrap();
        let projection = Projection::build(
            &snapshot,
            &syntax,
            &blocks,
            &delimiters,
            RevealPolicy::ConcealInactive,
            &RevealContext::new(),
        )
        .unwrap();
        assert_eq!(projection.text(), "[[Note]] and bold and [[Note|Alias]]");
    }

    #[test]
    fn source_visible_projection_is_identity_and_keeps_semantic_styles() {
        let source = "**bold**";
        let projection = build(source, RevealPolicy::SourceVisible, &RevealContext::new());

        assert_eq!(projection.text(), source);
        assert_eq!(projection.status(), ProjectionStatus::Projected);
        assert!(projection.concealed_spans().is_empty());
        assert_eq!(
            projection.map().source_to_projected(TextSize::new(4)),
            Some(ProjectedSize::new(4))
        );
        assert!(projection.styles().iter().any(|style| {
            style.kind() == StyleKind::Strong
                && style.source_range().as_usize_range() == (0..8)
                && style.projected_range().as_usize_range() == (0..8)
        }));
    }

    #[test]
    fn inactive_strong_markers_are_concealed_with_bidirectional_mapping() {
        let projection = build(
            "**bold**",
            RevealPolicy::ConcealInactive,
            &RevealContext::new(),
        );

        assert_eq!(projection.text(), "bold");
        assert_eq!(projection.map().projected_len(), ProjectedSize::new(4));
        assert_eq!(
            projection.map().source_to_projected(TextSize::ZERO),
            Some(ProjectedSize::ZERO)
        );
        assert_eq!(
            projection.map().source_to_projected(TextSize::new(2)),
            Some(ProjectedSize::ZERO)
        );
        assert_eq!(
            projection.map().source_to_projected(TextSize::new(6)),
            Some(ProjectedSize::new(4))
        );
        assert_eq!(
            projection.map().source_to_projected(TextSize::new(8)),
            Some(ProjectedSize::new(4))
        );
        assert_eq!(
            projection
                .map()
                .projected_to_source(ProjectedSize::ZERO, ProjectionBias::Before),
            Some(TextSize::ZERO)
        );
        assert_eq!(
            projection
                .map()
                .projected_to_source(ProjectedSize::ZERO, ProjectionBias::After),
            Some(TextSize::new(2))
        );
        assert_eq!(
            projection
                .map()
                .projected_to_source(ProjectedSize::new(4), ProjectionBias::Before),
            Some(TextSize::new(6))
        );
        assert_eq!(
            projection
                .map()
                .projected_to_source(ProjectedSize::new(4), ProjectionBias::After),
            Some(TextSize::new(8))
        );
        assert!(projection.styles().iter().any(|style| {
            style.kind() == StyleKind::Strong && style.projected_range().as_usize_range() == (0..4)
        }));
    }

    #[test]
    fn caret_inside_construct_reveals_the_whole_group() {
        let context = RevealContext::new().with_caret(TextSize::new(4));
        let projection = build("**bold**", RevealPolicy::ConcealInactive, &context);

        assert_eq!(projection.text(), "**bold**");
        assert!(projection.concealed_spans().is_empty());
        assert_eq!(projection.reveal_groups().len(), 1);
        assert!(projection.reveal_groups()[0].revealed());
    }

    #[test]
    fn selection_and_composition_force_reveal() {
        let selection = TextRange::new(TextSize::new(3), TextSize::new(5)).unwrap();
        let selected = build(
            "a *word* z",
            RevealPolicy::ConcealInactive,
            &RevealContext::new().with_selection(selection),
        );
        assert_eq!(selected.text(), "a *word* z");

        let composition = TextRange::new(TextSize::new(3), TextSize::new(3)).unwrap();
        let composing = build(
            "a *word* z",
            RevealPolicy::ConcealInactive,
            &RevealContext::new().with_composition(composition),
        );
        assert_eq!(composing.text(), "a *word* z");
    }

    #[test]
    fn nested_caret_reveals_only_the_most_specific_construct() {
        let context = RevealContext::new().with_caret(TextSize::new(11));
        let projection = build(
            "**outer *inner* tail**",
            RevealPolicy::ConcealInactive,
            &context,
        );

        assert_eq!(projection.text(), "outer *inner* tail");
        assert!(
            projection
                .reveal_groups()
                .iter()
                .any(|group| group.owner() == SyntaxKind::Emphasis && group.revealed())
        );
        assert!(
            projection
                .reveal_groups()
                .iter()
                .any(|group| group.owner() == SyntaxKind::Strong && !group.revealed())
        );
    }

    #[test]
    fn outer_only_caret_does_not_reveal_nested_child() {
        let context = RevealContext::new().with_caret(TextSize::new(4));
        let projection = build(
            "**outer *inner* tail**",
            RevealPolicy::ConcealInactive,
            &context,
        );

        assert_eq!(projection.text(), "**outer inner tail**");
        assert!(
            projection
                .reveal_groups()
                .iter()
                .any(|group| group.owner() == SyntaxKind::Strong && group.revealed())
        );
        assert!(
            projection
                .reveal_groups()
                .iter()
                .any(|group| group.owner() == SyntaxKind::Emphasis && !group.revealed())
        );
    }

    #[test]
    fn compact_combined_delimiters_reveal_only_the_innermost_construct() {
        let context = RevealContext::new().with_caret(TextSize::new(3));
        let projection = build("***x***", RevealPolicy::ConcealInactive, &context);

        assert_eq!(projection.text(), "**x**");
        let strong = projection
            .reveal_groups()
            .iter()
            .find(|group| group.owner() == SyntaxKind::Strong)
            .unwrap();
        let emphasis = projection
            .reveal_groups()
            .iter()
            .find(|group| group.owner() == SyntaxKind::Emphasis)
            .unwrap();
        assert!(strong.revealed());
        assert!(!emphasis.revealed());
    }

    #[test]
    fn caret_on_outer_compact_delimiter_reveals_only_the_outer_construct() {
        let context = RevealContext::new().with_caret(TextSize::ZERO);
        let projection = build("***x***", RevealPolicy::ConcealInactive, &context);

        assert_eq!(projection.text(), "*x*");
        let strong = projection
            .reveal_groups()
            .iter()
            .find(|group| group.owner() == SyntaxKind::Strong)
            .unwrap();
        let emphasis = projection
            .reveal_groups()
            .iter()
            .find(|group| group.owner() == SyntaxKind::Emphasis)
            .unwrap();
        assert!(!strong.revealed());
        assert!(emphasis.revealed());
    }

    #[test]
    fn selection_ending_at_adjacent_construct_does_not_reveal_it() {
        let selection = TextRange::new(TextSize::new(1), TextSize::new(6)).unwrap();
        let projection = build(
            "*one* **two**",
            RevealPolicy::ConcealInactive,
            &RevealContext::new().with_selection(selection),
        );

        assert_eq!(projection.text(), "*one* two");
        let strong = projection
            .reveal_groups()
            .iter()
            .find(|group| group.owner() == SyntaxKind::Strong)
            .unwrap();
        assert!(!strong.revealed());
    }

    #[test]
    fn selection_fully_inside_nested_child_shadows_parent_reveal() {
        let selection = TextRange::new(TextSize::new(10), TextSize::new(13)).unwrap();
        let projection = build(
            "**outer *inner* tail**",
            RevealPolicy::ConcealInactive,
            &RevealContext::new().with_selection(selection),
        );

        assert_eq!(projection.text(), "outer *inner* tail");
    }

    #[test]
    fn selection_crossing_child_boundary_reveals_parent_and_child() {
        let selection = TextRange::new(TextSize::new(6), TextSize::new(18)).unwrap();
        let projection = build(
            "**outer *inner* tail**",
            RevealPolicy::ConcealInactive,
            &RevealContext::new().with_selection(selection),
        );

        assert_eq!(projection.text(), "**outer *inner* tail**");
    }

    #[test]
    fn zero_length_composition_uses_point_specificity() {
        let composition = TextRange::new(TextSize::new(11), TextSize::new(11)).unwrap();
        let projection = build(
            "**outer *inner* tail**",
            RevealPolicy::ConcealInactive,
            &RevealContext::new().with_composition(composition),
        );

        assert_eq!(projection.text(), "outer *inner* tail");
    }

    #[test]
    fn nested_inactive_delimiters_collapse_to_one_mapping_boundary() {
        let projection = build(
            "***x***",
            RevealPolicy::ConcealInactive,
            &RevealContext::new(),
        );

        assert_eq!(projection.text(), "x");
        assert_eq!(
            projection.map().concealed_ranges(),
            &[
                TextRange::new(TextSize::ZERO, TextSize::new(3)).unwrap(),
                TextRange::new(TextSize::new(4), TextSize::new(7)).unwrap(),
            ]
        );
        assert_eq!(
            projection
                .map()
                .projected_to_source(ProjectedSize::ZERO, ProjectionBias::After),
            Some(TextSize::new(3))
        );
    }

    #[test]
    fn structural_projection_collapses_heading_marker_and_separator_separately() {
        let projection = build(
            "# Heading\n",
            RevealPolicy::ConcealInactive,
            &RevealContext::new(),
        );

        assert_eq!(projection.text(), "Heading\n");
        assert_eq!(projection.concealed_spans().len(), 1);
        assert_eq!(
            projection.concealed_spans()[0].kind(),
            DelimiterKind::HeadingPrefix
        );
        assert_eq!(projection.structural_padding_spans().len(), 1);
        assert_eq!(
            projection.structural_padding_spans()[0].kind(),
            StructuralPaddingKind::HeadingSeparator
        );
        assert_eq!(
            projection
                .map()
                .projected_to_source(ProjectedSize::ZERO, ProjectionBias::After),
            Some(TextSize::new(2))
        );
    }

    #[test]
    fn heading_indent_and_closing_marker_padding_collapse_without_joining_syntax_ownership() {
        let projection = build(
            "  ###   Heading   ###\n",
            RevealPolicy::ConcealInactive,
            &RevealContext::new(),
        );

        assert_eq!(projection.text(), "Heading\n");
        assert!(
            projection
                .structural_padding_spans()
                .iter()
                .any(|span| span.kind() == StructuralPaddingKind::HeadingIndent)
        );
        assert!(
            projection
                .structural_padding_spans()
                .iter()
                .any(|span| span.kind() == StructuralPaddingKind::HeadingSeparator)
        );
        assert!(
            projection
                .structural_padding_spans()
                .iter()
                .any(|span| span.kind() == StructuralPaddingKind::HeadingClosingSeparator)
        );
    }

    #[test]
    fn block_quote_and_list_separators_collapse_but_reveal_with_their_owner() {
        let quote = build(
            "> one\n> > two\n",
            RevealPolicy::ConcealInactive,
            &RevealContext::new(),
        );
        assert_eq!(quote.text(), "one\ntwo\n");
        assert!(
            quote
                .structural_padding_spans()
                .iter()
                .all(|span| span.kind() == StructuralPaddingKind::BlockQuoteSeparator)
        );

        let list = build(
            "-   one\n10. two\n",
            RevealPolicy::ConcealInactive,
            &RevealContext::new(),
        );
        assert_eq!(list.text(), "one\ntwo\n");

        let revealed = build(
            "-   one\n",
            RevealPolicy::ConcealInactive,
            &RevealContext::new().with_caret(TextSize::new(5)),
        );
        assert_eq!(revealed.text(), "-   one\n");
        assert!(revealed.structural_padding_spans().is_empty());
    }

    #[test]
    fn list_padding_preserves_code_indentation_when_more_than_four_spaces_follow_marker() {
        let projection = build(
            "-     code\n",
            RevealPolicy::ConcealInactive,
            &RevealContext::new(),
        );

        assert_eq!(projection.text(), "    code\n");
        assert_eq!(
            projection.structural_padding_spans()[0]
                .source_range()
                .len(),
            TextSize::new(1)
        );
    }

    #[test]
    fn setext_marker_line_collapses_without_leaving_a_blank_projection_line() {
        let projection = build(
            "Heading\n  ===  \nNext\n",
            RevealPolicy::ConcealInactive,
            &RevealContext::new(),
        );

        assert_eq!(projection.text(), "Heading\nNext\n");
        assert!(
            projection
                .structural_padding_spans()
                .iter()
                .any(|span| span.kind() == StructuralPaddingKind::SetextIndent)
        );
        assert!(
            projection
                .structural_padding_spans()
                .iter()
                .any(|span| span.kind() == StructuralPaddingKind::SetextLineEnding)
        );
    }

    #[test]
    fn structural_padding_mapping_stays_on_utf8_boundaries() {
        let projection = build(
            "# 한글\n",
            RevealPolicy::ConcealInactive,
            &RevealContext::new(),
        );

        assert_eq!(projection.text(), "한글\n");
        assert_eq!(
            projection.map().source_to_projected(TextSize::new(2)),
            Some(ProjectedSize::ZERO)
        );
        assert_eq!(
            projection
                .map()
                .projected_to_source(ProjectedSize::ZERO, ProjectionBias::After),
            Some(TextSize::new(2))
        );
    }

    #[test]
    fn projected_blocks_preserve_stable_block_ids() {
        let projection = build(
            "# A\n\n**B**\n",
            RevealPolicy::ConcealInactive,
            &RevealContext::new(),
        );

        assert_eq!(projection.blocks().len(), 2);
        assert_ne!(projection.blocks()[0].id(), projection.blocks()[1].id());
        assert_eq!(
            projection.blocks()[0].projected_range().start(),
            ProjectedSize::ZERO
        );
        assert!(projection.blocks()[1].projected_range().start() > ProjectedSize::ZERO);
    }

    #[test]
    fn heading_stays_concealed_when_caret_is_on_next_line() {
        let source = "# 개요\n\n본문";
        let end_of_heading = "# 개요".len();
        let start_of_next_line = "# 개요\n".len();

        // Caret at end of heading line (before `\n`) still reveals `# `
        let on_heading = build(
            source,
            RevealPolicy::ConcealInactive,
            &RevealContext::new().with_caret(TextSize::try_from_usize(end_of_heading).unwrap()),
        );
        assert_eq!(on_heading.text(), "# 개요\n\n본문");

        // Caret at column 0 of the line right below `# 개요\n` must NOT reveal `# `
        let below_heading = build(
            source,
            RevealPolicy::ConcealInactive,
            &RevealContext::new().with_caret(TextSize::try_from_usize(start_of_next_line).unwrap()),
        );
        assert_eq!(below_heading.text(), "개요\n\n본문");

        // Adjacent headings: caret at column 0 of line 2 reveals only line 2
        let adjacent = "# 개요\n## 가나\n";
        let line2_start = "# 개요\n".len();
        let proj_adj = build(
            adjacent,
            RevealPolicy::ConcealInactive,
            &RevealContext::new().with_caret(TextSize::try_from_usize(line2_start).unwrap()),
        );
        assert_eq!(proj_adj.text(), "개요\n## 가나\n");

        // CRLF line ending behaves identically
        let crlf = "# 개요\r\n본문";
        let crlf_next = "# 개요\r\n".len();
        let proj_crlf = build(
            crlf,
            RevealPolicy::ConcealInactive,
            &RevealContext::new().with_caret(TextSize::try_from_usize(crlf_next).unwrap()),
        );
        assert_eq!(proj_crlf.text(), "개요\r\n본문");
    }

    #[test]
    fn callout_and_blockquote_stay_concealed_on_following_line() {
        let callout = "> [!note] Title\n> Body\n\nAfter";
        let after_callout = "> [!note] Title\n> Body\n".len();
        let proj = build_with_obsidian_extensions(
            callout,
            RevealPolicy::ConcealInactive,
            &RevealContext::new().with_caret(TextSize::try_from_usize(after_callout).unwrap()),
        );
        assert!(
            proj.widgets()
                .iter()
                .any(|w| w.kind() == WidgetKind::Callout),
            "callout should remain rendered when caret is on the line below it"
        );
    }
}
