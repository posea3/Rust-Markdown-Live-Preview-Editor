#![cfg(feature = "cost-profiling")]
use mdedit_core::Document;
use mdedit_live::{ProjectedCaretStops, Projection, RevealContext, RevealPolicy, cost_profile};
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
