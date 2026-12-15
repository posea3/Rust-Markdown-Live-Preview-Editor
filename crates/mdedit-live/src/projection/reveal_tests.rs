use std::cell::Cell;

use super::*;
use mdedit_core::Document;
use mdedit_markdown::{
    BlockCache, DelimiterResolver, MarkdownDialect, MarkdownParser, PulldownCmarkParser,
};

thread_local! {
    static VISITS: Cell<usize> = const { Cell::new(0) };
}

pub(super) fn record_visit() {
    VISITS.set(VISITS.get() + 1);
}

fn span(start: u32, end: u32) -> TextRange {
    TextRange::new(TextSize::new(start), TextSize::new(end)).unwrap()
}

fn group(source_range: TextRange) -> RevealGroup {
    RevealGroup {
        id: RevealGroupId(1),
        owner: SyntaxKind::Strong,
        source_range,
        delimiters: Vec::new().into(),
        revealed: false,
    }
}

#[test]
fn wide_selection_visits_each_group_at_most_twice() {
    let source = "**x** ".repeat(1024);
    let mut groups: Vec<_> = (0..1024).map(|i| group(span(i * 6, i * 6 + 5))).collect();
    VISITS.set(0);
    reveal_interaction_range(&source, &mut groups, span(0, 6144));
    assert!(groups.iter().all(RevealGroup::revealed));
    let visits = VISITS.get();
    assert!(
        (groups.len()..=2 * groups.len()).contains(&visits),
        "{visits} visits"
    );
}

#[test]
fn reveal_matches_pairwise_rule_with_crossings_ties_and_trimmed_ends() {
    // All ordered triples of source intervals, including duplicate owners,
    // CR/LF/CRLF-trimmed ties, and empty ranges inside a selection.
    let source = "a\r\nb\n";
    let ranges: Vec<_> = (0..=5)
        .flat_map(|a| (a..=5).map(move |b| span(a, b)))
        .collect();
    for (i, &a) in ranges.iter().enumerate() {
        for (j, &b) in ranges.iter().enumerate().skip(i) {
            for &c in &ranges[j..] {
                let raw = [a, b, c];
                let trimmed = raw.map(|r| trim_trailing_line_break(source, r));
                for &selection in &ranges {
                    if selection.is_empty() {
                        continue;
                    }
                    for already_revealed in [false, true] {
                        let mut groups = raw.map(group);
                        // A prior selection or composition has already revealed this group.
                        groups[1].revealed = already_revealed;
                        let expected = std::array::from_fn::<_, 3, _>(|idx| {
                            let outer = trimmed[idx];
                            groups[idx].revealed
                                || (ranges_overlap_nonempty(outer, selection)
                                    && !trimmed.iter().any(|&inner| {
                                        ranges_overlap_nonempty(inner, selection)
                                            && strictly_contains(outer, inner)
                                            && range_contains(inner, selection)
                                    }))
                        });
                        reveal_interaction_range(source, &mut groups, selection);
                        assert_eq!(
                            groups.map(|g| g.revealed),
                            expected,
                            "{raw:?} {selection:?}"
                        );
                    }
                }
            }
        }
    }
}

#[test]
fn wide_unicode_selection_and_composition_reveal_only_intersected_groups() {
    let line = "**한🙂**\r\n";
    let source = line.repeat(128);
    let snapshot = Document::new(&source).unwrap().snapshot();
    let syntax = PulldownCmarkParser.parse(&snapshot, &MarkdownDialect::gfm());
    let blocks = BlockCache::new().reconcile(&snapshot, &syntax).unwrap();
    let delimiters = DelimiterResolver.resolve(&snapshot, &syntax).unwrap();
    let width = line.len() as u32;
    for end in [96, 128] {
        let context = RevealContext::new()
            .with_selection(span(0, end * width))
            .with_composition(span(127 * width + 2, 127 * width + 5));
        let p = Projection::build(
            &snapshot,
            &syntax,
            &blocks,
            &delimiters,
            RevealPolicy::ConcealInactive,
            &context,
        )
        .unwrap();
        assert_eq!(p.status(), ProjectionStatus::Projected);
        assert_eq!(p.reveal_groups().len(), 128);
        for (i, g) in p.reveal_groups().iter().enumerate() {
            assert_eq!(g.revealed(), i < end as usize || i == 127);
        }
        if end == 128 {
            assert_eq!(p.text(), source);
        }
    }
}
