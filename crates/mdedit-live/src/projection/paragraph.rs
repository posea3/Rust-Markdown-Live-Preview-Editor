//! Reuse one published frame, not a second flat source or an unbounded
//! paragraph store. The output remains a normal self-contained Projection.
use super::*;
use mdedit_markdown::ParsedSource;
use std::sync::{Arc, Weak};

#[derive(Clone)]
struct Entry {
    projection: Weak<Projection>,
    scan: ExtensionConfigId,
    interaction: TextRange,
}

/// Opt-in cache for ConcealInactive projections of a prepared Obsidian source.
/// Cloning it copies only a weak handle and a one-interaction certificate.
#[derive(Default, Clone)]
pub struct ParagraphProjectionCache {
    previous: Option<Entry>,
    reused: bool,
}

impl ParagraphProjectionCache {
    /// Was the most recent projection built by replacing one paragraph?
    #[must_use]
    pub fn reused_paragraph(&self) -> bool {
        self.reused
    }

    /// Retarget the single interaction without changing the projection.
    /// Require the exact published projection and prepared scanner. Both
    /// carets must be inside one ordinary text leaf; the list of projected
    /// widgets alone would miss any widget the old caret had made active.
    #[must_use]
    pub fn retarget_plain_caret(
        &mut self,
        parsed: &ParsedSource,
        projection: &Arc<Projection>,
        scanners: &ExtensionSet,
        before: TextSize,
        after: TextSize,
    ) -> bool {
        let (Some(entry), Some(scan)) = (&mut self.previous, parsed.obsidian_extensions()) else {
            return false;
        };
        if entry.interaction != TextRange::empty(before)
            || !Weak::ptr_eq(&entry.projection, &Arc::downgrade(projection))
            || projection.revision != parsed.document().revision()
            || entry.scan != scan.configuration_id()
            || entry.scan != scanners.configuration_id()
        {
            return false;
        }
        let lo = before.min(after);
        let hi = before.max(after);
        let blocks = parsed.syntax().root().children();
        let index = blocks.partition_point(|b| b.range().end() <= lo);
        let Some(block) = blocks.get(index) else {
            return false;
        };
        // A top-level paragraph excludes ancestor-owned callouts, tables,
        // rules and tasks. Limit the child walk even for very long lines.
        let inside = |r: TextRange| r.start() < lo && hi < r.end();
        let touches = |r: TextRange| r.start() <= hi && lo <= r.end();
        if block.kind() != SyntaxKind::Paragraph
            || !inside(block.range())
            || block.range().len().get() > 4096
        {
            return false;
        }
        let mut hit = block.children().iter().filter(|n| touches(n.range()));
        let Some(text) = hit.next() else { return false };
        if text.kind() != SyntaxKind::Text
            || !text.children().is_empty()
            || !inside(text.range())
            || hit.next().is_some()
            || scan.matches().iter().any(|m| touches(m.range()))
            || projection
                .reveal_groups
                .iter()
                .any(|g| touches(g.source_range))
        {
            return false;
        }
        entry.interaction = TextRange::empty(after);
        true
    }

    /// Preserve the full builder's validation and fallback for any unproven
    /// input. A matching revision/length is not sufficient: only the exact
    /// delimiter and scan snapshots owned by this ParsedSource can be cached.
    pub fn build(
        &mut self,
        parsed: &ParsedSource,
        blocks: &BlockSnapshot,
        delimiters: &DelimiterSnapshot,
        extensions: &ExtensionSnapshot,
        scanners: &ExtensionSet,
        context: &RevealContext,
    ) -> Result<Arc<Projection>, ProjectionBuildError> {
        let prior = self.previous.take();
        self.reused = false;
        let interaction = match (
            context.carets(),
            context.selections(),
            context.compositions(),
        ) {
            ([point], [], []) => Some(TextRange::empty(*point)),
            ([], [selection], []) => Some(*selection),
            _ => None,
        }
        .filter(|_| {
            parsed
                .delimiters()
                .is_some_and(|d| std::ptr::eq(d, delimiters))
                && parsed
                    .obsidian_extensions()
                    .is_some_and(|e| std::ptr::eq(e, extensions))
                && extensions.configuration_id() == scanners.configuration_id()
        });
        let candidate = prior.zip(interaction).and_then(|(entry, active)| {
            let old = entry.projection.upgrade()?;
            let (before, node) = parsed.paragraph_after_scan(old.revision, entry.scan)?;
            validate_inputs(parsed.document(), parsed.syntax(), blocks, delimiters).ok()?;
            validate_extension_input(parsed.document(), extensions).ok()?;
            // A widget that was active is absent from the old projected list.
            // Keep *both* interactions inside this isolated paragraph so no
            // outside widget or delimiter can change active state. The end
            // point is inclusive only at EOF, not at the next line.
            let inside = |range: TextRange, len, input: TextRange| {
                range.start() < input.start()
                    && (input.end() < range.end()
                        || (input.end() == range.end() && range.end() == len))
            };
            if !inside(before, old.source_len, entry.interaction)
                || !inside(node.range(), parsed.syntax().source_len(), active)
            {
                return None;
            }
            old.replace_paragraph(parsed, blocks, before, node, context)
        });
        let projection = Arc::new(if let Some(reused) = candidate {
            self.reused = true;
            reused
        } else {
            Projection::build_with_current_extensions(
                parsed.document(),
                parsed.syntax(),
                blocks,
                delimiters,
                extensions,
                scanners,
                RevealPolicy::ConcealInactive,
                context,
            )?
        });
        if let Some(interaction) = interaction
            && projection.status == ProjectionStatus::Projected
        {
            self.previous = Some(Entry {
                projection: Arc::downgrade(&projection),
                scan: extensions.configuration_id(),
                interaction,
            });
        }
        Ok(projection)
    }
}

// The cached vectors are in top-level block order. Within a block, ranges
// may nest or be out of order (notably the delimiters of a parent group).
// Only partition at the two block boundaries, never at the edit offset.
// ParsedSource certifies an unindented top-level paragraph separated from
// sibling blocks by blank lines. Inline groups, styles, checkboxes and
// structural padding stay within their owner. A rule strips its line ending;
// an extended callout consumes at most its own line ending, not a blank line.
// Widget-capable extensions crossing these boundaries are rejected before
// partitioning. Thus these predicates are monotone even for nested ranges;
// a cut through an old merged omission is also rejected by containment.
fn partition<T>(
    items: &[T],
    old: TextRange,
    range: impl Fn(&T) -> TextRange,
) -> Option<std::ops::Range<usize>> {
    let left = items.partition_point(|v| range(v).end() <= old.start());
    let right = items.partition_point(|v| range(v).start() < old.end());
    let middle = items.get(left..right)?;
    middle
        .iter()
        .all(|v| range_contains(old, range(v)))
        .then_some(left..right)
}

fn replace<T: Clone>(
    items: &[T],
    cut: std::ops::Range<usize>,
    middle: Vec<T>,
    shift: impl Fn(&mut T) -> Option<()>,
) -> Option<Vec<T>> {
    let mut out = Vec::with_capacity(items.len() - cut.len() + middle.len());
    out.extend_from_slice(&items[..cut.start]);
    out.extend(middle);
    let first = out.len();
    out.extend_from_slice(&items[cut.end..]);
    out[first..].iter_mut().try_for_each(shift)?;
    Some(out)
}

impl Projection {
    fn replace_paragraph(
        &self,
        parsed: &ParsedSource,
        blocks: &BlockSnapshot,
        before: TextRange,
        node: &SyntaxNode,
        context: &RevealContext,
    ) -> Option<Self> {
        let after = node.range();
        let source_len = parsed.syntax().source_len();
        let source = parsed.document().text_view();
        // The proven paragraph starts with a letter and contains no block
        // syntax. Exclude even potential extension widgets (including an
        // embed whose standalone test could otherwise depend on line text).
        if parsed.obsidian_extensions()?.matches().iter().any(|m| {
            ranges_overlap_nonempty(m.range(), after)
                && (!range_contains(after, m.range())
                    || matches!(m.kind().name(), OBSIDIAN_EMBED | OBSIDIAN_CALLOUT))
        }) || !build_widget_candidates(&source, node, RevealPolicy::ConcealInactive, context)
            .ok()?
            .is_empty()
        {
            return None;
        }
        let shift_source = |range: TextRange| {
            let shift = |p: TextSize| {
                p.get()
                    .checked_sub(before.end().get())?
                    .checked_add(after.end().get())
                    .map(TextSize::new)
            };
            TextRange::new(shift(range.start())?, shift(range.end())?).ok()
        };

        let spans = parsed.delimiters()?.spans();
        let spans = &spans[partition(spans, after, |s| s.range())?];
        let owners = OwnerLookup::for_kinds(node, spans.iter().map(|d| d.owner()));
        let grouped = group_reveal_delimiters(&owners, spans).ok()?;
        let mut local =
            materialize_reveal_groups(&source, grouped, RevealPolicy::ConcealInactive, context)
                .ok()?;
        if !build_structural_padding(&source, &local).ok()?.is_empty() {
            return None;
        }
        // Reveal IDs are one-based global ordinals, not persistent block IDs.
        let groups = partition(&self.reveal_groups, before, |g| g.source_range)?;
        let prefix = u32::try_from(groups.start).ok()?;
        let old_count = u32::try_from(groups.len()).ok()?;
        let new_count = u32::try_from(local.len()).ok()?;
        let shift_id = |id: RevealGroupId| {
            id.get()
                .checked_sub(old_count)?
                .checked_add(new_count)
                .map(RevealGroupId)
        };
        for group in &mut local {
            group.id = RevealGroupId(prefix.checked_add(group.id.get())?);
        }
        let hidden: Vec<_> = local
            .iter()
            .filter(|g| !g.revealed)
            .flat_map(|g| {
                g.delimiters.iter().map(|span| ConcealSpan {
                    kind: span.kind(),
                    source_range: span.range(),
                    group: g.id,
                })
            })
            .collect();
        let omitted = sorted_omissions(&hidden, &[], &[])?;
        let reveal_groups = replace(&self.reveal_groups, groups, local, |group| {
            group.source_range = shift_source(group.source_range)?;
            group.id = shift_id(group.id)?;
            for d in group.delimiters.iter_mut() {
                *d = d.translated_after(before.end(), after.end())?;
            }
            Some(())
        })?;
        let concealed = replace(
            &self.concealed,
            partition(&self.concealed, before, |c| c.source_range)?,
            hidden,
            |span| {
                span.source_range = shift_source(span.source_range)?;
                span.group = shift_id(span.group)?;
                Some(())
            },
        )?;
        let no_padding = partition(&self.structural_padding, before, |p| p.source_range)?;
        if !no_padding.is_empty() {
            return None;
        }
        let structural_padding = replace(&self.structural_padding, no_padding, vec![], |span| {
            span.source_range = shift_source(span.source_range)?;
            span.group = shift_id(span.group)?;
            Some(())
        })?;

        // Reuse resolved omissions (including widget shadowing). Reconstruct
        // canonical merged boundaries once, so adjacent gaps keep both biases.
        let old_omissions = self.map.concealed_ranges();
        let omitted = replace(
            old_omissions,
            partition(old_omissions, before, |r| *r)?,
            omitted,
            |r| {
                *r = shift_source(*r)?;
                Some(())
            },
        )?;
        let map = ProjectionMap::from_sorted_concealed(source_len, omitted).ok()?;
        let start = self.map.source_to_projected(before.start())?.to_usize();
        let old_end = self.map.source_to_projected(before.end())?;
        let new_end = map.source_to_projected(after.end())?;
        let mut text = String::with_capacity(map.projected_len.to_usize());
        text.push_str(self.text.get(..start)?);
        let mut cursor = after.start().to_usize();
        for range in &map.concealed[partition(&map.concealed, after, |r| *r)?] {
            text.push_str(source.get(cursor..range.start().to_usize())?);
            cursor = range.end().to_usize();
        }
        text.push_str(source.get(cursor..after.end().to_usize())?);
        text.push_str(self.text.get(old_end.to_usize()..)?);
        if text.len() != map.projected_len.to_usize() {
            return None;
        }
        let shift_display = |range: ProjectedRange| {
            let shift = |p: ProjectedSize| {
                p.get()
                    .checked_sub(old_end.get())?
                    .checked_add(new_end.get())
                    .map(ProjectedSize::new)
            };
            ProjectedRange::new(shift(range.start())?, shift(range.end())?).ok()
        };
        let styles = replace(
            &self.styles,
            partition(&self.styles, before, |s| s.source_range)?,
            project_styles(node, &map).ok()?,
            |style| {
                style.source_range = shift_source(style.source_range)?;
                style.projected_range = shift_display(style.projected_range)?;
                Some(())
            },
        )?;
        let no_widgets = partition(&self.widgets, before, |w| w.source_range)?;
        if !no_widgets.is_empty() {
            return None;
        }
        let widgets = replace(&self.widgets, no_widgets, vec![], |widget| {
            widget.source_range = shift_source(widget.source_range)?;
            widget.projected_range = shift_display(widget.projected_range)?;
            Some(())
        })?;
        // Reconciliation can reassign IDs even on identical sibling text.
        let blocks = project_blocks(blocks, &map).ok()?;
        Some(Self {
            revision: parsed.syntax().revision(),
            source_len,
            text,
            status: ProjectionStatus::Projected,
            map,
            blocks,
            styles,
            widgets,
            reveal_groups,
            concealed,
            structural_padding,
        })
    }
}
