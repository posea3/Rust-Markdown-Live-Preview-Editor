use crate::anchor_layout::Policy;
use crate::first_refresh::Policy as SourcePolicy;
use crate::refresh_reuse::Policy as RefreshPolicy;
use std::{ops::Range, sync::Arc};

use mdedit_core::{Affinity, Anchor, Revision, SelectionSet, TextRange};
use mdedit_input::EditorSession;
use mdedit_live::{
    CaretDirection, HitBias, ProjectedCaretStops, ProjectedSelectionEndpoint, ProjectedSize,
    ProjectedWidget, Projection, ReflowAnchor, RevealContext, WidgetKind,
};
use mdedit_markdown::{
    BlockCache, BlockSnapshot, DelimiterSnapshot, ExtensionSet, ExtensionSnapshot, MarkdownDialect,
    ParseStatus, ParsedSource,
};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct WidgetBlockReservation {
    source_range: TextRange,
    extra_lines: u16,
}

impl WidgetBlockReservation {
    #[must_use]
    pub const fn new(source_range: TextRange, extra_lines: u16) -> Self {
        Self {
            source_range,
            extra_lines,
        }
    }
}

pub struct LivePreviewState {
    block_cache: BlockCache,
    frame: Option<LivePreviewFrame>,
    reservations: Vec<WidgetBlockReservation>,
    reservation_key: Arc<()>,
    policy: Policy,
    refresh_policy: RefreshPolicy,
    source_policy: SourcePolicy,
    source: Option<PreparedSource>,
}

/// One post-timing known-source frame. Its baseline overlay remains alive for
/// both the display proof and all reference widget offsets.
#[cfg(feature = "native-host-profiling")]
pub(crate) struct NativeReferenceFrame {
    frame: LivePreviewFrame,
}

#[cfg(feature = "native-host-profiling")]
impl NativeReferenceFrame {
    pub(crate) fn display_text(&self) -> &str {
        self.frame.display_text()
    }

    pub(crate) fn widgets(&self) -> &[ProjectedWidget] {
        self.frame.projection.widgets()
    }

    pub(crate) fn source_anchor_to_display(&self, anchor: Anchor) -> Option<usize> {
        self.frame
            .source_anchor_to_display_with_policy(anchor, Policy::baseline())
    }
}

impl Default for LivePreviewState {
    fn default() -> Self {
        Self::new()
    }
}

impl LivePreviewState {
    #[cfg(feature = "native-host-profiling")]
    pub(crate) fn native_reservations_digest(&self) -> u64 {
        self.reservations
            .iter()
            .flat_map(|r| {
                r.source_range
                    .start()
                    .get()
                    .to_le_bytes()
                    .into_iter()
                    .chain(r.source_range.end().get().to_le_bytes())
                    .chain(r.extra_lines.to_le_bytes())
            })
            .fold(0xcbf2_9ce4_8422_2325, |h, b| {
                (h ^ u64::from(b)).wrapping_mul(0x100_0000_01b3)
            })
    }
    /// Fresh known-source reference: never consumes the observed display/cache.
    /// Shares production projection rules and observed widget reservations.
    #[cfg(feature = "native-host-profiling")]
    pub(crate) fn native_reference_frame(
        &self,
        session: &EditorSession,
    ) -> Result<NativeReferenceFrame, String> {
        LivePreviewFrame::build(
            session,
            &mut BlockCache::new(),
            &self.reservations,
            self.reservation_key.clone(),
            Policy::baseline(),
        )
        .map(|frame| NativeReferenceFrame { frame })
    }
    #[cfg(feature = "native-host-profiling")]
    pub(crate) fn native_projection_current(&self, session: &EditorSession) -> bool {
        self.frame.as_ref().is_some_and(|frame| {
            frame.matches_with_policy(
                session,
                &self.reservations,
                &self.reservation_key,
                Policy::baseline(),
            ) && matches!(
                frame.projection.status(),
                mdedit_live::ProjectionStatus::Projected
            )
        })
    }
    #[must_use]
    pub fn new() -> Self {
        Self::with_policy(Policy::current())
    }
    pub(crate) fn with_policy(policy: Policy) -> Self {
        Self::with_policies(policy, RefreshPolicy::current())
    }
    pub(crate) fn with_policies(policy: Policy, refresh_policy: RefreshPolicy) -> Self {
        Self::with_source_policy(policy, refresh_policy, SourcePolicy::current())
    }
    pub(crate) fn with_source_policy(
        policy: Policy,
        refresh_policy: RefreshPolicy,
        source_policy: SourcePolicy,
    ) -> Self {
        Self {
            block_cache: BlockCache::new(),
            frame: None,
            reservations: Vec::new(),
            reservation_key: Arc::new(()),
            policy,
            refresh_policy,
            source_policy,
            source: None,
        }
    }
    pub(crate) fn policy(&self) -> Policy {
        self.policy
    }

    pub(crate) fn has_prior_revision_reservations(&self, session: &EditorSession) -> bool {
        !self.reservations.is_empty()
            && self
                .frame
                .as_ref()
                .is_some_and(|frame| frame.revision != session.document().revision())
    }

    pub fn set_widget_reservations(
        &mut self,
        mut reservations: Vec<WidgetBlockReservation>,
    ) -> bool {
        reservations.retain(|reservation| reservation.extra_lines > 0);
        reservations.sort_by_key(|reservation| {
            (
                reservation.source_range.start().get(),
                reservation.source_range.end().get(),
                reservation.extra_lines,
            )
        });
        reservations.dedup();

        if self.reservations == reservations {
            return false;
        }

        self.reservation_key = self
            .frame
            .as_ref()
            .filter(|frame| frame.reservations == reservations)
            .map_or_else(|| Arc::new(()), |frame| frame.reservation_key.clone());
        self.reservations = reservations;
        true
    }

    pub fn refresh(&mut self, session: &EditorSession) -> Result<LivePreviewRefresh, String> {
        let result = self.refresh_inner(session);
        if result.is_err() {
            // Every failing branch invalidates both certificates, including
            // in-place composition reconstruction and reservation overlays.
            self.frame = None;
            self.source = None;
        }
        result
    }

    fn refresh_inner(&mut self, session: &EditorSession) -> Result<LivePreviewRefresh, String> {
        if self
            .frame
            .as_ref()
            .is_some_and(|frame| frame.matches(session, &self.reservations, &self.reservation_key))
        {
            return host_work!(RefreshUnchanged, 0, Ok(LivePreviewRefresh::unchanged()));
        }

        if session.composition().is_some()
            && let Some(frame) = self.frame.as_mut()
            && frame.can_reuse_projection_for_composition(
                session,
                &self.reservations,
                &self.reservation_key,
            )
        {
            return host_work!(CompositionReuse, 0, {
                if let Err(error) = frame.update_composition_overlay(session) {
                    // Reconstruction can replace the display before failing.
                    // Its previous composition key must not certify that partial
                    // display as current if the user returns to the old preedit.
                    self.frame = None;
                    return Err(error);
                }
                Ok(LivePreviewRefresh {
                    changed: true,
                    reflow: None,
                })
            });
        }

        #[cfg(not(feature = "edit-cost-profiling"))]
        if !self.source_policy.is_baseline()
            && !self.refresh_policy.is_baseline()
            && !self.policy.is_baseline()
            && session.composition().is_none()
            && let Some(source) = &self.source
            && let Some(frame) = self.frame.as_mut()
            && frame.revision == session.document().revision()
            && frame.composition.is_none()
            && frame.reservations_match(&self.reservations, &self.reservation_key, self.policy)
            && let [old] = frame.selections.ranges()
            && let [new] = session.selections().ranges()
            && old.is_caret()
            && new.is_caret()
        {
            let data = source.data();
            if !data.parsed.document().matches_document(session.document()) {
                // A different document can have the same revision and length.
                // Do not let the existing prepared-source path reuse it either.
                self.source = None;
                self.frame = None;
            } else if data
                .parsed
                .delimiters()
                .is_some_and(|d| std::ptr::eq(d, data.delimiters()))
                && frame.projection_cache.retarget_plain_caret(
                    &data.parsed,
                    &frame.projection,
                    &data.scanners,
                    old.head.offset,
                    new.head.offset,
                )
            {
                let reflow = frame.reflow_to(frame, new.head);
                frame.selections = session.selections().clone();
                return Ok(LivePreviewRefresh {
                    changed: true,
                    reflow,
                });
            }
        }

        let reservation_only = self.frame.as_ref().is_some_and(|frame| {
            frame.reservation_only(session, &self.reservations, &self.reservation_key)
        });
        if reservation_only && !self.refresh_policy.is_baseline() {
            return host_work!(ReservationReuse, 0, {
                // Taking ownership keeps any partially reconstructed display
                // inaccessible if rebuilding the overlay returns an error.
                let previous = self.frame.take().expect("eligible reservation frame");
                let (next, reflow) = previous.with_reservations(
                    session,
                    self.reservations.clone(),
                    self.reservation_key.clone(),
                )?;
                self.frame = Some(next);
                Ok(LivePreviewRefresh {
                    changed: true,
                    reflow,
                })
            });
        }
        #[cfg(feature = "native-host-profiling")]
        let mut _refresh_work = crate::native_profile::WorkScope::new(
            if reservation_only {
                crate::native_profile::WorkKind::ReservationRebuild
            } else {
                crate::native_profile::WorkKind::RefreshBuild
            },
            0,
        );
        let next = match if self.source_policy.is_baseline() {
            LivePreviewFrame::build(
                session,
                &mut self.block_cache,
                &self.reservations,
                self.reservation_key.clone(),
                self.policy,
            )
        } else {
            let _bytes = u64::from(
                session
                    .document()
                    .len()
                    .map_err(|error| error.to_string())?
                    .get(),
            );
            let mut previous = None;
            let cached = host_work!(SourceCheck, _bytes, {
                match self.source.take() {
                    Some(source) if source.matches(session) => {
                        host_work!(SourceReuse, _bytes, Some(source))
                    }
                    stale => {
                        previous = stale.map(PreparedSource::into_parsed);
                        None
                    }
                }
            });
            #[cfg(feature = "native-host-profiling")]
            if cached.is_some() {
                _refresh_work
                    .reclassify_refresh(crate::native_profile::WorkKind::RefreshProjection);
            }
            let mut source = match cached {
                Some(source) => source,
                None => PreparedSource::build_after(
                    session,
                    &mut self.block_cache,
                    previous,
                    self.frame.as_ref(),
                )?,
            };
            let next = LivePreviewFrame::from_source_after(
                session,
                &source,
                &self.reservations,
                self.reservation_key.clone(),
                self.policy,
                self.frame.as_ref(),
            )?;
            if matches!(
                next.projection.status(),
                mdedit_live::ProjectionStatus::Projected
            ) {
                source.release_shared_text();
                self.source = Some(source);
            }
            Ok(next)
        } {
            Ok(frame) => frame,
            Err(error) => {
                self.frame = None;
                return Err(error);
            }
        };
        let reflow = self
            .frame
            .as_ref()
            .and_then(|previous| previous.reflow_to(&next, session.selections().primary().head));
        self.frame = Some(next);
        Ok(LivePreviewRefresh {
            changed: true,
            reflow,
        })
    }

    #[must_use]
    pub fn display_text(&self) -> Option<&str> {
        self.frame.as_ref().map(LivePreviewFrame::display_text)
    }

    #[must_use]
    pub fn preedit_range(&self) -> Option<Range<usize>> {
        self.frame
            .as_ref()
            .and_then(LivePreviewFrame::preedit_range)
    }

    #[must_use]
    pub fn display_caret_offset(&self, session: &EditorSession) -> Option<usize> {
        self.frame
            .as_ref()
            .filter(|frame| frame.matches(session, &self.reservations, &self.reservation_key))
            .and_then(|frame| frame.display_caret_offset(session))
    }

    #[must_use]
    pub fn source_anchor_to_display(
        &self,
        session: &EditorSession,
        anchor: Anchor,
    ) -> Option<usize> {
        let frame = host_work!(MapCheck, self.reservations.len() as u64, {
            self.frame
                .as_ref()
                .filter(|frame| frame.matches(session, &self.reservations, &self.reservation_key))
        })?;
        frame.source_anchor_to_display(anchor)
    }

    #[must_use]
    pub fn display_to_source_anchor(
        &self,
        session: &EditorSession,
        display_offset: usize,
        affinity: Affinity,
    ) -> Option<Anchor> {
        self.frame
            .as_ref()
            .filter(|frame| frame.matches(session, &self.reservations, &self.reservation_key))
            .and_then(|frame| frame.display_to_source_anchor(display_offset, affinity))
    }

    #[must_use]
    pub fn move_source_caret(
        &self,
        session: &EditorSession,
        anchor: Anchor,
        direction: CaretDirection,
    ) -> Option<Anchor> {
        self.frame
            .as_ref()
            .filter(|frame| frame.matches(session, &self.reservations, &self.reservation_key))
            .and_then(|frame| frame.move_source_caret(anchor, direction))
    }

    #[must_use]
    pub fn widgets<'a>(&'a self, session: &EditorSession) -> &'a [ProjectedWidget] {
        self.frame
            .as_ref()
            .filter(|frame| frame.matches(session, &self.reservations, &self.reservation_key))
            .map_or(&[], |frame| frame.projection.widgets())
    }

    #[cfg(test)]
    fn frame(&self) -> Option<&LivePreviewFrame> {
        self.frame.as_ref()
    }
}

#[cfg(feature = "edit-cost-profiling")]
pub(crate) struct EditCostProof {
    pub(crate) source_digest: u64,
    pub(crate) display_digest: u64,
    pub(crate) projection_digest: u64,
    pub(crate) caret_digest: u64,
    pub(crate) stops: usize,
    pub(crate) widgets: usize,
    pub(crate) affinity_checks: u64,
    pub(crate) projected: bool,
    pub(crate) projected_bytes: usize,
    pub(crate) projection_capacity: usize,
    pub(crate) stop_capacity: usize,
    pub(crate) widget_heap_bytes: usize,
    pub(crate) display_capacity: usize,
    pub(crate) reveal_heap_bytes: usize,
    pub(crate) extension_heap_bytes: usize,
    pub(crate) extension_digest: u64,
}

#[cfg(feature = "edit-cost-profiling")]
impl LivePreviewState {
    /// After the measured root ends: verify known input and a separate fresh
    /// session/tree/projection. This shares renderer rules, not cached data.
    pub(crate) fn edit_cost_proof(
        &self,
        session: &EditorSession,
        expected: &str,
        caret: u32,
    ) -> Result<EditCostProof, String> {
        use crate::edit_costs::{digest_bytes, digest_debug};
        use mdedit_input::EditorInput;
        if session.document().text() != expected
            || session.selections().ranges().len() != 1
            || !session.selections().primary().is_caret()
            || session.selections().primary().head.offset.get() != caret
            || session.composition().is_some()
        {
            return Err("Edit-cost known source/selection differs".into());
        }
        let frame = self
            .frame
            .as_ref()
            .filter(|frame| frame.matches(session, &self.reservations, &self.reservation_key))
            .ok_or("Edit-cost current frame is unavailable")?;
        let mut known = EditorSession::new(expected).map_err(|error| error.to_string())?;
        known
            .handle(EditorInput::SetSelection(session.selections().clone()))
            .map_err(|error| error.to_string())?;
        let extension = self
            .source
            .as_ref()
            .ok_or("missing prepared source")?
            .data();
        let extension_digest = digest_debug(&(
            extension.extensions().matches(),
            extension.extensions().issues(),
        ));
        let extension_heap_bytes = extension.extensions().profile_heap_capacity();
        let (fresh, reference_extension_digest) =
            mdedit_live::cost_profile::with_baseline(true, || {
                mdedit_markdown::cost_profile::with_baseline(true, || {
                    let source = PreparedSource::build(&known, &mut BlockCache::new())?;
                    let data = source.data();
                    let digest =
                        digest_debug(&(data.extensions().matches(), data.extensions().issues()));
                    let frame = LivePreviewFrame::from_source(
                        &known,
                        &source,
                        &self.reservations,
                        self.reservation_key.clone(),
                        Policy::current(),
                    )?;
                    Ok::<_, String>((frame, digest))
                })
            })?;
        if extension_digest != reference_extension_digest {
            return Err("Edit-cost fresh extension semantics differ".into());
        }
        let a = &frame.projection;
        let b = &fresh.projection;
        if frame.display_text != fresh.display_text
            || a.text() != b.text()
            || a.status() != b.status()
            || a.map() != b.map()
            || a.styles() != b.styles()
            || a.widgets() != b.widgets()
            || a.reveal_groups() != b.reveal_groups()
            || a.concealed_spans() != b.concealed_spans()
            || a.structural_padding_spans() != b.structural_padding_spans()
            || frame.stops != fresh.stops
            || !a
                .blocks()
                .iter()
                .map(|block| (block.source_range(), block.projected_range()))
                .eq(b
                    .blocks()
                    .iter()
                    .map(|block| (block.source_range(), block.projected_range())))
        {
            return Err("Edit-cost fresh semantic frame differs".into());
        }
        let mut affinity_checks = 0;
        for stop in frame.stops.stops() {
            for offset in [stop.source_before(), stop.source_after()] {
                for affinity in [Affinity::Before, Affinity::After] {
                    let anchor = Anchor::new(offset, affinity);
                    let current = frame.source_anchor_to_display(anchor);
                    if current.is_none() || current != fresh.source_anchor_to_display(anchor) {
                        return Err("Edit-cost fresh source affinity mapping differs".into());
                    }
                    affinity_checks += 1;
                }
            }
        }
        Ok(EditCostProof {
            source_digest: digest_bytes(expected.as_bytes()),
            display_digest: digest_bytes(frame.display_text.as_bytes()),
            projection_digest: digest_debug(&(
                a.map(),
                a.styles(),
                a.widgets(),
                a.reveal_groups(),
                a.concealed_spans(),
                a.structural_padding_spans(),
            )),
            caret_digest: digest_debug(frame.stops.stops()),
            stops: frame.stops.len(),
            widgets: a.widgets().len(),
            affinity_checks,
            projected: matches!(a.status(), mdedit_live::ProjectionStatus::Projected),
            projected_bytes: a.text().len(),
            projection_capacity: a.profile_text_capacity(),
            stop_capacity: frame.stops.profile_capacity(),
            widget_heap_bytes: a.profile_widget_heap_capacity(),
            display_capacity: frame.display_text.capacity(),
            reveal_heap_bytes: a.profile_reveal_heap_capacity(),
            extension_heap_bytes,
            extension_digest,
        })
    }
}

#[derive(Clone, Copy, Debug)]
pub struct LivePreviewRefresh {
    changed: bool,
    reflow: Option<LivePreviewReflow>,
}

impl LivePreviewRefresh {
    const fn unchanged() -> Self {
        Self {
            changed: false,
            reflow: None,
        }
    }

    #[must_use]
    pub const fn changed(self) -> bool {
        self.changed
    }

    #[must_use]
    pub const fn reflow(self) -> Option<LivePreviewReflow> {
        self.reflow
    }
}

#[derive(Clone, Copy, Debug)]
pub struct LivePreviewReflow {
    anchor: ReflowAnchor,
    before_display_offset: usize,
    after_display_offset: usize,
}

impl LivePreviewReflow {
    #[must_use]
    pub const fn anchor(self) -> ReflowAnchor {
        self.anchor
    }

    #[must_use]
    pub const fn before_display_offset(self) -> usize {
        self.before_display_offset
    }

    #[must_use]
    pub const fn after_display_offset(self) -> usize {
        self.after_display_offset
    }
}

struct LivePreviewFrame {
    revision: Revision,
    selections: SelectionSet,
    composition: Option<CompositionKey>,
    #[cfg(feature = "edit-cost-profiling")]
    projection: Projection,
    #[cfg(not(feature = "edit-cost-profiling"))]
    projection: Arc<Projection>,
    #[cfg(not(feature = "edit-cost-profiling"))]
    projection_cache: mdedit_live::ParagraphProjectionCache,
    stops: ProjectedCaretStops,
    display_text: String,
    reservations: Vec<WidgetBlockReservation>,
    reservation_key: Arc<()>,
    policy: Policy,
    reservation_overlay: ReservationOverlay,
    overlay: Option<CompositionOverlay>,
    preedit_range: Option<Range<usize>>,
    composition_cursor: Option<usize>,
}

struct SourceArtifacts {
    parsed: ParsedSource,
    #[cfg(test)]
    local_parse_bytes: Option<usize>,
    scanners: ExtensionSet,
    blocks: BlockSnapshot,
    // Fault injection: a real ParsedSource cannot accept foreign delimiters.
    #[cfg(test)]
    foreign_delimiters: Option<DelimiterSnapshot>,
}

impl SourceArtifacts {
    fn delimiters(&self) -> &DelimiterSnapshot {
        #[cfg(test)]
        if let Some(foreign) = &self.foreign_delimiters {
            return foreign;
        }
        self.parsed.delimiters().expect("prepared delimiters")
    }

    fn extensions(&self) -> &ExtensionSnapshot {
        self.parsed
            .obsidian_extensions()
            .expect("prepared Obsidian scan")
    }
}

/// One immutable preparation, owned by the existing editor-session host.
/// The Option permits measuring destruction without cloning any artifacts.
struct PreparedSource {
    artifacts: Option<SourceArtifacts>,
}

impl PreparedSource {
    fn build(session: &EditorSession, block_cache: &mut BlockCache) -> Result<Self, String> {
        Self::build_after(session, block_cache, None, None)
    }

    fn into_parsed(mut self) -> (ParsedSource, ExtensionSet) {
        let data = self.artifacts.take().expect("active prepared source");
        let _bytes = u64::from(
            data.parsed
                .document()
                .len()
                .expect("prepared source length")
                .get(),
        );
        host_work!(
            SourceRelease,
            _bytes,
            edit_phase!("source_release", {
                // Keep the scan and delimiters tied to their exact source/tree pair.
                // Reconcile block IDs, including duplicates, from scratch.
                let SourceArtifacts {
                    parsed,
                    scanners,
                    blocks,
                    ..
                } = data;
                drop(blocks);
                (parsed, scanners)
            })
        )
    }

    fn build_after(
        session: &EditorSession,
        block_cache: &mut BlockCache,
        previous: Option<(ParsedSource, ExtensionSet)>,
        frame: Option<&LivePreviewFrame>,
    ) -> Result<Self, String> {
        let _bytes = u64::from(
            session
                .document()
                .len()
                .map_err(|error| format!("source length failed: {error}"))?
                .get(),
        );
        host_work!(SourcePrepare, _bytes, {
            let document = host_work!(SourceSnapshot, _bytes, session.document().snapshot());
            // Preserve the allocation contract of archived edit-cost profiles.
            #[cfg(not(feature = "edit-cost-profiling"))]
            let document = document.with_shared_text();
            let (mut parsed, prior_scanners, _local_parse_bytes) = host_phase!("parse", {
                let edited = previous.and_then(|(mut pair, scanners)| {
                    let frame = frame.filter(|f| f.revision == pair.document().revision())?;
                    let replaced = frame.edit_range_before(session, pair.syntax().source_len())?;
                    let caret = session.selections().primary().head.offset;
                    let local = pair.try_paragraph_edit(&document, replaced, caret);
                    #[cfg(not(feature = "edit-cost-profiling"))]
                    let local = local.or_else(|| {
                        if !replaced.is_empty() {
                            return None;
                        }
                        pair.try_coalesced_word_insert(&document, replaced.start(), caret)
                    });
                    let bytes = local?;
                    Some((pair, Some(scanners), Some(bytes)))
                });
                edited.unwrap_or_else(|| {
                    (
                        ParsedSource::parse(document, MarkdownDialect::obsidian()),
                        None,
                        None,
                    )
                })
            });
            let scanners = host_phase!("scan", parsed.prepare_obsidian_scan(prior_scanners))
                .map_err(|error| format!("extension scan failed: {error}"))?;
            let blocks = host_phase!("blocks", {
                #[cfg(not(feature = "edit-cost-profiling"))]
                {
                    block_cache.reconcile_parsed(&parsed)
                }
                #[cfg(feature = "edit-cost-profiling")]
                {
                    block_cache.reconcile(parsed.document(), parsed.syntax())
                }
            })
            .map_err(|error| format!("block reconciliation failed: {error}"))?;
            host_phase!("delimiters", parsed.prepare_delimiters())
                .map_err(|error| format!("delimiter resolution failed: {error}"))?;
            Ok(Self {
                artifacts: Some(SourceArtifacts {
                    parsed,
                    #[cfg(test)]
                    local_parse_bytes: _local_parse_bytes,
                    scanners,
                    blocks,
                    #[cfg(test)]
                    foreign_delimiters: None,
                }),
            })
        })
    }

    fn release_shared_text(&mut self) {
        self.artifacts
            .as_mut()
            .expect("active prepared source")
            .parsed
            .release_shared_text();
    }

    fn data(&self) -> &SourceArtifacts {
        self.artifacts.as_ref().expect("active prepared source")
    }

    fn matches(&self, session: &EditorSession) -> bool {
        let data = self.data();
        data.parsed.document().revision() == session.document().revision()
            && data
                .parsed
                .document()
                .len()
                .ok()
                .zip(session.document().len().ok())
                .is_some_and(|(cached, current)| cached == current)
            && data.parsed.syntax().status() == ParseStatus::Parsed
    }
}

impl Drop for PreparedSource {
    fn drop(&mut self) {
        if let Some(data) = self.artifacts.take() {
            let _bytes = u64::from(
                data.parsed
                    .document()
                    .len()
                    .expect("prepared source length")
                    .get(),
            );
            host_work!(
                SourceRelease,
                _bytes,
                edit_phase!("source_release", drop(data))
            );
        }
    }
}

impl LivePreviewFrame {
    // Only propose edits anchored by the previous single selection or
    // composition. ParsedSource still proves the entire document delta.
    fn edit_range_before(
        &self,
        session: &EditorSession,
        old_len: mdedit_core::TextSize,
    ) -> Option<TextRange> {
        let [before] = self.selections.ranges() else {
            return None;
        };
        let [after] = session.selections().ranges() else {
            return None;
        };
        if !after.is_caret() {
            return None;
        }
        let (start, end) = before.ordered_offsets();
        let range = TextRange::new(start, end).ok()?;
        if let Some(ime) = &self.composition {
            return (ime.replace_range == range).then_some(range);
        }
        let new_len = session.document().len().ok()?;
        if !range.is_empty() || new_len >= old_len {
            return Some(range);
        }
        // With no selection, Backspace/Delete must end/start at the old
        // caret. The new caret locates the start of the removed bytes.
        let from = after.head.offset;
        let to = mdedit_core::TextSize::new(from.get().checked_add(old_len.get() - new_len.get())?);
        if start != from && start != to {
            return None;
        }
        TextRange::new(from, to).ok()
    }

    fn with_reservations(
        mut self,
        session: &EditorSession,
        reservations: Vec<WidgetBlockReservation>,
        reservation_key: Arc<()>,
    ) -> Result<(Self, Option<LivePreviewReflow>), String> {
        let source = session.selections().primary().head;
        let before = if self.overlay.is_none() {
            ReflowAnchor::same_source(
                &self.projection,
                &self.stops,
                &self.projection,
                &self.stops,
                source,
            )
            .zip(self.source_anchor_to_display(source))
        } else {
            None
        };
        self.reservations = reservations;
        self.reservation_key = reservation_key;
        self.update_composition_overlay(session)?;
        let reflow = if self.overlay.is_none() {
            before.and_then(|(anchor, before_display_offset)| {
                self.source_anchor_to_display(source)
                    .map(|after_display_offset| LivePreviewReflow {
                        anchor,
                        before_display_offset,
                        after_display_offset,
                    })
            })
        } else {
            None
        };
        Ok((self, reflow))
    }

    fn build(
        session: &EditorSession,
        block_cache: &mut BlockCache,
        reservations: &[WidgetBlockReservation],
        reservation_key: Arc<()>,
        policy: Policy,
    ) -> Result<Self, String> {
        let _bytes = u64::from(
            session
                .document()
                .len()
                .map_err(|error| error.to_string())?
                .get(),
        );
        let _ = host_work!(SourceCheck, _bytes, session.document().revision());
        let source = PreparedSource::build(session, block_cache)?;
        Self::from_source(session, &source, reservations, reservation_key, policy)
    }

    fn from_source(
        session: &EditorSession,
        source: &PreparedSource,
        reservations: &[WidgetBlockReservation],
        reservation_key: Arc<()>,
        policy: Policy,
    ) -> Result<Self, String> {
        Self::from_source_after(session, source, reservations, reservation_key, policy, None)
    }

    fn from_source_after(
        session: &EditorSession,
        source: &PreparedSource,
        reservations: &[WidgetBlockReservation],
        reservation_key: Arc<()>,
        policy: Policy,
        _previous: Option<&Self>,
    ) -> Result<Self, String> {
        if !source.matches(session) {
            return Err("prepared source is stale or unavailable".into());
        }
        let data = source.data();

        let mut context = RevealContext::new();
        for selection in session.selections().ranges() {
            if selection.is_caret() {
                context = context.with_caret(selection.head.offset);
            } else {
                let (start, end) = selection.ordered_offsets();
                let range = TextRange::new(start, end)
                    .map_err(|error| format!("selection reveal range failed: {error}"))?;
                context = context.with_selection(range);
            }
        }
        // Composition is a temporary display overlay. It must not change the
        // reveal/conceal projection itself; rebuilding the projection on every
        // preedit update can remap the caret and reflow the viewport on Windows.
        #[cfg(not(feature = "edit-cost-profiling"))]
        let mut projection_cache = _previous
            .map(|frame| frame.projection_cache.clone())
            .unwrap_or_default();
        #[cfg(not(feature = "edit-cost-profiling"))]
        let projection = host_phase!(
            "projection",
            projection_cache.build(
                &data.parsed,
                &data.blocks,
                data.delimiters(),
                data.extensions(),
                &data.scanners,
                &context,
            )
        )
        .map_err(|error| format!("live projection failed: {error}"))?;
        // Keep the archived allocator diagnostic on its full builder.
        #[cfg(feature = "edit-cost-profiling")]
        let projection = host_phase!(
            "projection",
            Projection::build_with_current_extensions(
                data.parsed.document(),
                data.parsed.syntax(),
                &data.blocks,
                data.delimiters(),
                data.extensions(),
                &data.scanners,
                mdedit_live::RevealPolicy::ConcealInactive,
                &context,
            )
        )
        .map_err(|error| format!("live projection failed: {error}"))?;
        let stops = host_phase!("caret_stops", {
            #[cfg(feature = "edit-cost-profiling")]
            {
                // The archived allocator comparisons count complete stop construction.
                ProjectedCaretStops::from_projection(&projection)
            }
            #[cfg(not(feature = "edit-cost-profiling"))]
            {
                ProjectedCaretStops::from_shared_projection(
                    &projection,
                    _previous.map(|frame| &frame.stops),
                )
            }
        });

        let display_text = edit_phase!("frame_copy", {
            // update_composition_overlay starts from the projection below;
            // its initial contents would be immediately discarded.
            #[cfg(feature = "edit-cost-profiling")]
            if mdedit_live::cost_profile::is_baseline() {
                projection.text().to_owned()
            } else {
                String::new()
            }
            #[cfg(not(feature = "edit-cost-profiling"))]
            String::new()
        });
        let mut frame = Self {
            revision: session.document().revision(),
            selections: session.selections().clone(),
            composition: None,
            projection,
            #[cfg(not(feature = "edit-cost-profiling"))]
            projection_cache,
            stops,
            display_text,
            reservations: reservations.to_vec(),
            reservation_key,
            policy,
            reservation_overlay: ReservationOverlay::default(),
            overlay: None,
            preedit_range: None,
            composition_cursor: None,
        };
        frame.update_composition_overlay(session)?;
        Ok(frame)
    }

    fn can_reuse_projection_for_composition(
        &self,
        session: &EditorSession,
        reservations: &[WidgetBlockReservation],
        reservation_key: &Arc<()>,
    ) -> bool {
        self.revision == session.document().revision()
            && &self.selections == session.selections()
            && self.reservations_match(reservations, reservation_key, self.policy)
            && session.composition().is_some()
    }

    fn update_composition_overlay(&mut self, session: &EditorSession) -> Result<(), String> {
        self.display_text = edit_phase!("display_copy", self.projection.text().to_owned());
        self.reservation_overlay = ReservationOverlay::apply_with_policy(
            &mut self.display_text,
            &self.projection,
            &self.reservations,
            self.policy,
        )?;
        self.overlay = None;
        self.preedit_range = None;
        self.composition_cursor = None;

        let Some(composition) = session.composition() else {
            self.composition = None;
            return Ok(());
        };

        let replace = composition.replace_range();
        let projected_start = self
            .projection
            .map()
            .source_to_projected(replace.start())
            .ok_or_else(|| "composition start is outside live projection".to_owned())?
            .to_usize();
        let projected_end = self
            .projection
            .map()
            .source_to_projected(replace.end())
            .ok_or_else(|| "composition end is outside live projection".to_owned())?
            .to_usize();
        let reserved_start = self
            .reservation_overlay
            .projected_to_display_with_policy(projected_start, Affinity::Before, self.policy)
            .ok_or_else(|| "composition start is outside reserved layout".to_owned())?;
        let reserved_end = self
            .reservation_overlay
            .projected_to_display_with_policy(projected_end, Affinity::After, self.policy)
            .ok_or_else(|| "composition end is outside reserved layout".to_owned())?;

        if reserved_start > reserved_end
            || reserved_end > self.display_text.len()
            || !self.display_text.is_char_boundary(reserved_start)
            || !self.display_text.is_char_boundary(reserved_end)
        {
            return Err("composition range is not representable in live projection".to_owned());
        }

        let reserved_range = reserved_start..reserved_end;
        self.display_text
            .replace_range(reserved_range.clone(), composition.preedit());

        let display_end = reserved_start
            .checked_add(composition.preedit().len())
            .ok_or_else(|| "composition display range overflow".to_owned())?;
        let display_range = reserved_start..display_end;
        let cursor_relative = composition
            .selection()
            .map_or(composition.preedit().len(), |selection| selection.end);

        self.composition = Some(CompositionKey::from_state(composition));
        self.composition_cursor = display_range.start.checked_add(cursor_relative);
        self.preedit_range = Some(display_range.clone());
        self.overlay = Some(CompositionOverlay {
            reserved: reserved_range,
            display: display_range,
        });

        Ok(())
    }

    fn reflow_to(&self, next: &Self, source: Anchor) -> Option<LivePreviewReflow> {
        if self.revision != next.revision || self.overlay.is_some() || next.overlay.is_some() {
            return None;
        }

        let anchor = ReflowAnchor::same_source(
            &self.projection,
            &self.stops,
            &next.projection,
            &next.stops,
            source,
        )?;
        Some(LivePreviewReflow {
            anchor,
            before_display_offset: self.source_anchor_to_display(source)?,
            after_display_offset: next.source_anchor_to_display(source)?,
        })
    }

    fn reservations_match(
        &self,
        reservations: &[WidgetBlockReservation],
        key: &Arc<()>,
        policy: Policy,
    ) -> bool {
        if policy.is_baseline() {
            self.reservations == reservations
        } else {
            Arc::ptr_eq(&self.reservation_key, key)
        }
    }
    fn composition_matches(&self, session: &EditorSession) -> bool {
        match (&self.composition, session.composition()) {
            (None, None) => true,
            (Some(key), Some(composition)) => key.matches(composition),
            _ => false,
        }
    }
    fn reservation_only(
        &self,
        session: &EditorSession,
        reservations: &[WidgetBlockReservation],
        key: &Arc<()>,
    ) -> bool {
        self.revision == session.document().revision()
            && &self.selections == session.selections()
            && self.composition_matches(session)
            && matches!(
                self.projection.status(),
                mdedit_live::ProjectionStatus::Projected
            )
            && !self.reservations_match(reservations, key, self.policy)
    }
    fn matches(
        &self,
        session: &EditorSession,
        reservations: &[WidgetBlockReservation],
        key: &Arc<()>,
    ) -> bool {
        self.matches_with_policy(session, reservations, key, self.policy)
    }
    fn matches_with_policy(
        &self,
        session: &EditorSession,
        reservations: &[WidgetBlockReservation],
        key: &Arc<()>,
        policy: Policy,
    ) -> bool {
        self.revision == session.document().revision()
            && &self.selections == session.selections()
            && self.reservations_match(reservations, key, policy)
            && self.composition_matches(session)
    }

    fn display_text(&self) -> &str {
        &self.display_text
    }

    fn preedit_range(&self) -> Option<Range<usize>> {
        self.preedit_range.clone()
    }

    fn display_caret_offset(&self, session: &EditorSession) -> Option<usize> {
        if session.composition().is_some() {
            self.composition_cursor
        } else {
            self.source_anchor_to_display(session.selections().primary().head)
        }
    }

    fn source_anchor_to_display(&self, anchor: Anchor) -> Option<usize> {
        self.source_anchor_to_display_with_policy(anchor, self.policy)
    }
    fn source_anchor_to_display_with_policy(
        &self,
        anchor: Anchor,
        policy: Policy,
    ) -> Option<usize> {
        let endpoint = host_work!(
            MapEndpoint,
            0,
            ProjectedSelectionEndpoint::from_source(&self.projection, &self.stops, anchor)
        )?;
        let projected = endpoint.projected().to_usize();

        let reserved = host_work!(
            MapReservation,
            self.reservation_overlay.entries.len() as u64,
            self.reservation_overlay.projected_to_display_with_policy(
                projected,
                anchor.affinity,
                policy
            )
        )?;
        host_work!(
            MapComposition,
            0,
            self.overlay.as_ref().map_or(Some(reserved), |overlay| {
                overlay.reserved_to_display(reserved, anchor.affinity)
            })
        )
    }

    fn move_source_caret(&self, anchor: Anchor, direction: CaretDirection) -> Option<Anchor> {
        let offset = self
            .stops
            .move_from_source(&self.projection, anchor.offset, direction)?;
        let affinity = match direction {
            CaretDirection::Backward => Affinity::Before,
            CaretDirection::Forward => Affinity::After,
        };
        Some(Anchor::new(offset, affinity))
    }

    fn display_to_source_anchor(
        &self,
        display_offset: usize,
        affinity: Affinity,
    ) -> Option<Anchor> {
        if display_offset > self.display_text.len()
            || !self.display_text.is_char_boundary(display_offset)
        {
            return None;
        }

        let reserved = self
            .overlay
            .as_ref()
            .map_or(Some(display_offset), |overlay| {
                overlay.display_to_reserved(display_offset, affinity)
            })?;
        let projected = self.reservation_overlay.display_to_projected_with_policy(
            reserved,
            affinity,
            self.policy,
        )?;
        let projected = ProjectedSize::new(u32::try_from(projected).ok()?);
        let bias = match affinity {
            Affinity::Before => HitBias::Before,
            Affinity::After => HitBias::After,
        };
        let hit = self.stops.hit_test(projected, bias)?;
        Some(Anchor::new(hit.source(), hit.bias().affinity()))
    }

    #[cfg(test)]
    fn projection(&self) -> &Projection {
        &self.projection
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
struct CompositionKey {
    replace_range: TextRange,
    preedit: String,
    selection: Option<Range<usize>>,
}

impl CompositionKey {
    fn from_state(composition: &mdedit_input::CompositionState) -> Self {
        Self {
            replace_range: composition.replace_range(),
            preedit: composition.preedit().to_owned(),
            selection: composition.selection(),
        }
    }

    fn matches(&self, composition: &mdedit_input::CompositionState) -> bool {
        self.replace_range == composition.replace_range()
            && self.preedit == composition.preedit()
            && self.selection == composition.selection()
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
struct ReservationEntry {
    projected_anchor: usize,
    display: Range<usize>,
}

#[derive(Clone, Debug, Default, PartialEq, Eq)]
struct ReservationOverlay {
    entries: Vec<ReservationEntry>,
}

impl ReservationOverlay {
    fn apply_with_policy(
        display_text: &mut String,
        projection: &Projection,
        reservations: &[WidgetBlockReservation],
        policy: Policy,
    ) -> Result<Self, String> {
        let _build = host_scope!("overlay_build");
        let specs = host_phase!("overlay_match", {
            #[cfg(feature = "native-host-profiling")]
            let mut work = crate::native_profile::WorkScope::new(
                crate::native_profile::WorkKind::OverlayLookup,
                0,
            );
            if !policy.is_baseline() {
                #[cfg(feature = "native-host-profiling")]
                work.set_units(if reservations.is_empty() {
                    0
                } else {
                    (projection.widgets().len() + reservations.len()) as u64
                });
                reservation_specs_indexed(
                    display_text,
                    projection.widgets().iter().map(|widget| {
                        (
                            widget.kind(),
                            widget.source_range(),
                            widget.projected_range().start().to_usize(),
                        )
                    }),
                    reservations,
                )?
            } else {
                #[cfg(feature = "native-host-profiling")]
                let (specs, visited) = if work.enabled() {
                    reservation_specs_baseline::<true>(display_text, projection, reservations)?
                } else {
                    reservation_specs_baseline::<false>(display_text, projection, reservations)?
                };
                #[cfg(not(feature = "native-host-profiling"))]
                let (specs, _) =
                    reservation_specs_baseline::<false>(display_text, projection, reservations)?;
                #[cfg(feature = "native-host-profiling")]
                work.set_units(visited);
                specs
            }
        });
        Self::from_specs(display_text, specs, policy)
    }

    fn from_specs(
        display_text: &mut String,
        mut specs: Vec<(usize, usize)>,
        policy: Policy,
    ) -> Result<Self, String> {
        let _splice = host_scope!("overlay_splice");
        for (anchor, _) in &specs {
            if *anchor > display_text.len() || !display_text.is_char_boundary(*anchor) {
                return Err("widget reservation anchor is outside projected text".to_owned());
            }
        }

        specs.sort_unstable_by_key(|(anchor, _)| *anchor);
        let mut merged = Vec::<(usize, usize)>::new();
        for (anchor, count) in specs {
            if let Some((last_anchor, last_count)) = merged.last_mut()
                && *last_anchor == anchor
            {
                *last_count = last_count.saturating_add(count);
            } else {
                merged.push((anchor, count));
            }
        }

        let mut added = 0usize;
        let mut entries = Vec::with_capacity(merged.len());
        for (anchor, count) in &merged {
            let start = anchor
                .checked_add(added)
                .ok_or_else(|| "widget reservation offset overflow".to_owned())?;
            let end = start
                .checked_add(*count)
                .ok_or_else(|| "widget reservation offset overflow".to_owned())?;
            entries.push(ReservationEntry {
                projected_anchor: *anchor,
                display: start..end,
            });
            added = added
                .checked_add(*count)
                .ok_or_else(|| "widget reservation offset overflow".to_owned())?;
        }

        if policy.is_baseline() {
            for (anchor, count) in merged.into_iter().rev() {
                if count > 0 {
                    display_text.insert_str(anchor, &"\n".repeat(count));
                }
            }
        } else if added > 0 {
            let capacity = display_text
                .len()
                .checked_add(added)
                .ok_or_else(|| "widget reservation offset overflow".to_owned())?;
            let mut next = String::with_capacity(capacity);
            let mut previous = 0;
            for (anchor, count) in merged {
                next.push_str(&display_text[previous..anchor]);
                next.extend(std::iter::repeat_n('\n', count));
                previous = anchor;
            }
            next.push_str(&display_text[previous..]);
            *display_text = next;
        }

        Ok(Self { entries })
    }

    fn projected_to_display(&self, projected: usize, affinity: Affinity) -> Option<usize> {
        let mut added = 0usize;
        for entry in &self.entries {
            if projected < entry.projected_anchor {
                break;
            }
            if projected == entry.projected_anchor {
                return match affinity {
                    Affinity::Before => projected.checked_add(added),
                    Affinity::After => Some(entry.display.end),
                };
            }
            added = added.checked_add(entry.display.end.checked_sub(entry.display.start)?)?;
        }
        projected.checked_add(added)
    }
    fn projected_to_display_with_policy(
        &self,
        projected: usize,
        affinity: Affinity,
        policy: Policy,
    ) -> Option<usize> {
        if policy.is_baseline() {
            return self.projected_to_display(projected, affinity);
        }
        let index = self
            .entries
            .partition_point(|entry| entry.projected_anchor < projected);
        if let Some(entry) = self.entries.get(index)
            && entry.projected_anchor == projected
        {
            return Some(match affinity {
                Affinity::Before => entry.display.start,
                Affinity::After => entry.display.end,
            });
        }
        let added = if index == 0 {
            0
        } else {
            let previous = &self.entries[index - 1];
            previous
                .display
                .end
                .checked_sub(previous.projected_anchor)?
        };
        projected.checked_add(added)
    }

    fn display_to_projected(&self, display: usize, _affinity: Affinity) -> Option<usize> {
        let mut added = 0usize;
        for entry in &self.entries {
            if display < entry.display.start {
                break;
            }
            if display <= entry.display.end {
                return Some(entry.projected_anchor);
            }
            added = added.checked_add(entry.display.end.checked_sub(entry.display.start)?)?;
        }
        display.checked_sub(added)
    }
    fn display_to_projected_with_policy(
        &self,
        display: usize,
        affinity: Affinity,
        policy: Policy,
    ) -> Option<usize> {
        if policy.is_baseline() {
            return self.display_to_projected(display, affinity);
        }
        let index = self
            .entries
            .partition_point(|entry| entry.display.end < display);
        if let Some(entry) = self.entries.get(index)
            && display >= entry.display.start
        {
            return Some(entry.projected_anchor);
        }
        let added = if index == 0 {
            0
        } else {
            let previous = &self.entries[index - 1];
            previous
                .display
                .end
                .checked_sub(previous.projected_anchor)?
        };
        display.checked_sub(added)
    }
}

fn reservation_specs_indexed(
    display_text: &str,
    candidates: impl IntoIterator<Item = (WidgetKind, TextRange, usize)>,
    reservations: &[WidgetBlockReservation],
) -> Result<Vec<(usize, usize)>, String> {
    if reservations.is_empty() {
        return Ok(Vec::new());
    }
    let mut index = std::collections::HashMap::new();
    for (kind, range, anchor) in candidates {
        if matches!(
            kind,
            WidgetKind::Image | WidgetKind::DisplayMath | WidgetKind::Table | WidgetKind::Callout
        ) {
            index
                .entry((range.start().get(), range.end().get()))
                .or_insert(anchor);
        }
    }
    let mut specs = Vec::new();
    for reservation in reservations {
        let key = (
            reservation.source_range.start().get(),
            reservation.source_range.end().get(),
        );
        let Some(&anchor) = index.get(&key) else {
            continue;
        };
        if anchor > display_text.len() || !display_text.is_char_boundary(anchor) {
            return Err("widget reservation anchor is outside projected text".to_owned());
        }
        specs.push((anchor, usize::from(reservation.extra_lines)));
    }
    Ok(specs)
}

fn reservation_specs_baseline<const COUNT: bool>(
    display_text: &str,
    projection: &Projection,
    reservations: &[WidgetBlockReservation],
) -> Result<(Vec<(usize, usize)>, u64), String> {
    let mut specs = Vec::new();
    let mut visited = 0;
    for reservation in reservations {
        let Some(widget) = projection.widgets().iter().find(|widget| {
            if COUNT {
                visited += 1;
            }
            matches!(
                widget.kind(),
                WidgetKind::Image
                    | WidgetKind::DisplayMath
                    | WidgetKind::Table
                    | WidgetKind::Callout
            ) && widget.source_range() == reservation.source_range
        }) else {
            continue;
        };
        let anchor = widget.projected_range().start().to_usize();
        if anchor > display_text.len() || !display_text.is_char_boundary(anchor) {
            return Err("widget reservation anchor is outside projected text".to_owned());
        }
        specs.push((anchor, usize::from(reservation.extra_lines)));
    }
    Ok((specs, visited))
}

#[derive(Clone, Debug, PartialEq, Eq)]
struct CompositionOverlay {
    reserved: Range<usize>,
    display: Range<usize>,
}

impl CompositionOverlay {
    fn reserved_to_display(&self, reserved: usize, affinity: Affinity) -> Option<usize> {
        if reserved < self.reserved.start {
            return Some(reserved);
        }
        if reserved > self.reserved.end {
            return reserved
                .checked_sub(self.reserved.end.checked_sub(self.reserved.start)?)
                .and_then(|value| {
                    value.checked_add(self.display.end.checked_sub(self.display.start)?)
                });
        }

        match affinity {
            Affinity::Before => Some(self.display.start),
            Affinity::After => Some(self.display.end),
        }
    }

    fn display_to_reserved(&self, display: usize, affinity: Affinity) -> Option<usize> {
        if display < self.display.start {
            return Some(display);
        }
        if display > self.display.end {
            return display
                .checked_sub(self.display.end.checked_sub(self.display.start)?)
                .and_then(|value| {
                    value.checked_add(self.reserved.end.checked_sub(self.reserved.start)?)
                });
        }

        match affinity {
            Affinity::Before => Some(self.reserved.start),
            Affinity::After => Some(self.reserved.end),
        }
    }
}

#[cfg(test)]
mod tests {
    use mdedit_core::{Affinity, Anchor, TextSize};
    use mdedit_input::{EditorInput, EditorSession};

    use super::*;

    fn anchor(offset: u32, affinity: Affinity) -> Anchor {
        Anchor::new(TextSize::new(offset), affinity)
    }

    #[test]
    fn reservation_index_keeps_exact_affinity_and_inclusive_display_edges() {
        use crate::anchor_layout::Policy;
        let overlay = ReservationOverlay {
            entries: vec![
                ReservationEntry {
                    projected_anchor: 2,
                    display: 2..5,
                },
                ReservationEntry {
                    projected_anchor: 7,
                    display: 10..12,
                },
            ],
        };
        let projected = [0, 1, 2, 3, 6, 7, 8, 10];
        let before = [0, 1, 2, 6, 9, 10, 13, 15];
        let after = [0, 1, 5, 6, 9, 12, 13, 15];
        for policy in [Policy::baseline(), Policy::optimized()] {
            for ((p, b), a) in projected.into_iter().zip(before).zip(after) {
                assert_eq!(
                    overlay.projected_to_display_with_policy(p, Affinity::Before, policy),
                    Some(b)
                );
                assert_eq!(
                    overlay.projected_to_display_with_policy(p, Affinity::After, policy),
                    Some(a)
                );
            }
            for (display, p) in [0, 1, 2, 2, 2, 2, 3, 4, 5, 6, 7, 7, 7, 8, 9, 10]
                .into_iter()
                .enumerate()
            {
                for affinity in [Affinity::Before, Affinity::After] {
                    assert_eq!(
                        overlay.display_to_projected_with_policy(display, affinity, policy),
                        Some(p)
                    );
                }
            }
            assert_eq!(
                overlay.projected_to_display_with_policy(usize::MAX, Affinity::After, policy),
                None
            );
            assert_eq!(
                overlay.display_to_projected_with_policy(usize::MAX, Affinity::Before, policy),
                Some(usize::MAX - 5)
            );
            assert_eq!(
                ReservationOverlay::default().projected_to_display_with_policy(
                    usize::MAX,
                    Affinity::Before,
                    policy
                ),
                Some(usize::MAX)
            );
        }
    }

    #[test]
    fn reservation_splice_merges_unsorted_unicode_anchors_without_partial_errors() {
        use crate::anchor_layout::Policy;
        for policy in [Policy::baseline(), Policy::optimized()] {
            let mut text = "🙂é\n".to_owned();
            let overlay =
                ReservationOverlay::from_specs(&mut text, vec![(4, 2), (0, 1), (4, 3)], policy)
                    .unwrap();
            assert_eq!(text, "\n🙂\n\n\n\n\né\n");
            assert_eq!(
                overlay.entries,
                vec![
                    ReservationEntry {
                        projected_anchor: 0,
                        display: 0..1
                    },
                    ReservationEntry {
                        projected_anchor: 4,
                        display: 5..10
                    }
                ]
            );
            for specs in [vec![(2, 1)], vec![(8, 1)], vec![(0, usize::MAX), (4, 1)]] {
                let mut invalid = "🙂é\n".to_owned();
                assert!(ReservationOverlay::from_specs(&mut invalid, specs, policy).is_err());
                assert_eq!(invalid, "🙂é\n");
            }
        }
    }

    #[test]
    fn reservation_widget_index_keeps_first_eligible_duplicate_and_ignores_unknowns() {
        let range = |s, e| TextRange::new(TextSize::new(s), TextSize::new(e)).unwrap();
        let a = range(0, 2);
        let b = range(3, 4);
        let c = range(5, 6);
        let candidates = [
            (WidgetKind::CustomEmbed, a, 1),
            (WidgetKind::Image, a, 2),
            (WidgetKind::Table, a, 6),
            (WidgetKind::HorizontalRule, b, 9),
            (WidgetKind::Callout, c, 8),
        ];
        let reservations = [
            WidgetBlockReservation::new(a, 2),
            WidgetBlockReservation::new(b, 3),
            WidgetBlockReservation::new(c, 1),
            WidgetBlockReservation::new(range(7, 8), 2),
        ];
        assert_eq!(
            reservation_specs_indexed("0123456789", candidates, &reservations).unwrap(),
            vec![(2, 2), (8, 1)]
        );
    }

    #[test]
    fn reservation_refresh_keeps_projection_storage_and_literal_reflow() {
        let source = "한🙂\r\n\r\n![a](x)\r\n\r\nz";
        let mut session = EditorSession::new(source).unwrap();
        session.set_caret(anchor(
            u32::try_from(source.len()).unwrap(),
            Affinity::After,
        ));
        let mut state = LivePreviewState::new();
        state.refresh(&session).unwrap();
        let projection_storage = state.frame().unwrap().projection().text().as_ptr();
        let caret_storage = state.frame().unwrap().stops.stops().as_ptr();
        let before = state.display_caret_offset(&session).unwrap();
        let range = state
            .widgets(&session)
            .iter()
            .find(|w| w.kind() == WidgetKind::Image)
            .unwrap()
            .source_range();
        state.set_widget_reservations(vec![WidgetBlockReservation::new(range, 3)]);
        let refresh = state.refresh(&session).unwrap();
        let reflow = refresh.reflow().unwrap();
        assert_eq!(reflow.before_display_offset(), before);
        assert_eq!(reflow.after_display_offset(), before + 3);
        // The image marker is concealed; its two original CRLFs remain after
        // the three synthetic LF reservation rows.
        assert_eq!(state.display_text(), Some("한🙂\r\n\r\n\n\n\n\r\n\r\nz"));
        assert_eq!(
            state.frame().unwrap().projection().text().as_ptr(),
            projection_storage,
            "reservation-only refresh must retain its owned projection instead of parsing/projecting again"
        );
        assert_eq!(
            state.frame().unwrap().stops.stops().as_ptr(),
            caret_storage,
            "reservation-only refresh must retain its existing grapheme caret stops"
        );
    }

    #[test]
    fn reservation_refresh_matches_full_rebuild_through_reservations_and_session_changes() {
        use crate::refresh_reuse::Policy as RefreshPolicy;
        fn agree(
            session: &EditorSession,
            baseline: &mut LivePreviewState,
            reused: &mut LivePreviewState,
        ) {
            let expected = baseline.refresh(session).unwrap();
            let actual = reused.refresh(session).unwrap();
            assert_eq!(expected.changed(), actual.changed());
            let reflow = |refresh: LivePreviewRefresh| {
                refresh.reflow().map(|r| {
                    (
                        r.anchor(),
                        r.before_display_offset(),
                        r.after_display_offset(),
                    )
                })
            };
            assert_eq!(reflow(expected), reflow(actual));
            assert_eq!(baseline.display_text(), reused.display_text());
            assert_eq!(baseline.preedit_range(), reused.preedit_range());
            assert_eq!(
                baseline.display_caret_offset(session),
                reused.display_caret_offset(session)
            );
            let widgets = |state: &LivePreviewState| {
                state
                    .widgets(session)
                    .iter()
                    .map(|w| (w.kind(), w.source_range(), w.projected_range()))
                    .collect::<Vec<_>>()
            };
            assert_eq!(widgets(baseline), widgets(reused));
            let source = session.document().text();
            for offset in 0..=source.len() + 1 {
                if offset <= source.len() && !source.is_char_boundary(offset) {
                    continue;
                }
                for affinity in [Affinity::Before, Affinity::After] {
                    let anchor = anchor(u32::try_from(offset).unwrap(), affinity);
                    assert_eq!(
                        baseline.source_anchor_to_display(session, anchor),
                        reused.source_anchor_to_display(session, anchor)
                    );
                    for direction in [CaretDirection::Backward, CaretDirection::Forward] {
                        assert_eq!(
                            baseline.move_source_caret(session, anchor, direction),
                            reused.move_source_caret(session, anchor, direction)
                        );
                    }
                }
            }
            for offset in 0..=baseline.display_text().unwrap().len() + 1 {
                for affinity in [Affinity::Before, Affinity::After] {
                    assert_eq!(
                        baseline.display_to_source_anchor(session, offset, affinity),
                        reused.display_to_source_anchor(session, offset, affinity)
                    );
                }
            }
        }
        fn reservations(
            session: &EditorSession,
            baseline: &LivePreviewState,
            lines: u16,
        ) -> Vec<WidgetBlockReservation> {
            baseline
                .widgets(session)
                .iter()
                .filter(|w| {
                    matches!(
                        w.kind(),
                        WidgetKind::Image
                            | WidgetKind::Table
                            | WidgetKind::Callout
                            | WidgetKind::DisplayMath
                    )
                })
                .map(|w| WidgetBlockReservation::new(w.source_range(), lines))
                .collect()
        }
        let source = "🙂 **한글**\r\n\r\n![a](x)\r\n\r\n|a|b|\n|-|-|\n|1|2|\n\n> [!note] 메모\n> 본문\n\n$$x$$\n";
        let mut session = EditorSession::new(source).unwrap();
        session.set_caret(anchor(
            u32::try_from(source.len()).unwrap(),
            Affinity::After,
        ));
        let mut baseline = LivePreviewState::with_source_policy(
            Policy::optimized(),
            RefreshPolicy::baseline(),
            SourcePolicy::baseline(),
        );
        let mut reused =
            LivePreviewState::with_policies(Policy::optimized(), RefreshPolicy::optimized());
        agree(&session, &mut baseline, &mut reused);
        for lines in [2, 5, 0, 3, 3, 2] {
            let values = reservations(&session, &baseline, lines);
            baseline.set_widget_reservations(values.clone());
            reused.set_widget_reservations(values);
            agree(&session, &mut baseline, &mut reused);
        }
        // Return to the current values before refresh: both retain unchanged state.
        for lines in [7, 2] {
            let values = reservations(&session, &baseline, lines);
            baseline.set_widget_reservations(values.clone());
            reused.set_widget_reservations(values);
        }
        agree(&session, &mut baseline, &mut reused);
        let old_basis = reused.frame().unwrap().projection().text().as_ptr();
        session.set_selection(
            SelectionSet::new(
                vec![
                    mdedit_core::SelectionRange {
                        anchor: anchor(7, Affinity::Before),
                        head: anchor(10, Affinity::After),
                    },
                    mdedit_core::SelectionRange::caret(anchor(
                        u32::try_from(source.len()).unwrap(),
                        Affinity::After,
                    )),
                ],
                1,
            )
            .unwrap(),
        );
        agree(&session, &mut baseline, &mut reused);
        assert_ne!(
            reused.frame().unwrap().projection().text().as_ptr(),
            old_basis,
            "changed reveal selections require a new projection"
        );
        session.set_caret(anchor(0, Affinity::Before));
        agree(&session, &mut baseline, &mut reused);
        session.handle(EditorInput::ImeEnabled).unwrap();
        session
            .handle(EditorInput::ImePreedit {
                text: "가🙂".into(),
                selection: Some(7..7),
            })
            .unwrap();
        agree(&session, &mut baseline, &mut reused);
        let values = reservations(&session, &baseline, 6);
        baseline.set_widget_reservations(values.clone());
        reused.set_widget_reservations(values);
        agree(&session, &mut baseline, &mut reused);
        let old_basis = reused.frame().unwrap().projection().text().as_ptr();
        session
            .handle(EditorInput::ImePreedit {
                text: "나다".into(),
                selection: Some(6..6),
            })
            .unwrap();
        let values = reservations(&session, &baseline, 4);
        baseline.set_widget_reservations(values.clone());
        reused.set_widget_reservations(values);
        agree(&session, &mut baseline, &mut reused);
        assert_ne!(
            reused.frame().unwrap().projection().text().as_ptr(),
            old_basis,
            "simultaneous preedit and reservation changes cannot reuse the old basis"
        );
        session
            .handle(EditorInput::ImeCommit("나다".into()))
            .unwrap();
        agree(&session, &mut baseline, &mut reused);
        session.handle(EditorInput::Undo).unwrap();
        agree(&session, &mut baseline, &mut reused);
        session.handle(EditorInput::Redo).unwrap();
        agree(&session, &mut baseline, &mut reused);
        session
            .handle(EditorInput::ImePreedit {
                text: "취소".into(),
                selection: None,
            })
            .unwrap();
        agree(&session, &mut baseline, &mut reused);
        session.handle(EditorInput::ImeDisabled).unwrap();
        agree(&session, &mut baseline, &mut reused);
    }

    #[test]
    fn reservation_overlay_error_invalidates_owned_frame_and_fresh_retry_recovers() {
        let source = "before\n\n![a](x)\n\nafter";
        let mut session = EditorSession::new(source).unwrap();
        session.set_caret(anchor(
            u32::try_from(source.len()).unwrap(),
            Affinity::After,
        ));
        session.handle(EditorInput::ImeEnabled).unwrap();
        session
            .handle(EditorInput::ImePreedit {
                text: "가".into(),
                selection: None,
            })
            .unwrap();
        let mut state = LivePreviewState::new();
        state.refresh(&session).unwrap();
        let range = state
            .widgets(&session)
            .iter()
            .find(|w| w.kind() == WidgetKind::Image)
            .unwrap()
            .source_range();
        // Fault injection with a real shorter projection makes the otherwise
        // valid composition range unrepresentable. No error-only production API.
        let short = EditorSession::new("a").unwrap();
        let shorter = LivePreviewFrame::build(
            &short,
            &mut BlockCache::new(),
            &[],
            Arc::new(()),
            Policy::optimized(),
        )
        .unwrap();
        let current = state.frame.as_mut().unwrap();
        current.projection = shorter.projection;
        current.stops = shorter.stops;
        state.set_widget_reservations(vec![WidgetBlockReservation::new(range, 3)]);
        assert!(state.refresh(&session).is_err());
        assert!(state.frame().is_none());
        assert!(state.source.is_none());
        assert!(state.display_text().is_none());
        assert!(
            state
                .source_anchor_to_display(&session, anchor(0, Affinity::Before))
                .is_none()
        );
        assert!(state.refresh(&session).unwrap().changed());
        let expected = LivePreviewFrame::build(
            &session,
            &mut BlockCache::new(),
            &state.reservations,
            state.reservation_key.clone(),
            Policy::optimized(),
        )
        .unwrap();
        assert_eq!(state.display_text(), Some(expected.display_text()));
        assert_eq!(state.preedit_range(), expected.preedit_range());
    }

    #[test]
    fn first_refresh_reuses_source_through_reveal_and_invalidates_each_text_revision() {
        use crate::first_refresh::Policy as SourcePolicy;
        let mut session = EditorSession::new("**한**\r\nend").unwrap();
        session.set_caret(anchor(12, Affinity::After));
        let mut state = LivePreviewState::with_source_policy(
            Policy::optimized(),
            RefreshPolicy::optimized(),
            SourcePolicy::optimized(),
        );
        state.refresh(&session).unwrap();
        assert_eq!(state.display_text(), Some("한\r\nend"));
        let tree = state
            .source
            .as_ref()
            .unwrap()
            .data()
            .parsed
            .syntax()
            .root()
            .children()
            .as_ptr();
        assert!(
            !state
                .source
                .as_ref()
                .unwrap()
                .data()
                .parsed
                .syntax()
                .root()
                .children()
                .is_empty()
        );
        for (offset, expected) in [
            (2, "**한**\r\nend"),
            (12, "한\r\nend"),
            (0, "**한**\r\nend"),
        ] {
            session.set_caret(anchor(offset, Affinity::After));
            assert!(state.refresh(&session).unwrap().changed());
            assert_eq!(state.display_text(), Some(expected));
            assert_eq!(
                state
                    .source
                    .as_ref()
                    .unwrap()
                    .data()
                    .parsed
                    .syntax()
                    .root()
                    .children()
                    .as_ptr(),
                tree
            );
            let fresh = LivePreviewFrame::build(
                &session,
                &mut BlockCache::new(),
                &[],
                Arc::new(()),
                Policy::optimized(),
            )
            .unwrap();
            for offset in [0, 2, 5, 7, 9, 12] {
                for affinity in [Affinity::Before, Affinity::After] {
                    assert_eq!(
                        state.source_anchor_to_display(&session, anchor(offset, affinity)),
                        fresh.source_anchor_to_display(anchor(offset, affinity))
                    );
                }
            }
        }
        for input in [
            EditorInput::InsertText("x".into()),
            EditorInput::Undo,
            EditorInput::Redo,
        ] {
            let old = state
                .source
                .as_ref()
                .unwrap()
                .data()
                .parsed
                .document()
                .revision();
            session.handle(input).unwrap();
            state.refresh(&session).unwrap();
            let current = state
                .source
                .as_ref()
                .unwrap()
                .data()
                .parsed
                .document()
                .revision();
            assert_ne!(old, current);
            assert_eq!(current, session.document().revision());
            let fresh = LivePreviewFrame::build(
                &session,
                &mut BlockCache::new(),
                &[],
                Arc::new(()),
                Policy::optimized(),
            )
            .unwrap();
            assert_eq!(state.display_text(), Some(fresh.display_text()));
        }
        let mut baseline = LivePreviewState::with_source_policy(
            Policy::optimized(),
            RefreshPolicy::optimized(),
            SourcePolicy::baseline(),
        );
        baseline.refresh(&session).unwrap();
        assert!(baseline.source.is_none());
    }

    #[test]
    fn first_refresh_projection_error_clears_source_and_frame_before_old_key_recovery() {
        use crate::first_refresh::Policy as SourcePolicy;
        let mut session = EditorSession::new("**한**\r\nend").unwrap();
        session.set_caret(anchor(12, Affinity::After));
        let mut state = LivePreviewState::with_source_policy(
            Policy::optimized(),
            RefreshPolicy::optimized(),
            SourcePolicy::optimized(),
        );
        state.refresh(&session).unwrap();
        // A real registry identity change makes the cached scan unacceptable.
        state
            .source
            .as_mut()
            .unwrap()
            .artifacts
            .as_mut()
            .unwrap()
            .scanners
            .invalidate_configuration();
        session.set_caret(anchor(2, Affinity::After));
        assert!(
            state
                .refresh(&session)
                .unwrap_err()
                .contains("configuration")
        );
        assert!(state.frame.is_none());
        assert!(state.source.is_none());
        assert!(state.display_text().is_none());
        session.set_caret(anchor(12, Affinity::After));
        assert!(state.refresh(&session).unwrap().changed());
        assert_eq!(state.display_text(), Some("한\r\nend"));
        assert!(state.source.as_ref().unwrap().matches(&session));
    }

    #[test]
    fn first_refresh_raw_projection_does_not_retain_prepared_source() {
        let mut session = EditorSession::new("~~word~~\nend").unwrap();
        session.set_caret(anchor(0, Affinity::After));
        let mut state = LivePreviewState::new();
        state.refresh(&session).unwrap();
        // A same-revision syntax tree from another dialect is structurally
        // current but cannot own the Obsidian strike delimiters.
        let data = state.source.as_mut().unwrap().artifacts.as_mut().unwrap();
        data.foreign_delimiters = Some(data.delimiters().clone());
        data.parsed = ParsedSource::parse(
            data.parsed.document().clone(),
            MarkdownDialect::commonmark(),
        );
        data.scanners = data.parsed.prepare_obsidian_scan(None).unwrap();
        session.set_caret(anchor(12, Affinity::After));
        state.refresh(&session).unwrap();
        assert!(matches!(
            state.frame().unwrap().projection.status(),
            mdedit_live::ProjectionStatus::RawFallback(_)
        ));
        assert_eq!(state.display_text(), Some("~~word~~\nend"));
        assert!(state.source.is_none());
        session.set_caret(anchor(0, Affinity::After));
        state.refresh(&session).unwrap();
        assert!(state.source.as_ref().unwrap().matches(&session));
    }

    #[test]
    fn first_refresh_empty_and_unicode_sources_match_full_preparation() {
        for text in ["", "🙂\r\n**한글**\r\n", "`unterminated\n**a"] {
            let mut session = EditorSession::new(text).unwrap();
            let mut state = LivePreviewState::new();
            state.refresh(&session).unwrap();
            for offset in 0..=text.len() {
                if !text.is_char_boundary(offset) {
                    continue;
                }
                for affinity in [Affinity::Before, Affinity::After] {
                    session.set_caret(anchor(u32::try_from(offset).unwrap(), affinity));
                    state.refresh(&session).unwrap();
                    let fresh = LivePreviewFrame::build(
                        &session,
                        &mut BlockCache::new(),
                        &[],
                        Arc::new(()),
                        Policy::optimized(),
                    )
                    .unwrap();
                    assert_eq!(state.display_text(), Some(fresh.display_text()));
                    assert_eq!(
                        state.display_caret_offset(&session),
                        fresh.display_caret_offset(&session)
                    );
                    assert_eq!(
                        state.source_anchor_to_display(
                            &session,
                            anchor(u32::try_from(offset).unwrap(), affinity)
                        ),
                        fresh.source_anchor_to_display(anchor(
                            u32::try_from(offset).unwrap(),
                            affinity
                        ))
                    );
                }
            }
        }
    }

    #[test]
    fn prepared_source_is_independent_of_selection_and_rejects_stale_revision() {
        let mut session = EditorSession::new("**한**\r\nend").unwrap();
        session.set_caret(anchor(12, Affinity::After));
        let source = PreparedSource::build(&session, &mut BlockCache::new()).unwrap();
        assert!(source.matches(&session));
        let syntax = source.data().parsed.syntax();
        assert!(!syntax.root().children().is_empty());
        let tree = syntax.root().children().as_ptr();
        let frame = LivePreviewFrame::from_source(
            &session,
            &source,
            &[],
            Arc::new(()),
            Policy::optimized(),
        )
        .unwrap();
        assert_eq!(frame.display_text(), "한\r\nend");

        session.set_caret(anchor(2, Affinity::After));
        assert!(source.matches(&session));
        let revealed = LivePreviewFrame::from_source(
            &session,
            &source,
            &[],
            Arc::new(()),
            Policy::optimized(),
        )
        .unwrap();
        assert_eq!(revealed.display_text(), "**한**\r\nend");
        assert_eq!(
            source.data().parsed.syntax().root().children().as_ptr(),
            tree
        );
        let fresh = LivePreviewFrame::build(
            &session,
            &mut BlockCache::new(),
            &[],
            Arc::new(()),
            Policy::optimized(),
        )
        .unwrap();
        assert_eq!(revealed.display_text(), fresh.display_text());
        for offset in [0, 2, 5, 7, 9, 12] {
            for affinity in [Affinity::Before, Affinity::After] {
                assert_eq!(
                    revealed.source_anchor_to_display(anchor(offset, affinity)),
                    fresh.source_anchor_to_display(anchor(offset, affinity))
                );
            }
        }
        session.handle(EditorInput::InsertText("x".into())).unwrap();
        assert!(!source.matches(&session));
        assert!(
            LivePreviewFrame::from_source(
                &session,
                &source,
                &[],
                Arc::new(()),
                Policy::optimized(),
            )
            .is_err()
        );
    }

    #[test]
    fn composition_overlay_error_invalidates_frame_before_old_key_retry() {
        for refresh_policy in [RefreshPolicy::baseline(), RefreshPolicy::optimized()] {
            let mut session = EditorSession::new("abc").unwrap();
            session.set_caret(anchor(3, Affinity::After));
            session.handle(EditorInput::ImeEnabled).unwrap();
            session
                .handle(EditorInput::ImePreedit {
                    text: "가".into(),
                    selection: None,
                })
                .unwrap();
            let mut state = LivePreviewState::with_policies(Policy::optimized(), refresh_policy);
            state.refresh(&session).unwrap();
            assert_eq!(state.display_text(), Some("abc가"));

            // Use a real shorter basis to make the valid preedit unrepresentable.
            let short = EditorSession::new("a").unwrap();
            let shorter = LivePreviewFrame::build(
                &short,
                &mut BlockCache::new(),
                &[],
                Arc::new(()),
                Policy::optimized(),
            )
            .unwrap();
            let current = state.frame.as_mut().unwrap();
            current.projection = shorter.projection;
            current.stops = shorter.stops;
            session
                .handle(EditorInput::ImePreedit {
                    text: "나".into(),
                    selection: None,
                })
                .unwrap();
            assert!(state.refresh(&session).is_err());
            assert!(state.frame().is_none());
            assert!(state.source.is_none());
            assert!(state.display_text().is_none());
            assert!(
                state
                    .source_anchor_to_display(&session, anchor(0, Affinity::Before))
                    .is_none()
            );

            // Returning to the old key must build anew rather than accept the
            // old key on a partially reconstructed display.
            session
                .handle(EditorInput::ImePreedit {
                    text: "가".into(),
                    selection: None,
                })
                .unwrap();
            assert!(state.refresh(&session).unwrap().changed());
            let expected = LivePreviewFrame::build(
                &session,
                &mut BlockCache::new(),
                &state.reservations,
                state.reservation_key.clone(),
                Policy::optimized(),
            )
            .unwrap();
            assert_eq!(state.display_text(), Some("abc가"));
            assert_eq!(state.display_text(), Some(expected.display_text()));
            assert_eq!(state.preedit_range(), expected.preedit_range());
            assert!(!state.refresh(&session).unwrap().changed());
        }
    }

    #[test]
    fn reservation_only_guard_rejects_changed_source_selection_and_composition() {
        let mut session = EditorSession::new("a\n\n![a](x)\n\nz").unwrap();
        session.set_caret(anchor(13, Affinity::After));
        let mut state = LivePreviewState::new();
        state.refresh(&session).unwrap();
        let range = TextRange::new(TextSize::new(3), TextSize::new(10)).unwrap();
        assert!(!state.frame().unwrap().reservation_only(
            &session,
            &state.reservations,
            &state.reservation_key
        ));
        state.set_widget_reservations(vec![WidgetBlockReservation::new(range, 2)]);
        assert!(state.frame().unwrap().reservation_only(
            &session,
            &state.reservations,
            &state.reservation_key
        ));
        session.set_caret(anchor(0, Affinity::Before));
        assert!(!state.frame().unwrap().reservation_only(
            &session,
            &state.reservations,
            &state.reservation_key
        ));
        session.set_caret(anchor(13, Affinity::After));
        session.handle(EditorInput::InsertText("x".into())).unwrap();
        assert!(!state.frame().unwrap().reservation_only(
            &session,
            &state.reservations,
            &state.reservation_key
        ));
    }

    #[test]
    fn reservation_identity_preserves_equal_reverts_and_rejects_changed_session_state() {
        use crate::anchor_layout::Policy;
        for policy in [Policy::baseline(), Policy::optimized()] {
            let mut session = EditorSession::new("a\n\n![a](x)\n\nz").unwrap();
            session.set_caret(anchor(13, Affinity::After));
            let range = TextRange::new(TextSize::new(3), TextSize::new(10)).unwrap();
            let a = WidgetBlockReservation::new(range, 2);
            let b = WidgetBlockReservation::new(range, 3);
            let mut state = LivePreviewState::with_policy(policy);
            state.set_widget_reservations(vec![a]);
            assert!(state.refresh(&session).unwrap().changed());
            assert!(!state.set_widget_reservations(vec![
                a,
                a,
                WidgetBlockReservation::new(range, 0)
            ]));
            assert!(!state.refresh(&session).unwrap().changed());
            assert!(state.set_widget_reservations(vec![b]));
            assert!(
                state
                    .source_anchor_to_display(&session, anchor(0, Affinity::Before))
                    .is_none()
            );
            assert!(state.set_widget_reservations(vec![a]));
            assert!(!state.refresh(&session).unwrap().changed());
            session.set_caret(anchor(0, Affinity::Before));
            assert!(
                state
                    .source_anchor_to_display(&session, anchor(0, Affinity::Before))
                    .is_none()
            );
            assert!(state.refresh(&session).unwrap().changed());
            session.handle(EditorInput::InsertText("x".into())).unwrap();
            assert!(state.widgets(&session).is_empty());
            assert!(state.refresh(&session).unwrap().changed());
        }
    }

    #[test]
    fn host_policies_agree_through_unicode_selection_composition_edit_and_undo() {
        fn agree(
            session: &EditorSession,
            baseline: &mut LivePreviewState,
            optimized: &mut LivePreviewState,
        ) {
            baseline.refresh(session).unwrap();
            optimized.refresh(session).unwrap();
            let reservations = baseline
                .widgets(session)
                .iter()
                .filter(|w| {
                    matches!(
                        w.kind(),
                        WidgetKind::Image
                            | WidgetKind::DisplayMath
                            | WidgetKind::Table
                            | WidgetKind::Callout
                    )
                })
                .map(|w| WidgetBlockReservation::new(w.source_range(), 2))
                .collect::<Vec<_>>();
            baseline.set_widget_reservations(reservations.clone());
            optimized.set_widget_reservations(reservations);
            baseline.refresh(session).unwrap();
            optimized.refresh(session).unwrap();
            assert_eq!(baseline.display_text(), optimized.display_text());
            let source = session.document().text();
            for offset in 0..=source.len() + 1 {
                if offset <= source.len() && !source.is_char_boundary(offset) {
                    continue;
                }
                for affinity in [Affinity::Before, Affinity::After] {
                    let a = anchor(u32::try_from(offset).unwrap(), affinity);
                    assert_eq!(
                        baseline.source_anchor_to_display(session, a),
                        optimized.source_anchor_to_display(session, a)
                    );
                }
            }
            for offset in 0..=baseline.display_text().unwrap().len() + 1 {
                for affinity in [Affinity::Before, Affinity::After] {
                    assert_eq!(
                        baseline.display_to_source_anchor(session, offset, affinity),
                        optimized.display_to_source_anchor(session, offset, affinity)
                    );
                }
            }
        }
        let source = "🙂 **한글**\n\n![a](x)\n\n> [!note] 메모\n> 본문\n";
        let mut session = EditorSession::new(source).unwrap();
        session.set_caret(anchor(
            u32::try_from(source.len()).unwrap(),
            Affinity::After,
        ));
        let mut baseline = LivePreviewState::with_policy(Policy::baseline());
        let mut optimized = LivePreviewState::with_policy(Policy::optimized());
        agree(&session, &mut baseline, &mut optimized);
        session.set_caret(anchor(5, Affinity::Before));
        agree(&session, &mut baseline, &mut optimized);
        session.handle(EditorInput::ImeEnabled).unwrap();
        session
            .handle(EditorInput::ImePreedit {
                text: "가🙂".into(),
                selection: Some(7..7),
            })
            .unwrap();
        agree(&session, &mut baseline, &mut optimized);
        session
            .handle(EditorInput::ImeCommit("가🙂".into()))
            .unwrap();
        agree(&session, &mut baseline, &mut optimized);
        session.handle(EditorInput::Undo).unwrap();
        agree(&session, &mut baseline, &mut optimized);
    }

    #[test]
    #[cfg(feature = "native-host-profiling")]
    fn native_reference_mapping_owns_baseline_overlay_when_display_bytes_match() {
        let source = "before\n\n![alt](image.png)\n\nafter";
        let mut session = EditorSession::new(source).unwrap();
        session.set_caret(anchor(
            u32::try_from(source.len()).unwrap(),
            Affinity::After,
        ));
        let start = source.find("![alt]").unwrap();
        let range = TextRange::new(
            TextSize::try_from_usize(start).unwrap(),
            TextSize::try_from_usize(start + "![alt](image.png)".len()).unwrap(),
        )
        .unwrap();
        let mut state = LivePreviewState::with_policy(Policy::optimized());
        state.set_widget_reservations(vec![WidgetBlockReservation::new(range, 3)]);
        state.refresh(&session).unwrap();
        let at_widget = Anchor::new(range.start(), Affinity::Before);
        let expected = state.source_anchor_to_display(&session, at_widget).unwrap();
        assert_eq!(expected, 8);
        let reference = state.native_reference_frame(&session).unwrap();
        let baseline_display = reference.display_text().to_owned();
        let frame = state.frame.as_mut().unwrap();
        let entry = &mut frame.reservation_overlay.entries[0];
        assert_eq!(
            frame.projection.text().as_bytes()[entry.projected_anchor - 1],
            b'\n'
        );
        entry.projected_anchor -= 1;
        entry.display.start -= 1;
        entry.display.end -= 1;
        let mut shifted = frame.projection.text().to_owned();
        shifted.insert_str(entry.projected_anchor, "\n\n\n");
        assert_eq!(
            shifted, baseline_display,
            "moving across LF preserves display bytes"
        );
        assert_eq!(frame.display_text, baseline_display);
        assert_ne!(
            state.source_anchor_to_display(&session, at_widget),
            Some(expected)
        );
        assert_eq!(
            state
                .native_reference_frame(&session)
                .unwrap()
                .display_text(),
            baseline_display
        );
        assert_eq!(
            reference.source_anchor_to_display(at_widget),
            Some(expected)
        );
        assert_eq!(
            state
                .native_reference_frame(&session)
                .unwrap()
                .source_anchor_to_display(at_widget),
            Some(expected)
        );
    }

    #[test]
    fn image_block_reservation_adds_layout_rows_without_changing_source_mapping() {
        let source = "before\n\n![alt](image.png)\n\nafter";
        let mut session = EditorSession::new(source).unwrap();
        session.set_caret(anchor(
            u32::try_from(source.len()).unwrap(),
            Affinity::After,
        ));

        let marker_start = source.find("![alt]").unwrap();
        let marker_end = marker_start + "![alt](image.png)".len();
        let range = TextRange::new(
            TextSize::try_from_usize(marker_start).unwrap(),
            TextSize::try_from_usize(marker_end).unwrap(),
        )
        .unwrap();

        let mut state = LivePreviewState::new();
        state.set_widget_reservations(vec![WidgetBlockReservation::new(range, 3)]);
        state.refresh(&session).unwrap();

        let frame = state.frame().unwrap();
        assert_eq!(
            frame.display_text().matches('\n').count(),
            frame.projection().text().matches('\n').count() + 3
        );

        let source_after = Anchor::new(
            TextSize::try_from_usize(source.len()).unwrap(),
            Affinity::After,
        );
        let projected_after =
            ProjectedSelectionEndpoint::from_source(frame.projection(), &frame.stops, source_after)
                .unwrap()
                .projected()
                .to_usize();
        assert_eq!(
            frame.source_anchor_to_display(source_after),
            Some(projected_after + 3)
        );

        let widget = frame
            .projection()
            .widgets()
            .iter()
            .find(|widget| widget.kind() == WidgetKind::Image)
            .unwrap();
        let reservation_start = widget.projected_range().start().to_usize();
        let hit = frame
            .display_to_source_anchor(reservation_start + 1, Affinity::After)
            .unwrap();
        assert!(
            hit.offset == range.start() || hit.offset == range.end(),
            "synthetic image rows must map back to the collapsed image source"
        );
    }

    #[test]
    fn obsidian_extension_widgets_reach_live_preview_frame() {
        let source = concat!(
            "> [!tip] Native callout\n",
            "> Body text.\n",
            "\n",
            "![[diagram.svg|Architecture]]\n",
        );
        let mut session = EditorSession::new(source).unwrap();
        session.set_caret(anchor(
            u32::try_from(source.len()).unwrap(),
            Affinity::After,
        ));

        let mut state = LivePreviewState::new();
        state.refresh(&session).unwrap();

        let widgets = state.widgets(&session);
        assert!(
            widgets
                .iter()
                .any(|widget| widget.kind() == WidgetKind::Callout),
            "LivePreviewState must scan Obsidian callouts before building the projection",
        );
        assert!(
            widgets
                .iter()
                .any(|widget| widget.kind() == WidgetKind::CustomEmbed),
            "LivePreviewState must scan standalone Obsidian embeds before building the projection",
        );
    }

    #[test]
    fn callout_block_reservation_adds_layout_rows_without_changing_source_mapping() {
        let source = concat!(
            "before\n\n",
            "> [!warning]- Custom title\n",
            "> Be careful.\n",
            "> Second line.\n",
            "\nafter",
        );
        let mut session = EditorSession::new(source).unwrap();
        session.set_caret(anchor(
            u32::try_from(source.len()).unwrap(),
            Affinity::After,
        ));

        let mut state = LivePreviewState::new();
        state.refresh(&session).unwrap();
        let range = state
            .frame()
            .unwrap()
            .projection()
            .widgets()
            .iter()
            .find(|widget| widget.kind() == WidgetKind::Callout)
            .expect("inactive callout widget")
            .source_range();

        assert!(state.set_widget_reservations(vec![WidgetBlockReservation::new(range, 3)]));
        state.refresh(&session).unwrap();

        let frame = state.frame().unwrap();
        assert_eq!(
            frame.display_text().matches('\n').count(),
            frame.projection().text().matches('\n').count() + 3,
            "native callout rows must reserve real layout lines so following text cannot overlap the card",
        );

        let source_after = Anchor::new(
            TextSize::try_from_usize(source.len()).unwrap(),
            Affinity::After,
        );
        let projected_after =
            ProjectedSelectionEndpoint::from_source(frame.projection(), &frame.stops, source_after)
                .unwrap()
                .projected()
                .to_usize();
        assert_eq!(
            frame.source_anchor_to_display(source_after),
            Some(projected_after + 3),
            "source positions after the callout must include the reserved native rows",
        );

        let widget = frame
            .projection()
            .widgets()
            .iter()
            .find(|widget| widget.kind() == WidgetKind::Callout)
            .unwrap();
        let reservation_start = widget.projected_range().start().to_usize();
        let hit = frame
            .display_to_source_anchor(reservation_start + 1, Affinity::After)
            .unwrap();
        assert!(
            hit.offset == range.start() || hit.offset == range.end(),
            "synthetic callout rows must map back to the collapsed callout source",
        );
    }

    #[test]
    fn table_block_reservation_adds_layout_rows_without_changing_source_mapping() {
        let source = concat!(
            "before\n\n",
            "| Name | Score |\n",
            "| :--- | ---: |\n",
            "| Ada | 42 |\n",
            "| Bob | 7 |\n",
            "\nafter",
        );
        let mut session = EditorSession::new(source).unwrap();
        session.set_caret(anchor(
            u32::try_from(source.len()).unwrap(),
            Affinity::After,
        ));

        let mut state = LivePreviewState::new();
        state.refresh(&session).unwrap();
        let range = state
            .frame()
            .unwrap()
            .projection()
            .widgets()
            .iter()
            .find(|widget| widget.kind() == WidgetKind::Table)
            .expect("inactive table widget")
            .source_range();

        assert!(state.set_widget_reservations(vec![WidgetBlockReservation::new(range, 2)]));
        state.refresh(&session).unwrap();

        let frame = state.frame().unwrap();
        assert_eq!(
            frame.display_text().matches('\n').count(),
            frame.projection().text().matches('\n').count() + 2,
            "native table rows must reserve real layout lines so following text cannot overlap the grid",
        );

        let source_after = Anchor::new(
            TextSize::try_from_usize(source.len()).unwrap(),
            Affinity::After,
        );
        let projected_after =
            ProjectedSelectionEndpoint::from_source(frame.projection(), &frame.stops, source_after)
                .unwrap()
                .projected()
                .to_usize();
        assert_eq!(
            frame.source_anchor_to_display(source_after),
            Some(projected_after + 2),
            "source positions after the table must include the reserved native rows",
        );

        let widget = frame
            .projection()
            .widgets()
            .iter()
            .find(|widget| widget.kind() == WidgetKind::Table)
            .unwrap();
        let reservation_start = widget.projected_range().start().to_usize();
        let hit = frame
            .display_to_source_anchor(reservation_start + 1, Affinity::After)
            .unwrap();
        assert!(
            hit.offset == range.start() || hit.offset == range.end(),
            "synthetic table rows must map back to the collapsed table source",
        );
    }

    #[test]
    fn adding_table_reservation_produces_reflow_offsets_for_same_source_anchor() {
        let source = concat!(
            "before\n\n",
            "| Name | Score |\n",
            "| --- | ---: |\n",
            "| Ada | 42 |\n",
            "\nafter",
        );
        let mut session = EditorSession::new(source).unwrap();
        session.set_caret(anchor(
            u32::try_from(source.len()).unwrap(),
            Affinity::After,
        ));

        let mut state = LivePreviewState::new();
        state.refresh(&session).unwrap();
        let before = state
            .display_caret_offset(&session)
            .expect("caret before reservation");
        let range = state
            .frame()
            .unwrap()
            .projection()
            .widgets()
            .iter()
            .find(|widget| widget.kind() == WidgetKind::Table)
            .expect("inactive table widget")
            .source_range();

        assert!(state.set_widget_reservations(vec![WidgetBlockReservation::new(range, 2)]));
        let refresh = state.refresh(&session).unwrap();
        let reflow = refresh.reflow().expect("table reservation reflow");

        assert_eq!(reflow.before_display_offset(), before);
        assert_eq!(
            reflow.after_display_offset(),
            before + 2,
            "table reservation must participate in reflow just like image/math block reservations",
        );
    }

    #[test]
    fn adding_image_reservation_produces_reflow_offsets_for_same_source_anchor() {
        let source = "before\n\n![alt](image.png)\n\nafter";
        let mut session = EditorSession::new(source).unwrap();
        session.set_caret(anchor(
            u32::try_from(source.len()).unwrap(),
            Affinity::After,
        ));

        let marker_start = source.find("![alt]").unwrap();
        let marker_end = marker_start + "![alt](image.png)".len();
        let range = TextRange::new(
            TextSize::try_from_usize(marker_start).unwrap(),
            TextSize::try_from_usize(marker_end).unwrap(),
        )
        .unwrap();

        let mut state = LivePreviewState::new();
        state.refresh(&session).unwrap();
        let before = state
            .display_caret_offset(&session)
            .expect("caret before reservation");

        assert!(state.set_widget_reservations(vec![WidgetBlockReservation::new(range, 4,)]));
        let refresh = state.refresh(&session).unwrap();
        let reflow = refresh.reflow().expect("reservation reflow");

        assert_eq!(reflow.before_display_offset(), before);
        assert_eq!(reflow.after_display_offset(), before + 4);
    }

    #[test]
    fn inactive_markers_are_concealed_in_native_display_frame() {
        let mut session = EditorSession::new("**bold** tail").unwrap();
        session.set_caret(anchor(13, Affinity::After));

        let mut state = LivePreviewState::new();
        assert!(state.refresh(&session).unwrap().changed());

        let frame = state.frame().unwrap();
        assert_eq!(frame.display_text(), "bold tail");
        assert_eq!(frame.projection().text(), "bold tail");
    }

    #[test]
    fn caret_reveals_the_markdown_group_being_edited() {
        let mut session = EditorSession::new("**bold** tail").unwrap();
        session.set_caret(anchor(3, Affinity::After));

        let mut state = LivePreviewState::new();
        state.refresh(&session).unwrap();

        assert_eq!(state.frame().unwrap().display_text(), "**bold** tail");
    }

    #[test]
    fn collapsed_boundary_round_trips_through_native_mapping() {
        let mut session = EditorSession::new("**bold** tail").unwrap();
        session.set_caret(anchor(13, Affinity::After));

        let mut state = LivePreviewState::new();
        state.refresh(&session).unwrap();

        let opening_content_edge = anchor(2, Affinity::After);
        let display = state
            .source_anchor_to_display(&session, opening_content_edge)
            .unwrap();
        assert_eq!(display, 0);
        assert_eq!(
            state
                .display_to_source_anchor(&session, display, Affinity::After)
                .unwrap(),
            opening_content_edge
        );
    }

    #[test]
    fn ime_preedit_is_overlaid_on_projected_text_without_mutating_source() {
        let mut session = EditorSession::new("**bold** tail").unwrap();
        session.set_caret(anchor(4, Affinity::After));
        session.handle(EditorInput::ImeEnabled).unwrap();
        session
            .handle(EditorInput::ImePreedit {
                text: "한".to_owned(),
                selection: Some("한".len().."한".len()),
            })
            .unwrap();

        let mut state = LivePreviewState::new();
        state.refresh(&session).unwrap();

        let frame = state.frame().unwrap();
        assert_eq!(session.document().text(), "**bold** tail");
        assert_eq!(frame.display_text(), "**bo한ld** tail");
        assert_eq!(frame.preedit_range(), Some(4..7));
        assert_eq!(frame.display_caret_offset(&session), Some(7));
    }

    #[test]
    fn ime_preedit_keeps_the_precomposition_projection_stable() {
        let mut session = EditorSession::new("**bold**\nplain").unwrap();
        session.set_caret(anchor(14, Affinity::After));

        let mut state = LivePreviewState::new();
        state.refresh(&session).unwrap();
        let projection_before = state.frame().unwrap().projection().text().to_owned();
        assert_eq!(projection_before, "bold\nplain");

        session.handle(EditorInput::ImeEnabled).unwrap();
        session
            .handle(EditorInput::ImePreedit {
                text: "한".to_owned(),
                selection: Some("한".len().."한".len()),
            })
            .unwrap();

        state.refresh(&session).unwrap();
        let frame = state.frame().unwrap();

        assert_eq!(frame.projection().text(), projection_before);
        assert_eq!(frame.display_text(), "bold\nplain한");
        assert_eq!(session.document().text(), "**bold**\nplain");
    }

    #[test]
    fn projected_caret_fallback_crosses_line_boundaries() {
        let mut session = EditorSession::new("first\nsecond").unwrap();
        session.set_caret(anchor(5, Affinity::After));

        let mut state = LivePreviewState::new();
        state.refresh(&session).unwrap();

        let next = state
            .move_source_caret(
                &session,
                session.selections().primary().head,
                CaretDirection::Forward,
            )
            .unwrap();
        assert_eq!(next.offset.to_usize(), 6);

        session.set_caret(next);
        state.refresh(&session).unwrap();
        let previous = state
            .move_source_caret(
                &session,
                session.selections().primary().head,
                CaretDirection::Backward,
            )
            .unwrap();
        assert_eq!(previous.offset.to_usize(), 5);
    }

    #[test]
    fn frame_refreshes_when_only_reveal_context_changes() {
        let mut session = EditorSession::new("**bold** tail").unwrap();
        session.set_caret(anchor(13, Affinity::After));

        let mut state = LivePreviewState::new();
        assert!(state.refresh(&session).unwrap().changed());
        assert!(!state.refresh(&session).unwrap().changed());
        assert_eq!(state.frame().unwrap().display_text(), "bold tail");

        session.set_caret(anchor(3, Affinity::After));
        assert!(state.refresh(&session).unwrap().changed());
        assert_eq!(state.frame().unwrap().display_text(), "**bold** tail");
    }

    #[test]
    fn refresh_exposes_same_source_reflow_across_reveal_change() {
        let mut session = EditorSession::new("**bold** tail").unwrap();
        session.set_caret(anchor(13, Affinity::After));

        let mut state = LivePreviewState::new();
        state.refresh(&session).unwrap();
        assert_eq!(state.frame().unwrap().display_text(), "bold tail");

        session.set_caret(anchor(3, Affinity::After));
        let refresh = state.refresh(&session).unwrap();
        let reflow = refresh
            .reflow()
            .expect("same-revision reveal should reflow");

        assert_eq!(reflow.anchor().before_source(), anchor(3, Affinity::After));
        assert_eq!(reflow.before_display_offset(), 1);
        assert_eq!(reflow.after_display_offset(), 3);
    }

    #[test]
    fn composition_overlay_preserves_offsets_after_preedit() {
        let overlay = CompositionOverlay {
            reserved: 2..5,
            display: 2..8,
        };

        assert_eq!(overlay.reserved_to_display(7, Affinity::After), Some(10));
        assert_eq!(overlay.display_to_reserved(10, Affinity::After), Some(7));
    }
}

#[cfg(test)]
mod paragraph_edit_tests {
    use super::*;
    use mdedit_core::{Affinity, Anchor, TextSize};
    use mdedit_input::{EditorInput, EditorSession};

    fn prepare(text: &str, insertion: &str) -> (EditorSession, LivePreviewState, BlockCache) {
        let index = text.find('¦').unwrap();
        let mut session = EditorSession::new(&text.replace('¦', "")).unwrap();
        session.set_caret(Anchor::new(
            TextSize::try_from_usize(index).unwrap(),
            Affinity::After,
        ));
        let mut state = LivePreviewState::new();
        state.refresh(&session).unwrap();
        let previous = state.block_cache.clone();
        session
            .handle(EditorInput::InsertText(insertion.into()))
            .unwrap();
        (session, state, previous)
    }

    fn check(
        session: &EditorSession,
        state: &mut LivePreviewState,
        cache: &mut BlockCache,
        reuse: bool,
    ) {
        let before = state
            .source
            .as_ref()
            .unwrap()
            .data()
            .parsed
            .syntax()
            .root()
            .children()
            .as_ptr();
        state.refresh(session).unwrap();
        let actual = state.source.as_ref().unwrap().data();
        let full = PreparedSource::build(session, cache).unwrap();
        let reference = full.data();
        assert_eq!(actual.parsed.syntax(), reference.parsed.syntax());
        assert_eq!(
            actual.parsed.document().text(),
            reference.parsed.document().text()
        );
        assert_eq!(
            actual.extensions().matches(),
            reference.extensions().matches()
        );
        assert_eq!(
            actual.extensions().issues(),
            reference.extensions().issues()
        );
        assert_eq!(actual.blocks, reference.blocks);
        assert_eq!(actual.delimiters(), reference.delimiters());
        if reuse {
            assert!(actual.local_parse_bytes.is_some());
            assert_eq!(
                actual.parsed.syntax().root().children().as_ptr(),
                before,
                "must retain the owned syntax tree"
            );
        }
        let baseline = LivePreviewFrame::from_source(
            session,
            &full,
            &state.reservations,
            state.reservation_key.clone(),
            state.policy,
        )
        .unwrap();
        let frame = state.frame().unwrap();
        assert_eq!(frame.display_text(), baseline.display_text());
        assert_eq!(frame.preedit_range(), baseline.preedit_range());
        assert_eq!(
            frame.display_caret_offset(session),
            baseline.display_caret_offset(session)
        );
        assert_eq!(frame.stops.stops(), baseline.stops.stops());
        assert_eq!(frame.projection, baseline.projection);
        for (i, _) in session
            .document()
            .text()
            .char_indices()
            .chain([(actual.parsed.document().len().unwrap().to_usize(), '\0')])
        {
            for affinity in [Affinity::Before, Affinity::After] {
                let anchor = Anchor::new(TextSize::try_from_usize(i).unwrap(), affinity);
                assert_eq!(
                    frame.source_anchor_to_display(anchor),
                    baseline.source_anchor_to_display(anchor)
                );
            }
        }
        for i in 0..=frame.display_text().len() {
            for affinity in [Affinity::Before, Affinity::After] {
                assert_eq!(
                    frame.display_to_source_anchor(i, affinity),
                    baseline.display_to_source_anchor(i, affinity)
                );
            }
        }
    }

    #[test]
    fn prefix_edits_reuse_the_obsidian_scan_with_exact_suffix_metadata() {
        use mdedit_core::DeleteDirection;
        for (source, insert) in [
            (
                "# Heading\r\n\r\nPlain ¦**bold** and *emphasis* with 한글😀 [[note]].\r\n\r\n- [ ] task\r\n\r\n> [!note] Title\r\n> body **text**\r\n",
                "한",
            ),
            (
                "%%start%%\n\nPlain ¦![[wiki]] [[second]]\n\n==after== ^id\n\n%%tail%%",
                "abc ",
            ),
            (
                "Plain ¦[[target]]\n\n`[[protected]]` [[inline]]\n\n%%[[conflict]]%%",
                "中文",
            ),
            (
                "Plain ¦[[wiki]] [[wiki]]\n\n$$[[x]]$$\n\n> [!INFO]+ Title",
                "はしる",
            ),
            ("Plain ¦[[a]] *abc*\n\n%%unclosed", " "),
            ("Hello, world ¦_word_ [[doc]]\n\n%%[[conflict]]%%", "x"),
            ("안녕. 다음 ¦**굵게** ![[그림]]", "한"),
            ("日本語。次の文 ¦[[別]]\r\n\r\n> [!tip] 見出し", "字"),
            ("你好，世界 ¦[[文档]]\n\n%%[[conflict]]%%", "汉"),
            ("Wait?! ¦[[wiki]]", "x"),
            ("Ready!¦![[wiki]]", "x"),
        ] {
            let (mut session, mut state, mut cache) = prepare(source, insert);
            let previous = state
                .source
                .as_ref()
                .unwrap()
                .data()
                .scanners
                .configuration_id();
            check(&session, &mut state, &mut cache, true);
            assert_eq!(
                state
                    .source
                    .as_ref()
                    .unwrap()
                    .data()
                    .scanners
                    .configuration_id(),
                previous
            );
            for input in [
                EditorInput::Delete(DeleteDirection::Backward),
                EditorInput::Undo,
                EditorInput::Redo,
            ] {
                session.handle(input).unwrap();
                check(&session, &mut state, &mut cache, true);
                assert_eq!(
                    state
                        .source
                        .as_ref()
                        .unwrap()
                        .data()
                        .scanners
                        .configuration_id(),
                    previous
                );
            }
        }
    }

    #[test]
    fn editing_between_bang_and_wiki_opener_rescans_in_both_directions() {
        use mdedit_core::DeleteDirection;
        for source in [
            "See !¦[[doc]] [[second]]",
            "See !!¦[[doc]]\r\n\r\n%%[[clash]]%%",
            "%%begin\n\nSee !¦[[doc]]\n\nend%%",
        ] {
            let (mut session, mut state, mut cache) = prepare(source, "한");
            for input in [
                None,
                Some(EditorInput::Delete(DeleteDirection::Backward)),
                Some(EditorInput::Undo),
                Some(EditorInput::Redo),
            ] {
                if let Some(input) = input {
                    session.handle(input).unwrap();
                }
                let previous = state
                    .source
                    .as_ref()
                    .unwrap()
                    .data()
                    .scanners
                    .configuration_id();
                check(&session, &mut state, &mut cache, true);
                assert_ne!(
                    state
                        .source
                        .as_ref()
                        .unwrap()
                        .data()
                        .scanners
                        .configuration_id(),
                    previous
                );
            }
        }
    }

    #[test]
    fn sentence_punctuation_edits_match_full_refresh_in_both_directions() {
        use mdedit_core::DeleteDirection;
        for (line, punctuation) in [
            ("Plain¦_word_ [[note]]", "."),
            ("A sentence¦ **strong** [[note]]", ","),
            ("Question¦***nested***", "?"),
            ("문장¦ **강조** [[문서]]", "。"),
            ("日本語¦ _語句_ [[ノート]]", "、"),
            ("中文¦ **强调** [[文档]]", "，"),
            ("한국어¦[[문서]]", "．"),
            ("驚いた¦~~取消~~", "！"),
            ("你好¦[[文档]]", "？"),
            ("Plain¦.", "x"),
            ("文末¦。", "字"),
            ("中文¦，**强调**", "字"),
            ("Plain a¦*。字* tail", "."),
        ] {
            for gap in ["\n\n", "\r\n\r\n"] {
                let doc = format!(
                    "# Head{gap}{line}{gap}> [!note] Title\n> **bold**{gap}\
                     - [ ] task{gap}![image](asset){gap}**End**"
                );
                let (mut session, mut state, mut cache) = prepare(&doc, punctuation);
                let scan = state
                    .source
                    .as_ref()
                    .unwrap()
                    .data()
                    .scanners
                    .configuration_id();
                for input in [
                    None,
                    Some(EditorInput::Delete(DeleteDirection::Backward)),
                    Some(EditorInput::Undo),
                    Some(EditorInput::Redo),
                ] {
                    if let Some(input) = input {
                        session.handle(input).unwrap();
                    }
                    check(&session, &mut state, &mut cache, true);
                    assert_eq!(
                        state
                            .source
                            .as_ref()
                            .unwrap()
                            .data()
                            .scanners
                            .configuration_id(),
                        scan,
                        "{line:?} {punctuation:?}"
                    );
                    #[cfg(not(feature = "edit-cost-profiling"))]
                    assert!(reused(&state), "{line:?} {punctuation:?}");
                }
            }
        }
    }

    #[test]
    fn punctuation_between_bang_and_wiki_opener_invalidates_the_scan_in_both_directions() {
        use mdedit_core::DeleteDirection;
        for punctuation in [",", "。", "！"] {
            let (mut session, mut state, mut cache) =
                prepare("See !¦[[doc]] [[next]]\r\n\r\n%%[[clash]]%%", punctuation);
            for (input, expected_embed) in [
                (None, false),
                (Some(EditorInput::Delete(DeleteDirection::Backward)), true),
                (Some(EditorInput::Undo), false),
                (Some(EditorInput::Redo), true),
            ] {
                if let Some(input) = input {
                    session.handle(input).unwrap();
                }
                let previous = state
                    .source
                    .as_ref()
                    .unwrap()
                    .data()
                    .scanners
                    .configuration_id();
                check(&session, &mut state, &mut cache, true);
                let source = state.source.as_ref().unwrap().data();
                assert_ne!(source.scanners.configuration_id(), previous);
                assert_eq!(
                    source.extensions().matches()[0].attribute("embed"),
                    Some(if expected_embed { "true" } else { "false" }),
                    "{punctuation:?}"
                );
                #[cfg(not(feature = "edit-cost-profiling"))]
                assert!(!reused(&state), "{punctuation:?}");
            }
        }
    }

    #[test]
    fn punctuation_replacement_rechecks_local_emphasis_and_right_context() {
        use mdedit_core::SelectionRange;
        for (prefix, removed, added, suffix) in [
            ("Plain", ",", "字", "_word_ [[wiki]]"),
            ("日本語", "旧", "新", "、次の語 *強調*"),
        ] {
            let original = format!(
                "{prefix}{removed}{suffix}

![a](img)

~~suffix~~"
            );
            let updated = format!(
                "{prefix}{added}{suffix}

![a](img)

~~suffix~~"
            );
            let mut session = EditorSession::new(&original).unwrap();
            let start = TextSize::try_from_usize(prefix.len()).unwrap();
            let end = TextSize::try_from_usize(prefix.len() + removed.len()).unwrap();
            session.set_selection(
                SelectionSet::new(
                    vec![SelectionRange {
                        anchor: Anchor::new(start, Affinity::Before),
                        head: Anchor::new(end, Affinity::After),
                    }],
                    0,
                )
                .unwrap(),
            );
            let mut state = LivePreviewState::new();
            state.refresh(&session).unwrap();
            let mut cache = state.block_cache.clone();
            for (input, expected, local) in [
                (EditorInput::InsertText(added.into()), &updated, true),
                (EditorInput::Undo, &original, false),
                (EditorInput::Redo, &updated, true),
            ] {
                session.handle(input).unwrap();
                check(&session, &mut state, &mut cache, local);
                assert_eq!(session.document().text(), *expected);
            }
        }
    }

    #[test]
    fn overlapping_comments_and_invalidated_registry_get_a_fresh_scan() {
        for (source, invalidate) in [
            ("%%before\n\nPlain ¦[[wiki]]\n\nafter%%", false),
            ("%%before\n\nPlain ¦[[wiki]]\n\n`after` %%", false),
            ("Plain ¦[[wiki]]", true),
        ] {
            let (session, mut state, mut cache) = prepare(source, "abc");
            let scanners = &mut state
                .source
                .as_mut()
                .unwrap()
                .artifacts
                .as_mut()
                .unwrap()
                .scanners;
            if invalidate {
                scanners.invalidate_configuration();
            }
            let previous = scanners.configuration_id();
            check(&session, &mut state, &mut cache, true);
            assert_ne!(
                state
                    .source
                    .as_ref()
                    .unwrap()
                    .data()
                    .scanners
                    .configuration_id(),
                previous
            );
        }
    }

    #[cfg(not(feature = "edit-cost-profiling"))]
    #[test]
    fn source_text_sharing_ends_when_the_frame_is_published() {
        let (session, mut state, _) = prepare("Plain ¦**bold** [[note]]", "한");
        let owns_text = |state: &LivePreviewState| {
            matches!(
                state
                    .source
                    .as_ref()
                    .unwrap()
                    .data()
                    .parsed
                    .document()
                    .text_view(),
                std::borrow::Cow::Owned(_)
            )
        };
        assert!(owns_text(&state));
        state.refresh(&session).unwrap();
        assert!(owns_text(&state));
    }

    #[cfg(not(feature = "edit-cost-profiling"))]
    fn reused(state: &LivePreviewState) -> bool {
        state.frame().unwrap().projection_cache.reused_paragraph()
    }

    #[cfg(not(feature = "edit-cost-profiling"))]
    #[test]
    fn projection_splice_matches_both_biases_with_local_reveal_and_rebased_widgets() {
        // Opening/closing _word_ may remove/add a reveal group, changing all
        // later group ordinals. Duplicate siblings deliberately exercise FIFO.
        for (line, insertion) in [
            ("Plain \u{a6}_word_ [[n]]", "x"),
            ("Plain\u{a6}_word_ [[n]]", " "),
            ("Hi, there \u{a6}***nested*** and ~~strike~~", "\u{d55c}"),
            (
                "Hello. \u{a6}**strong** and *emphasis* [[note]]",
                "\u{8d70}\u{308b}",
            ),
            ("Hello, \u{a6}**strong**", "\u{4e2d}\u{6587}"),
            ("Plain\u{a6}", "2"),
        ] {
            for gap in ["\n\n", "\r\n\r\n"] {
                let doc = format!(
                    "# title{gap}![alt](img){gap}Plain{gap}{line}{gap}Plain{gap}\
                     > [!note] Title\n> body **strong**{gap}- [ ] item{gap}\
                     A | B\n- | -\n1 | 2{gap}$$\nx^2\n$${gap}---{gap}\
                     ![[note]]{gap}## same ##{gap}## same ##{gap}***end***"
                );
                let (mut session, mut state, mut cache) = prepare(&doc, insertion);
                let reservation = state.frame().unwrap().projection.widgets()[0].source_range();
                state.set_widget_reservations(vec![WidgetBlockReservation::new(reservation, 2)]);
                check(&session, &mut state, &mut cache, true);
                assert!(reused(&state), "{line:?} {gap:?}");
                for event in [EditorInput::Undo, EditorInput::Redo] {
                    session.handle(event).unwrap();
                    check(&session, &mut state, &mut cache, true);
                    assert!(reused(&state), "{line:?} {gap:?}");
                }
            }
        }
    }

    #[cfg(not(feature = "edit-cost-profiling"))]
    #[test]
    fn projection_splice_rejects_new_scan_and_editor_wide_reveals() {
        for (text, insert) in [
            ("Aa!\u{a6}[[embed]]\n\n---", "x"),
            ("Plain \u{a6}**bold**\n\n[x]: /url", "z"),
            ("Plain \u{a6}word\n\n***end***", "*"),
        ] {
            let (session, mut state, mut cache) = prepare(text, insert);
            check(&session, &mut state, &mut cache, false);
            assert!(!reused(&state));
        }
        let (mut session, mut state, mut cache) = prepare("Plain \u{a6}word\n\n**end**", "x");
        check(&session, &mut state, &mut cache, true);
        assert!(reused(&state));
        session.set_caret(Anchor::new(TextSize::new(15), Affinity::After));
        check(&session, &mut state, &mut cache, false);
        assert!(!reused(&state));
    }

    #[cfg(not(feature = "edit-cost-profiling"))]
    #[test]
    fn projection_splice_cannot_reuse_a_different_document_with_matching_revision_and_length() {
        let (_, mut other, _) = prepare("Plain \u{a6}word\n\n**abc**", "x");
        let (session, mut state, mut cache) = prepare("Plain \u{a6}word\n\n**xyz**", "x");
        let foreign = other.frame.take().unwrap();
        let previous = state.frame().unwrap();
        assert_eq!(foreign.revision, previous.revision);
        assert_eq!(
            foreign.projection.source_len(),
            previous.projection.source_len()
        );
        assert_eq!(foreign.selections, previous.selections);
        assert_ne!(foreign.display_text(), previous.display_text());
        // The local parser can still prove the edit against the right source.
        // The frame, however, belongs to another source and cannot be spliced.
        let weak = Arc::downgrade(&foreign.projection);
        let _cache_copy = foreign.projection_cache.clone();
        state.frame = Some(foreign);
        check(&session, &mut state, &mut cache, true);
        assert!(!reused(&state));
        assert!(
            weak.upgrade().is_none(),
            "the cache must not retain an old frame"
        );
    }

    #[cfg(not(feature = "edit-cost-profiling"))]
    #[test]
    fn caret_gap_reuses_projection_with_matching_reflow_and_following_edit() {
        for word in [
            "Plain",
            "한글입력",
            "日本語入力",
            "中文输入",
            "a🙂b\u{301}c",
        ] {
            let prefix = "![photo](sample)\r\n\r\n";
            let text =
                format!("{prefix}{word} **bold** and [[note]]\r\n\r\n> [!note] outside\r\n> line");
            let mut session = EditorSession::new(&text).unwrap();
            let pos = |index, affinity| {
                Anchor::new(
                    TextSize::try_from_usize(
                        prefix.len() + word.char_indices().nth(index).unwrap().0,
                    )
                    .unwrap(),
                    affinity,
                )
            };
            session.set_caret(pos(1, Affinity::After));
            let mut state = LivePreviewState::new();
            state.refresh(&session).unwrap();
            let widget = state.frame().unwrap().projection.widgets()[0].source_range();
            state.set_widget_reservations(vec![WidgetBlockReservation::new(widget, 2)]);
            state.refresh(&session).unwrap();
            let mut cache = state.block_cache.clone();
            let first = state.frame().unwrap();
            let projection = first.projection.clone();
            let stops = first.stops.stops().as_ptr();
            let display = first.display_text.as_ptr();
            for head in [pos(2, Affinity::After), pos(1, Affinity::Before)] {
                session.set_caret(head);
                let old = state.frame().unwrap();
                let fresh = LivePreviewFrame::build(
                    &session,
                    &mut cache.clone(),
                    &state.reservations,
                    state.reservation_key.clone(),
                    state.policy,
                )
                .unwrap();
                let expected = old.reflow_to(&fresh, head).unwrap();
                let refresh = state.refresh(&session).unwrap();
                assert!(refresh.changed());
                let actual = refresh.reflow().unwrap();
                assert_eq!(actual.anchor(), expected.anchor());
                assert_eq!(
                    actual.before_display_offset(),
                    expected.before_display_offset()
                );
                assert_eq!(
                    actual.after_display_offset(),
                    expected.after_display_offset()
                );
                assert!(!state.refresh(&session).unwrap().changed());
                check(&session, &mut state, &mut cache, false);
                let current = state.frame().unwrap();
                assert!(Arc::ptr_eq(&current.projection, &projection), "{word}");
                assert_eq!(current.stops.stops().as_ptr(), stops);
                assert_eq!(current.display_text.as_ptr(), display);
            }
            if word == "Plain" {
                session.handle(EditorInput::InsertText("x".into())).unwrap();
                check(&session, &mut state, &mut cache, true);
                assert!(reused(&state));
            }
        }
    }

    #[cfg(not(feature = "edit-cost-profiling"))]
    #[test]
    fn caret_gap_falls_back_at_markup_active_widget_and_foreign_source() {
        for (text, from, to) in [
            ("Plain **bold** range", 4, 6),
            ("Plain **bold** range", 7, 4),
            ("![[embedded]]\n\nPlain", 4, 16),
            ("![alt](url)\n\nPlain", 4, 15),
            ("$$\nx^2\n$$\n\nPlain", 4, 13),
            ("> [!note] Title\n> body\n\nPlain", 12, 26),
            ("# heading\n\nPlain", 4, 13),
        ] {
            let mut session = EditorSession::new(text).unwrap();
            session.set_caret(Anchor::new(TextSize::new(from), Affinity::Before));
            let mut state = LivePreviewState::new();
            state.refresh(&session).unwrap();
            let first = state.frame().unwrap().projection.clone();
            let mut cache = state.block_cache.clone();
            session.set_caret(Anchor::new(TextSize::new(to), Affinity::After));
            check(&session, &mut state, &mut cache, false);
            assert!(!Arc::ptr_eq(&state.frame().unwrap().projection, &first));
        }
        let mut one = EditorSession::new("Plain **abc**").unwrap();
        let mut two = EditorSession::new("Plain **xyz**").unwrap();
        one.set_caret(Anchor::new(TextSize::new(2), Affinity::Before));
        two.set_caret(Anchor::new(TextSize::new(3), Affinity::After));
        let mut state = LivePreviewState::new();
        state.refresh(&one).unwrap();
        let mut cache = state.block_cache.clone();
        check(&two, &mut state, &mut cache, false);
        assert_eq!(state.display_text(), Some("Plain xyz"));
    }

    #[cfg(not(feature = "edit-cost-profiling"))]
    #[test]
    fn caret_gap_requires_unchanged_reservations_scanner_and_single_caret() {
        use mdedit_core::SelectionRange;
        let at = |i| Anchor::new(TextSize::new(i), Affinity::After);
        let mut session = EditorSession::new("Plain text\n\n![photo](image)").unwrap();
        session.set_caret(at(2));
        let mut state = LivePreviewState::new();
        state.refresh(&session).unwrap();
        let first = state.frame().unwrap().projection.clone();
        let image = first.widgets()[0].source_range();
        let mut cache = state.block_cache.clone();
        session.set_caret(at(3));
        state.set_widget_reservations(vec![WidgetBlockReservation::new(image, 2)]);
        check(&session, &mut state, &mut cache, false);
        assert!(!Arc::ptr_eq(&first, &state.frame().unwrap().projection));

        session.set_selection(
            SelectionSet::new(
                vec![SelectionRange {
                    anchor: at(3),
                    head: at(4),
                }],
                0,
            )
            .unwrap(),
        );
        check(&session, &mut state, &mut cache, false);
        let selected = state.frame().unwrap().projection.clone();
        session.set_caret(at(4));
        check(&session, &mut state, &mut cache, false);
        assert!(!Arc::ptr_eq(&selected, &state.frame().unwrap().projection));

        session.handle(EditorInput::ImeEnabled).unwrap();
        session
            .handle(EditorInput::ImePreedit {
                text: "\u{d55c}".into(),
                selection: None,
            })
            .unwrap();
        check(&session, &mut state, &mut cache, false);
        session.handle(EditorInput::ImeDisabled).unwrap();
        session.set_caret(at(5));
        check(&session, &mut state, &mut cache, false);
        state
            .source
            .as_mut()
            .unwrap()
            .artifacts
            .as_mut()
            .unwrap()
            .scanners
            .invalidate_configuration();
        session.set_caret(at(3));
        assert!(
            state
                .refresh(&session)
                .unwrap_err()
                .contains("configuration")
        );
        assert!(state.frame().is_none());
    }

    #[test]
    fn paragraph_edit_reuses_tree_but_matches_fresh_source_and_frame() {
        for text in [
            "첫¦문장 🙂",
            "intro\n\nPlain ¦**bold** and *emphasis* with 한글🙂 [[note]].\n\n![x](img)\n\n> [!NOTE]\n> **다음**\n",
            "# 제목\r\n\r\nPlain ¦**bold** and *emphasis* with 한글🙂 [[note]].\r\n\r\n- [ ] item\r\n\r\n|A|B|\r\n|-|-|\r\n|1|2|\r\n\r\n$$\r\nx^2\r\n$$\r\n\r\n```rs\r\nbody\r\n```\r\n",
            "Plain\n\nPlain¦\n\nPlain\n\nPlain\n\nPlain",
            "%% before\n\nPlain ¦**a**\n\nafter %%\n\n==한글==",
            "before\n\nPlain ¦***a***b**c**\n\nafter",
        ] {
            let (session, mut state, mut cache) = prepare(text, "한글");
            check(&session, &mut state, &mut cache, true);
        }
    }

    #[test]
    fn ordinary_multilingual_edits_match_full_refresh_in_both_directions() {
        use mdedit_core::DeleteDirection;
        for (text, inserted) in [
            ("Plain 123¦**bold** [[note]]", "abc 42"),
            ("Plain¦_word_", " "),
            ("日本語の¦入力 *強調*", "カレーを"),
            ("中文¦文本 [[文档]]", "简体漢字"),
            ("한글¦입력", "테스트"),
        ] {
            let doc =
                format!("# 前\r\n\r\n{text}\r\n\r\n- [ ] task\r\n\r\n![x](img)\r\n\r\n**뒤**");
            let (mut session, mut state, mut cache) = prepare(&doc, inserted);
            check(&session, &mut state, &mut cache, true);
            for input in [
                EditorInput::Delete(DeleteDirection::Backward),
                EditorInput::Undo,
                EditorInput::Redo,
            ] {
                session.handle(input).unwrap();
                check(&session, &mut state, &mut cache, true);
            }
        }
        let (mut session, mut state, mut cache) = prepare("Plain ¦文**x**\n\n# next", "2");
        check(&session, &mut state, &mut cache, true);
        session
            .handle(EditorInput::Delete(DeleteDirection::Forward))
            .unwrap();
        check(&session, &mut state, &mut cache, true);
    }

    #[test]
    fn ime_candidate_selection_replacement_matches_full_refresh() {
        use mdedit_core::SelectionRange;
        for (old, candidate, reuse) in [
            ("かな", "仮名", true),
            ("はしる", "走る", true),
            ("中文", "简体中文", true),
            ("beijing", "北京", true),
            ("korean", "한국어", true),
            ("**word**", "word", false),
            ("old\r\n\r\nnew", "new", false),
            ("文\u{fe00}", "新", false),
            ("か\u{3099}", "が", false),
            ("a", "b\u{0308}", false),
        ] {
            let source = format!("Plain {old} _em_ [[wiki]]\r\n\r\n![a](img)\r\n\r\n- [x] item");
            let mut session = EditorSession::new(&source).unwrap();
            let start = TextSize::new(6);
            let end = TextSize::try_from_usize(6 + old.len()).unwrap();
            session.set_selection(
                SelectionSet::new(
                    vec![SelectionRange {
                        anchor: Anchor::new(end, Affinity::After),
                        head: Anchor::new(start, Affinity::Before),
                    }],
                    0,
                )
                .unwrap(),
            );
            let mut state = LivePreviewState::new();
            session.handle(EditorInput::ImeEnabled).unwrap();
            session
                .handle(EditorInput::ImePreedit {
                    text: candidate.to_owned(),
                    selection: Some(0..candidate.len()),
                })
                .unwrap();
            state.refresh(&session).unwrap();
            let mut cache = state.block_cache.clone();
            session
                .handle(EditorInput::ImeCommit(candidate.to_owned()))
                .unwrap();
            check(&session, &mut state, &mut cache, reuse);
            assert_eq!(
                state
                    .source
                    .as_ref()
                    .unwrap()
                    .data()
                    .local_parse_bytes
                    .is_some(),
                reuse,
                "{old}"
            );
            session.handle(EditorInput::Undo).unwrap();
            check(&session, &mut state, &mut cache, false);
            assert_eq!(session.document().text(), source);
            session.handle(EditorInput::Redo).unwrap();
            check(&session, &mut state, &mut cache, reuse);
        }
    }

    #[test]
    fn deleting_a_marker_gap_cannot_enable_nonlocal_reuse() {
        use mdedit_core::DeleteDirection;
        for source in [
            "[a]x: /url\n\n[a]",
            "Plain [a]x: /url\n\n[a]",
            "Plain %x% secret %%",
        ] {
            let mut session = EditorSession::new(source).unwrap();
            session.set_caret(Anchor::new(
                TextSize::try_from_usize(source.find('x').unwrap() + 1).unwrap(),
                Affinity::After,
            ));
            let mut state = LivePreviewState::new();
            state.refresh(&session).unwrap();
            let mut cache = state.block_cache.clone();
            session
                .handle(EditorInput::Delete(DeleteDirection::Backward))
                .unwrap();
            check(&session, &mut state, &mut cache, false);
            assert_eq!(
                state.source.as_ref().unwrap().data().local_parse_bytes,
                None
            );
        }
    }

    #[test]
    fn paragraph_edit_fallbacks_match_the_same_full_parser_and_host() {
        for (text, insert) in [
            ("¦", "한"),
            ("¦abc", "한"),
            ("a¦bc", "🙂"),
            ("Hello, world ¦[[doc]]", "!"),
            ("¦Plain text", "."),
            ("Plain [[n¦ote]]", ","),
            (
                "Plain ¦[doc]

[doc]: /url",
                "。",
            ),
            ("Plain ¦\u{fe00}", "，"),
            ("Hello, *word* ¦[[doc]]", "x"),
            ("Hello, world ¦[doc]\n\n[doc]: /url", "x"),
            ("こんにちは。¦続き\n次の行", "書"),
            ("Hi! [[doc¦]]", "a"),
            ("Plain ¦%%secret%%", " "),
            ("Plain ¦\u{fe00}", "字"),
            ("Plain ¦\u{3099}", "か"),
            ("a¦bc", "\n---\n"),
            ("a¦bc", "*"),
            ("- task ¦abc\n", "한"),
            ("> Plain ¦abc\n", "한"),
            ("# title ¦abc", "한"),
            ("first\nPlain ¦abc\nlast\n", "한"),
            ("~~~\nPlain ¦abc\n~~~\n", "한"),
            ("<div>\nPlain ¦abc\n</div>\n", "한"),
            ("**bold¦**", "한"),
            ("[ab¦c]\n\n[ab한c]: /url", "한"),
            (
                "Plain ¦[ref]\r\n\r\n   [ref]:\r\n  <url>\r\n  \"title\"\r\n",
                "한",
            ),
            ("Plain ¦[^a]\n\n[^a]: note\n  body\n", "한"),
            ("[a]: https://example.org\n\nPlain ¦[a]", "한"),
            ("Plain ¦more\n---\n", "한"),
            ("[[Wiki¦link]]", "한"),
            ("a¦\u{0308}", "한"),
        ] {
            let (session, mut state, mut cache) = prepare(text, insert);
            check(&session, &mut state, &mut cache, false);
            assert_eq!(
                state.source.as_ref().unwrap().data().local_parse_bytes,
                None,
                "{text:?}"
            );
        }
    }

    #[test]
    fn paragraph_edit_repeated_ime_stale_revision_and_history() {
        let (mut session, mut state, mut cache) = prepare(
            "Plain ¦**bold**\r\n\r\n![a](img)\r\n\r\nPlain **bold**\r\n",
            "한",
        );
        check(&session, &mut state, &mut cache, true);
        let image = state
            .widgets(&session)
            .iter()
            .find(|w| w.kind() == WidgetKind::Image)
            .unwrap()
            .source_range();
        state.set_widget_reservations(vec![WidgetBlockReservation::new(image, 2)]);
        state.refresh(&session).unwrap();
        session.handle(EditorInput::ImeEnabled).unwrap();
        for syllable in ["글", "입", "력"] {
            session
                .handle(EditorInput::ImePreedit {
                    text: syllable.to_owned(),
                    selection: Some(3..3),
                })
                .unwrap();
            state.refresh(&session).unwrap();
            session
                .handle(EditorInput::ImeCommit(syllable.to_owned()))
                .unwrap();
            assert!(state.display_caret_offset(&session).is_none());
            if syllable == "입" {
                session
                    .handle(EditorInput::ImePreedit {
                        text: "ㄹ".into(),
                        selection: Some(3..3),
                    })
                    .unwrap();
            }
            check(&session, &mut state, &mut cache, true);
        }
        for operation in [EditorInput::Undo, EditorInput::Redo] {
            session.handle(operation).unwrap();
            check(&session, &mut state, &mut cache, false);
        }
        for _ in 0..2 {
            session
                .handle(EditorInput::InsertText("다".into()))
                .unwrap();
        }
        check(&session, &mut state, &mut cache, false);
        assert_eq!(
            state.source.as_ref().unwrap().data().local_parse_bytes,
            None
        );
    }

    #[test]
    #[cfg(not(feature = "edit-cost-profiling"))]
    fn committed_word_and_separator_share_one_verified_paragraph_update() {
        for (word, separator) in [
            ("글", " "),
            ("다", "."),
            ("走る", "。"),
            ("走る", " "),
            ("中文", " "),
            ("中文", "，"),
            ("word", " "),
        ] {
            let mut session = EditorSession::new(
                "Plain **bold** [[note]]\r\n\r\n- [ ] item\r\n\r\nPlain **bold** [[note]]\r\n",
            )
            .unwrap();
            session.set_caret(Anchor::new(TextSize::new(6), Affinity::After));
            let mut state = LivePreviewState::new();
            state.refresh(&session).unwrap();
            let mut cache = state.block_cache.clone();
            session.handle(EditorInput::ImeEnabled).unwrap();
            session
                .handle(EditorInput::ImePreedit {
                    text: word.into(),
                    selection: Some(word.len()..word.len()),
                })
                .unwrap();
            state.refresh(&session).unwrap();
            let before = session.document().revision();
            session
                .handle(EditorInput::ImePreedit {
                    text: String::new(),
                    selection: None,
                })
                .unwrap();
            session.handle(EditorInput::ImeCommit(word.into())).unwrap();
            session
                .handle(EditorInput::InsertText(separator.into()))
                .unwrap();
            assert_eq!(session.document().revision().get(), before.get() + 2);
            check(&session, &mut state, &mut cache, true);
            assert!(state.frame().unwrap().projection_cache.reused_paragraph());
            for operation in [
                EditorInput::Undo,
                EditorInput::Undo,
                EditorInput::Redo,
                EditorInput::Redo,
            ] {
                session.handle(operation).unwrap();
                check(&session, &mut state, &mut cache, false);
            }
        }
    }

    #[test]
    #[cfg(not(feature = "edit-cost-profiling"))]
    fn coalesced_keys_require_a_bounded_plain_word_and_separator() {
        for (word, separator, reuse) in [
            ("a", " ", true),
            ("b", "?", true),
            ("n", "o", false),
            ("x", "!", false),
            ("x", "\n", false),
            ("x", "  ", false),
            (" ", " ", false),
            ("*", " ", false),
            ("a", "[[", false),
        ] {
            let (mut session, mut state, mut cache) =
                prepare("Plain ¦**bold** [[note]]\n\n- [ ] task", word);
            session
                .handle(EditorInput::InsertText(separator.into()))
                .unwrap();
            check(&session, &mut state, &mut cache, reuse);
            assert_eq!(
                state
                    .source
                    .as_ref()
                    .unwrap()
                    .data()
                    .local_parse_bytes
                    .is_some(),
                reuse
            );
        }
    }
}
