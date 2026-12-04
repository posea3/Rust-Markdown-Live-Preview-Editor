#![cfg(feature = "cost-profiling")]
use mdedit_core::Document;
use mdedit_live::{ProjectedCaretStops, Projection, RevealContext, RevealPolicy, cost_profile};

#[test]
fn traversal_policy_is_independent_and_work_deltas_reject_resets() {
    assert!(!cost_profile::is_traversal_baseline());
    cost_profile::with_traversal_baseline(true, || {
        assert!(cost_profile::is_traversal_baseline());
        assert!(!cost_profile::is_baseline());
        cost_profile::with_traversal_baseline(false, || {
            assert!(!cost_profile::is_traversal_baseline())
        });
    });
    let _ = std::panic::catch_unwind(|| {
        cost_profile::with_traversal_baseline(true, || panic!("restore"))
    });
    assert!(!cost_profile::is_traversal_baseline());
    cost_profile::reset_work();
    let before = cost_profile::work_snapshot();
    cost_profile::reset_work();
    assert!(
        cost_profile::work_snapshot()
            .checked_delta_since(before)
            .is_none()
    );
}
use mdedit_markdown::{
    BlockCache, DelimiterResolver, MarkdownDialect, MarkdownParser, PulldownCmarkParser,
    obsidian_extension_set,
};
use std::cell::RefCell;
thread_local! {static EVENTS:RefCell<Vec<(&'static str,bool)>>=const {RefCell::new(Vec::new())};}
fn record(stage: &'static str, begin: bool) {
    EVENTS.with_borrow_mut(|events| events.push((stage, begin)));
}

#[test]
fn optional_stage_observer_is_balanced_and_keeps_literal_projection() {
    let document = Document::new("**bold** tail").unwrap().snapshot();
    let syntax = PulldownCmarkParser.parse(&document, &MarkdownDialect::obsidian());
    let blocks = BlockCache::new().reconcile(&document, &syntax).unwrap();
    let delimiters = DelimiterResolver.resolve(&document, &syntax).unwrap();
    let scanners = obsidian_extension_set();
    let extensions = scanners.scan(&document, &syntax).unwrap();
    EVENTS.with_borrow_mut(Vec::clear);
    let previous = cost_profile::set_observer(Some(record));
    let projection = Projection::build_with_current_extensions(
        &document,
        &syntax,
        &blocks,
        &delimiters,
        &extensions,
        &scanners,
        RevealPolicy::ConcealInactive,
        &RevealContext::new(),
    )
    .unwrap();
    cost_profile::set_observer(previous);
    assert_eq!(projection.text(), "bold tail");
    let events = EVENTS.with_borrow_mut(std::mem::take);
    let expected = [
        "validation",
        "source_text",
        "owner_index",
        "reveal_grouping",
        "reveal_materialize",
        "conceal_spans",
        "structural_padding",
        "builtin_candidates",
        "extension_candidates",
        "normalize_ownership",
        "shadow_filter",
        "overlap_check",
        "map",
        "materialize",
        "project_blocks",
        "project_styles",
        "project_widgets",
    ];
    assert_eq!(events.len(), expected.len() * 2);
    for (pair, stage) in events.chunks_exact(2).zip(expected) {
        assert_eq!(pair, [(stage, true), (stage, false)]);
    }
    assert!(projection.profile_text_capacity() >= projection.text().len());
    let stops = ProjectedCaretStops::from_projection(&projection);
    assert!(stops.profile_capacity() >= stops.len());
}

#[test]
fn pr37_details_count_two_passes_and_group_capacity() {
    let document = Document::new("**bold** tail").unwrap().snapshot();
    let syntax = PulldownCmarkParser.parse(&document, &MarkdownDialect::obsidian());
    let blocks = BlockCache::new().reconcile(&document, &syntax).unwrap();
    let delimiters = DelimiterResolver.resolve(&document, &syntax).unwrap();
    cost_profile::reset_work();
    let before = cost_profile::work_snapshot();
    EVENTS.with_borrow_mut(Vec::clear);
    let previous = cost_profile::set_detail_observer(Some(record));
    let (projection, stops) = cost_profile::with_traversal_baseline(true, || {
        let p = Projection::build(
            &document,
            &syntax,
            &blocks,
            &delimiters,
            RevealPolicy::ConcealInactive,
            &RevealContext::new(),
        )
        .unwrap();
        let stops = ProjectedCaretStops::from_projection(&p);
        (p, stops)
    });
    cost_profile::set_detail_observer(previous);
    let work = cost_profile::work_snapshot()
        .checked_delta_since(before)
        .unwrap();
    assert_eq!(
        (
            work.grapheme_passes,
            work.grapheme_bytes,
            work.boundary_emits
        ),
        (2, 18, 10)
    );
    assert_eq!(
        (work.owner_queries, work.reveal_groups, work.reveal_slots),
        (2, 1, 4)
    );
    assert_eq!(stops.len(), 10);
    assert!(projection.profile_reveal_heap_capacity() > 0);
    let events = EVENTS.with_borrow_mut(std::mem::take);
    let expected = [
        "reveal.btree",
        "caret.prepare",
        "caret.materialize",
        "caret.compact",
    ];
    assert_eq!(events.len(), 8);
    for (pair, stage) in events.chunks_exact(2).zip(expected) {
        assert_eq!(pair, [(stage, true), (stage, false)]);
    }
}

#[test]
fn one_pass_candidate_matches_pr37_for_unicode_giant_lines_and_reveal() {
    let giant = format!("a{}", "\u{301}".repeat(100_000));
    for source in [
        "",
        "abc\r\n",
        "👨‍👩‍👧‍👦한e\u{301}\r\n",
        &giant,
        "***nested*** [**link**](target)\r\n**same** **same**",
        &"**bold** tail\r\n".repeat(2000),
    ] {
        let document = Document::new(source).unwrap().snapshot();
        let syntax = PulldownCmarkParser.parse(&document, &MarkdownDialect::obsidian());
        let blocks = BlockCache::new().reconcile(&document, &syntax).unwrap();
        let delimiters = DelimiterResolver.resolve(&document, &syntax).unwrap();
        for policy in [RevealPolicy::SourceVisible, RevealPolicy::ConcealInactive] {
            let build = || {
                let p = Projection::build(
                    &document,
                    &syntax,
                    &blocks,
                    &delimiters,
                    policy,
                    &RevealContext::new(),
                )
                .unwrap();
                let stops = ProjectedCaretStops::from_projection(&p);
                (p, stops)
            };
            let (before, old) = cost_profile::with_traversal_baseline(true, build);
            let start = cost_profile::work_snapshot();
            let (after, new) = build();
            let work = cost_profile::work_snapshot()
                .checked_delta_since(start)
                .unwrap();
            assert_eq!(work.grapheme_passes, 1);
            assert_eq!(work.grapheme_bytes, after.text().len() as u64);
            assert_eq!(format!("{before:?}"), format!("{after:?}"));
            assert_eq!(old, new);
            assert_eq!(new.profile_capacity(), new.len());
            assert!(after.profile_reveal_heap_capacity() <= before.profile_reveal_heap_capacity());
        }
    }
}

#[test]
fn exact_stop_reservation_matches_full_baseline_for_unicode_and_empty_text() {
    for source in [
        "",
        "abc",
        "한e\u{301}🙂\r\n",
        &"a\u{301}".repeat(4000),
        &"**bold** tail\r\n".repeat(4000),
    ] {
        let document = Document::new(source).unwrap().snapshot();
        let syntax = PulldownCmarkParser.parse(&document, &MarkdownDialect::obsidian());
        let blocks = BlockCache::new().reconcile(&document, &syntax).unwrap();
        let delimiters = DelimiterResolver.resolve(&document, &syntax).unwrap();
        let projection = Projection::build(
            &document,
            &syntax,
            &blocks,
            &delimiters,
            RevealPolicy::ConcealInactive,
            &RevealContext::new(),
        )
        .unwrap();
        let before =
            cost_profile::with_baseline(true, || ProjectedCaretStops::from_projection(&projection));
        let after = ProjectedCaretStops::from_projection(&projection);
        assert_eq!(before, after);
        assert_eq!(after.profile_capacity(), after.len());
        assert!(after.profile_capacity() <= before.profile_capacity());
    }
}

#[test]
fn diagnostic_policy_restores_nested_and_panicking_callers() {
    assert!(!cost_profile::is_baseline());
    cost_profile::with_baseline(true, || {
        assert!(cost_profile::is_baseline());
        cost_profile::with_baseline(false, || assert!(!cost_profile::is_baseline()));
        assert!(cost_profile::is_baseline());
    });
    let _ = std::panic::catch_unwind(|| cost_profile::with_baseline(true, || panic!("test")));
    assert!(!cost_profile::is_baseline());
}
