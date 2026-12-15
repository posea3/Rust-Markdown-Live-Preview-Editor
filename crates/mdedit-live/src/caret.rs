use std::sync::{Arc, Weak};

use mdedit_core::TextSize;
use unicode_segmentation::UnicodeSegmentation;

use crate::{ProjectedSize, Projection, ProjectionBias, ProjectionStatus};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum CaretDirection {
    Backward,
    Forward,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct ProjectedCaretStop {
    projected: ProjectedSize,
    source_before: TextSize,
    source_after: TextSize,
}

impl ProjectedCaretStop {
    #[must_use]
    pub const fn projected(self) -> ProjectedSize {
        self.projected
    }

    #[must_use]
    pub const fn source_before(self) -> TextSize {
        self.source_before
    }

    #[must_use]
    pub const fn source_after(self) -> TextSize {
        self.source_after
    }

    #[must_use]
    pub const fn is_collapsed_boundary(self) -> bool {
        self.source_before.get() != self.source_after.get()
    }

    #[must_use]
    pub const fn source_for_entry(self, direction: CaretDirection) -> TextSize {
        match direction {
            CaretDirection::Backward => self.source_after,
            CaretDirection::Forward => self.source_before,
        }
    }
}

#[derive(Clone, Debug)]
pub struct ProjectedCaretStops {
    owner: Weak<Projection>,
    stops: Vec<ProjectedCaretStop>,
}

impl PartialEq for ProjectedCaretStops {
    fn eq(&self, other: &Self) -> bool {
        self.stops == other.stops
    }
}

impl Eq for ProjectedCaretStops {}

impl ProjectedCaretStops {
    /// Bind stops to the exact immutable projection for a later local refresh.
    /// The old frame is never retained. An unbound or expired input, raw
    /// fallback, wide change or unproven map uses the full constructor.
    #[must_use]
    pub fn from_shared_projection(projection: &Arc<Projection>, previous: Option<&Self>) -> Self {
        let mut current = previous
            .and_then(|prior| prior.updated_stops(projection))
            .map_or_else(
                || Self::from_projection(projection),
                |stops| Self {
                    stops,
                    owner: Weak::new(),
                },
            );
        current.owner = Arc::downgrade(projection);
        current
    }

    fn updated_stops(&self, next: &Projection) -> Option<Vec<ProjectedCaretStop>> {
        let old = self.owner.upgrade()?;
        if old.status() != ProjectionStatus::Projected
            || next.status() != ProjectionStatus::Projected
        {
            return None;
        }
        let (start, suffix) = shared_line_edges(old.text(), next.text())?;
        if !prefix_spans(&old, start).eq(prefix_spans(next, start))
            || !suffix_spans(&old, suffix).eq(suffix_spans(next, suffix))
        {
            return None;
        }

        // Recompute both edges too: a delimiter at either boundary may have
        // changed one source bias even if all adjacent text is identical.
        let old_end = old.text().len() - suffix;
        let end = next.text().len() - suffix;
        let left = self
            .stops
            .partition_point(|s| s.projected.to_usize() < start);
        let right = self
            .stops
            .partition_point(|s| s.projected.to_usize() <= old_end);
        let edited = &next.text()[start..end];
        let positions = std::iter::once(start)
            .chain(
                edited
                    .grapheme_indices(true)
                    .map(|(i, g)| start + i + g.len()),
            )
            .map(|i| ProjectedSize::new(u32::try_from(i).expect("inside projection")));
        let middle: Vec<_> = next
            .map()
            .projected_source_boundaries(positions)
            .map(
                |(projected, source_before, source_after)| ProjectedCaretStop {
                    projected,
                    source_before,
                    source_after,
                },
            )
            .collect();
        let tail = &self.stops[right..];
        let mut stops = Vec::with_capacity(left + middle.len() + tail.len());
        stops.extend_from_slice(&self.stops[..left]);
        stops.extend_from_slice(&middle);
        let old_display = old.map().projected_len().get();
        let new_display = next.map().projected_len().get();
        let old_source = old.source_len().get();
        let new_source = next.source_len().get();
        stops.extend(tail.iter().map(|s| ProjectedCaretStop {
            projected: ProjectedSize::new(new_display - (old_display - s.projected.get())),
            source_before: TextSize::new(new_source - (old_source - s.source_before.get())),
            source_after: TextSize::new(new_source - (old_source - s.source_after.get())),
        }));
        #[cfg(feature = "cost-profiling")]
        crate::cost_profile::record_grapheme(edited.len(), stops.len());
        Some(stops)
    }

    #[must_use]
    pub fn from_projection(projection: &Projection) -> Self {
        // Grapheme ends are already strictly increasing; keep no boundary
        // buffer and walk the map once instead of searching twice per stop.
        let boundaries = std::iter::once(ProjectedSize::ZERO).chain(
            projection
                .text()
                .grapheme_indices(true)
                .filter_map(|(start, grapheme)| {
                    u32::try_from(start + grapheme.len())
                        .ok()
                        .map(ProjectedSize::new)
                }),
        );
        let mapped = projection
            .map()
            .projected_source_boundaries(boundaries)
            .map(
                |(projected, source_before, source_after)| ProjectedCaretStop {
                    projected,
                    source_before,
                    source_after,
                },
            );
        #[cfg(feature = "cost-profiling")]
        if crate::cost_profile::is_baseline() {
            return Self {
                stops: mapped.collect(),
                owner: Weak::new(),
            };
        }
        #[cfg(feature = "cost-profiling")]
        let precount = crate::cost_profile::is_traversal_baseline();
        #[cfg(not(feature = "cost-profiling"))]
        let precount = false;
        let capacity = {
            #[cfg(feature = "cost-profiling")]
            let _scope = crate::cost_profile::DetailScope::new("caret.prepare");
            let capacity = if precount {
                projection.text().graphemes(true).count().saturating_add(1)
            } else {
                0
            };
            #[cfg(feature = "cost-profiling")]
            if precount {
                crate::cost_profile::record_grapheme(projection.text().len(), 0);
            }
            capacity
        };
        let mut stops = {
            #[cfg(feature = "cost-profiling")]
            let _scope = crate::cost_profile::DetailScope::new("caret.materialize");
            let mut stops = Vec::with_capacity(capacity);
            stops.extend(mapped);
            #[cfg(feature = "cost-profiling")]
            crate::cost_profile::record_grapheme(projection.text().len(), stops.len());
            stops
        };
        {
            #[cfg(feature = "cost-profiling")]
            let _scope = crate::cost_profile::DetailScope::new("caret.compact");
            // Keep a single Unicode pass even on a giant combining line;
            // discard geometric growth slack before retaining the frame.
            if !precount {
                stops.shrink_to_fit();
            }
        }
        Self {
            stops,
            owner: Weak::new(),
        }
    }

    #[must_use]
    pub fn stops(&self) -> &[ProjectedCaretStop] {
        &self.stops
    }

    #[must_use]
    pub fn len(&self) -> usize {
        self.stops.len()
    }

    /// Requested Vec capacity, not physical allocator usage.
    #[cfg(feature = "cost-profiling")]
    #[must_use]
    pub fn profile_capacity(&self) -> usize {
        self.stops.capacity()
    }

    #[must_use]
    pub fn is_empty(&self) -> bool {
        self.stops.is_empty()
    }

    #[must_use]
    pub fn stop_at(&self, projected: ProjectedSize) -> Option<ProjectedCaretStop> {
        self.stops
            .binary_search_by_key(&projected, |stop| stop.projected)
            .ok()
            .map(|index| self.stops[index])
    }

    #[must_use]
    pub fn move_from_source(
        &self,
        projection: &Projection,
        source: TextSize,
        direction: CaretDirection,
    ) -> Option<TextSize> {
        let projected = projection.map().source_to_projected(source)?;
        let target = match self
            .stops
            .binary_search_by_key(&projected, |stop| stop.projected)
        {
            Ok(index) => match direction {
                CaretDirection::Backward => index.checked_sub(1).and_then(|i| self.stops.get(i)),
                CaretDirection::Forward => self.stops.get(index + 1),
            },
            Err(index) => match direction {
                CaretDirection::Backward => index.checked_sub(1).and_then(|i| self.stops.get(i)),
                CaretDirection::Forward => self.stops.get(index),
            },
        }?;

        Some(target.source_for_entry(direction))
    }

    #[must_use]
    pub fn nearest_stop(
        &self,
        projected: ProjectedSize,
        bias: ProjectionBias,
    ) -> Option<ProjectedCaretStop> {
        match self
            .stops
            .binary_search_by_key(&projected, |stop| stop.projected)
        {
            Ok(index) => self.stops.get(index).copied(),
            Err(index) => match bias {
                ProjectionBias::Before => index
                    .checked_sub(1)
                    .and_then(|previous| self.stops.get(previous))
                    .copied(),
                ProjectionBias::After => self.stops.get(index).copied(),
            },
        }
    }
}

// LF ends a grapheme (including CRLF) and resets all cross-character context.
// Equal bytes through the left LF and AFTER the right LF therefore guarantee
// reusable graphemes on either side. Compare blocks rather than decoding UTF-8;
// only the LF fences, never a block boundary, are used to slice strings.
fn shared_line_edges(old: &str, new: &str) -> Option<(usize, usize)> {
    const BLOCK: usize = 128;
    const MAX_EDIT: usize = 4096;
    let old = old.as_bytes();
    let new = new.as_bytes();
    if old.len().min(new.len()) < MAX_EDIT || old.len().abs_diff(new.len()) > MAX_EDIT {
        return None;
    }
    let matching = old
        .chunks_exact(BLOCK)
        .zip(new.chunks_exact(BLOCK))
        .take_while(|(a, b)| a == b)
        .count()
        * BLOCK;
    // No fence within the budget means a full rebuild, even on very long
    // lines. Do not scan those lines a second time looking for a distant LF.
    let prefix = match old[..matching]
        .iter()
        .rev()
        .take(MAX_EDIT)
        .position(|&b| b == b'\n')
    {
        Some(distance) => matching - distance,
        None if matching <= MAX_EDIT => 0,
        None => return None,
    };
    let matching = old[prefix..]
        .rchunks_exact(BLOCK)
        .zip(new[prefix..].rchunks_exact(BLOCK))
        .take_while(|(a, b)| a == b)
        .count()
        * BLOCK;
    let suffix = old[old.len() - matching..]
        .iter()
        .take(MAX_EDIT)
        .position(|&b| b == b'\n')
        .map_or(0, |i| matching - i - 1);
    (old.len().max(new.len()) - prefix - suffix <= MAX_EDIT && prefix + suffix > 0)
        .then_some((prefix, suffix))
}

// The map is piecewise linear with unit slope. Before the edit each stop is
// determined by the visible span starts (including jumps at shared edges).
// After it, compare ends relative to EOF, proving both source biases shift by
// the source length delta even when that differs from the display delta.
fn prefix_spans(
    p: &Projection,
    prefix: usize,
) -> impl Iterator<Item = (ProjectedSize, TextSize)> + '_ {
    p.map()
        .visible_spans()
        .iter()
        .take_while(move |span| span.projected_range().start().to_usize() < prefix)
        .map(|span| (span.projected_range().start(), span.source_range().start()))
}

fn suffix_spans(p: &Projection, suffix: usize) -> impl Iterator<Item = (usize, u32)> + '_ {
    let len = p.text().len();
    p.map()
        .visible_spans()
        .iter()
        .rev()
        .take_while(move |span| span.projected_range().end().to_usize() > len - suffix)
        .map(move |span| {
            (
                len - span.projected_range().end().to_usize(),
                p.source_len().get() - span.source_range().end().get(),
            )
        })
}

#[cfg(test)]
mod tests {
    use mdedit_core::{Document, TextSize};
    use mdedit_markdown::{
        BlockCache, DelimiterResolver, MarkdownDialect, MarkdownParser, PulldownCmarkParser,
    };

    use super::*;
    use crate::{Projection, RevealContext, RevealPolicy};

    fn projection(source: &str, policy: RevealPolicy) -> Projection {
        let document = Document::new(source).unwrap();
        let snapshot = document.snapshot();
        let syntax = PulldownCmarkParser.parse(&snapshot, &MarkdownDialect::gfm());
        let mut block_cache = BlockCache::new();
        let blocks = block_cache.reconcile(&snapshot, &syntax).unwrap();
        let delimiters = DelimiterResolver.resolve(&snapshot, &syntax).unwrap();

        Projection::build(
            &snapshot,
            &syntax,
            &blocks,
            &delimiters,
            policy,
            &RevealContext::new(),
        )
        .unwrap()
    }

    #[test]
    fn inactive_hidden_delimiters_do_not_create_extra_caret_stops() {
        let projection = projection("**bold**", RevealPolicy::ConcealInactive);
        let stops = ProjectedCaretStops::from_projection(&projection);

        assert_eq!(projection.text(), "bold");
        assert_eq!(stops.len(), 5);
        assert_eq!(
            stops
                .stops()
                .iter()
                .map(|stop| stop.projected().get())
                .collect::<Vec<_>>(),
            vec![0, 1, 2, 3, 4]
        );
    }

    #[test]
    fn backward_entry_uses_content_side_after_opening_marker() {
        let projection = projection("**bold**", RevealPolicy::ConcealInactive);
        let stops = ProjectedCaretStops::from_projection(&projection);

        let target = stops
            .move_from_source(&projection, TextSize::new(3), CaretDirection::Backward)
            .unwrap();

        assert_eq!(target, TextSize::new(2));
    }

    #[test]
    fn forward_entry_uses_content_side_before_closing_marker() {
        let projection = projection("**bold**", RevealPolicy::ConcealInactive);
        let stops = ProjectedCaretStops::from_projection(&projection);

        let target = stops
            .move_from_source(&projection, TextSize::new(5), CaretDirection::Forward)
            .unwrap();

        assert_eq!(target, TextSize::new(6));
    }

    #[test]
    fn repeated_movement_never_walks_hidden_source_offsets() {
        let projection = projection("**bold**", RevealPolicy::ConcealInactive);
        let stops = ProjectedCaretStops::from_projection(&projection);

        let mut source = TextSize::new(2);
        let mut visited = vec![source.get()];
        while let Some(next) = stops.move_from_source(&projection, source, CaretDirection::Forward)
        {
            source = next;
            visited.push(source.get());
        }

        assert_eq!(visited, vec![2, 3, 4, 5, 6]);
        assert!(!visited.iter().any(|offset| matches!(offset, 1 | 7 | 8)));
    }

    #[test]
    fn structural_padding_collapses_into_the_same_projected_stop() {
        let projection = projection("# Heading\n", RevealPolicy::ConcealInactive);
        let stops = ProjectedCaretStops::from_projection(&projection);
        let first = stops.stop_at(ProjectedSize::ZERO).unwrap();

        assert!(first.is_collapsed_boundary());
        assert_eq!(first.source_before(), TextSize::ZERO);
        assert_eq!(first.source_after(), TextSize::new(2));
    }

    #[test]
    fn unicode_graphemes_produce_one_visible_step_each() {
        let projection = projection("**한👨‍👩‍👧‍👦e\u{301}**", RevealPolicy::ConcealInactive);
        let stops = ProjectedCaretStops::from_projection(&projection);

        assert_eq!(projection.text(), "한👨‍👩‍👧‍👦e\u{301}");
        assert_eq!(stops.len(), 4);

        let mut source = TextSize::new(2);
        let mut moves = 0;
        while let Some(next) = stops.move_from_source(&projection, source, CaretDirection::Forward)
        {
            source = next;
            moves += 1;
        }
        assert_eq!(moves, 3);
    }

    #[test]
    fn source_visible_mode_uses_grapheme_stops_without_projection_collapse() {
        let projection = projection("a한🙂", RevealPolicy::SourceVisible);
        let stops = ProjectedCaretStops::from_projection(&projection);

        assert_eq!(stops.len(), 4);
        assert!(
            stops
                .stops()
                .iter()
                .all(|stop| !stop.is_collapsed_boundary())
        );
    }

    #[test]
    fn movement_from_inside_a_projected_grapheme_snaps_once_in_direction() {
        let projection = projection("한글", RevealPolicy::SourceVisible);
        let stops = ProjectedCaretStops::from_projection(&projection);

        assert_eq!(
            stops.move_from_source(&projection, TextSize::new(1), CaretDirection::Backward,),
            Some(TextSize::ZERO)
        );
        assert_eq!(
            stops.move_from_source(&projection, TextSize::new(1), CaretDirection::Forward,),
            Some(TextSize::new(3))
        );
    }

    #[test]
    fn nearest_stop_snaps_to_requested_side() {
        let projection = projection("한글", RevealPolicy::SourceVisible);
        let stops = ProjectedCaretStops::from_projection(&projection);

        assert_eq!(
            stops
                .nearest_stop(ProjectedSize::new(1), ProjectionBias::Before)
                .unwrap()
                .projected(),
            ProjectedSize::ZERO
        );
        assert_eq!(
            stops
                .nearest_stop(ProjectedSize::new(1), ProjectionBias::After)
                .unwrap()
                .projected(),
            ProjectedSize::new(3)
        );
    }

    #[test]
    fn local_edits_preserve_fresh_graphemes_and_both_source_biases() {
        let pad = "Plain **bold** 한글 👨‍👩‍👧‍👦\r\n\r\n# Heading\n\n".repeat(60);
        for (old, new) in [
            ("Plain **bold**", "Plain 한**bold**"),
            ("ㄱㅏ", "가"),
            ("가", "각"),
            ("a", "a\u{301}"),
            ("👩👩", "👩‍👩"),
            ("🇰🇷🇯🇵", "🇰🇷🇯🇵🇺🇸"),
            ("a\nb", "a\r\nb"),
            ("a\r\nb", "ab"),
            ("abc", "مرحبا **한글** שלום"),
            ("# Heading", "**Heading**"),
            ("**bold**", "bold"),
            ("[title](link.md)", "[other](url.md)"),
            ("", "**x**\n\n"),
        ] {
            let before = projection(
                &format!("{pad}{old}\n\n{pad}"),
                RevealPolicy::ConcealInactive,
            );
            let after = projection(
                &format!("{pad}{new}\n\n{pad}"),
                RevealPolicy::ConcealInactive,
            );
            let before = Arc::new(before);
            let after = Arc::new(after);
            let stops = ProjectedCaretStops::from_shared_projection(&before, None);
            if before.text() != after.text() {
                assert!(stops.updated_stops(&after).is_some(), "{old} -> {new}");
            }
            let actual = ProjectedCaretStops::from_shared_projection(&after, Some(&stops));
            let full = ProjectedCaretStops::from_projection(&after);
            assert_eq!(actual, full, "{old} -> {new}");
        }
    }

    #[test]
    #[cfg(feature = "cost-profiling")]
    fn local_hangul_resegments_only_the_changed_display_window() {
        let pad = "Plain **bold** 한글\r\n\r\n".repeat(250);
        let before = projection(
            &format!("{pad}Plain **bold**\r\n\r\n{pad}"),
            RevealPolicy::ConcealInactive,
        );
        let after = projection(
            &format!("{pad}Plain 한**bold**\r\n\r\n{pad}"),
            RevealPolicy::ConcealInactive,
        );
        let before = Arc::new(before);
        let after = Arc::new(after);
        let stops = ProjectedCaretStops::from_shared_projection(&before, None);
        let start = crate::cost_profile::work_snapshot();
        let actual = ProjectedCaretStops::from_shared_projection(&after, Some(&stops));
        let stats = crate::cost_profile::work_snapshot()
            .checked_delta_since(start)
            .unwrap();
        assert_eq!(actual, ProjectedCaretStops::from_projection(&after));
        assert!(
            stats.grapheme_bytes > 0 && stats.grapheme_bytes < 1024,
            "{stats:?}"
        );
    }

    #[test]
    fn weak_owner_does_not_pin_or_reassign_stops_to_another_document() {
        let pad = "a 한글🙂\n".repeat(450);
        let old = Arc::new(projection(
            &format!("한\n{pad}"),
            RevealPolicy::SourceVisible,
        ));
        let other = Arc::new(projection(
            &format!("abc\n{pad}"),
            RevealPolicy::SourceVisible,
        ));
        assert_eq!(old.source_len(), other.source_len());
        assert_eq!(old.revision(), other.revision());
        let unbound = ProjectedCaretStops::from_projection(&old);
        let stops = ProjectedCaretStops::from_shared_projection(&old, None);
        assert_eq!(stops, unbound);
        assert_eq!(Arc::strong_count(&old), 1);
        assert!(unbound.updated_stops(&other).is_none());
        assert!(stops.updated_stops(&other).is_some());
        drop(old);
        assert!(stops.updated_stops(&other).is_none());
        assert_eq!(
            ProjectedCaretStops::from_shared_projection(&other, Some(&stops)),
            ProjectedCaretStops::from_projection(&other)
        );
    }

    #[test]
    fn equal_visible_text_does_not_certify_old_concealment_or_bias() {
        let pad = "Plain text.\n\n".repeat(400);
        let old = Arc::new(projection(
            &format!("**bold**\n\n{pad}"),
            RevealPolicy::ConcealInactive,
        ));
        let new = Arc::new(projection(
            &format!("bold\n\n{pad}"),
            RevealPolicy::ConcealInactive,
        ));
        assert_eq!(old.text(), new.text());
        let stops = ProjectedCaretStops::from_shared_projection(&old, None);
        assert!(stops.updated_stops(&new).is_none());
        assert_eq!(
            ProjectedCaretStops::from_shared_projection(&new, Some(&stops)),
            ProjectedCaretStops::from_projection(&new)
        );
    }

    #[test]
    fn wide_changes_and_unbroken_lines_use_the_full_path() {
        let pad = "Plain text.\n\n".repeat(400);
        assert!(shared_line_edges(&format!("x{pad}"), &format!("{pad}y")).is_none());
        assert!(shared_line_edges(&"a".repeat(10_000), &"a".repeat(10_001)).is_none());
        assert!(shared_line_edges("a\nb", "a\nc").is_none());
    }
}
