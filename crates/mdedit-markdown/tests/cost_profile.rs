#![cfg(feature = "cost-profiling")]
use mdedit_core::Document;
use mdedit_markdown::{
    MarkdownDialect, MarkdownParser, PulldownCmarkParser, cost_profile, obsidian_extension_set,
};
#[cfg(not(any(
    feature = "parse-profiling",
    feature = "parse-allocation-profiling",
    feature = "streaming-parse-profiling"
)))]
use std::cell::RefCell;
#[cfg(not(any(
    feature = "parse-profiling",
    feature = "parse-allocation-profiling",
    feature = "streaming-parse-profiling"
)))]
thread_local! {static EVENTS:RefCell<Vec<(&'static str,bool)>>=const{RefCell::new(Vec::new())};}
#[cfg(not(any(
    feature = "parse-profiling",
    feature = "parse-allocation-profiling",
    feature = "streaming-parse-profiling"
)))]
fn record(stage: &'static str, begin: bool) {
    EVENTS.with_borrow_mut(|v| v.push((stage, begin)));
}
#[test]
fn work_epochs_and_policy_restore() {
    cost_profile::reset();
    let before = cost_profile::snapshot();
    cost_profile::reset();
    assert!(
        cost_profile::snapshot()
            .checked_delta_since(before)
            .is_none()
    );
    assert!(!cost_profile::is_baseline());
    cost_profile::with_baseline(true, || {
        assert!(cost_profile::is_baseline());
        cost_profile::with_baseline(false, || assert!(!cost_profile::is_baseline()));
    });
    let _ = std::panic::catch_unwind(|| cost_profile::with_baseline(true, || panic!("restore")));
    assert!(!cost_profile::is_baseline());
}
#[test]
#[cfg(not(any(
    feature = "parse-profiling",
    feature = "parse-allocation-profiling",
    feature = "streaming-parse-profiling"
)))]
fn actual_streaming_observer_and_work_are_literal() {
    let document = Document::new("**bold**").unwrap().snapshot();
    cost_profile::reset();
    EVENTS.with_borrow_mut(Vec::clear);
    let old = cost_profile::set_observer(Some(record));
    let syntax = PulldownCmarkParser.parse(&document, &MarkdownDialect::obsidian());
    let scanned = obsidian_extension_set().scan(&document, &syntax).unwrap();
    cost_profile::set_observer(old);
    assert!(scanned.matches().is_empty());
    let work = cost_profile::snapshot();
    assert_eq!((work.parse_events, work.parse_nodes), (5, 4));
    let starts = EVENTS.with_borrow(|v| v.iter().filter(|e| e.1).map(|e| e.0).collect::<Vec<_>>());
    assert_eq!(
        starts,
        [
            "parse.source_text",
            "parse.parser_init",
            "parse.stream_build",
            "parse.source_drop",
            "scan.validation",
            "scan.source_text",
            "scan.protected_ranges",
            "scan.scanner.0",
            "scan.comments",
            "scan.wikilinks",
            "scan.highlights",
            "scan.callouts",
            "scan.block_ids",
            "scan.candidate_filter.0",
            "scan.pending_sort",
            "scan.conflict_merge",
            "scan.final_sort"
        ]
    );
    let mut stack = Vec::new();
    for (stage, begin) in EVENTS.with_borrow_mut(std::mem::take) {
        if begin {
            stack.push(stage)
        } else {
            assert_eq!(stack.pop(), Some(stage));
        }
    }
    assert!(stack.is_empty());
}
#[test]
fn candidate_and_accepted_counts_follow_actual_scan() {
    let doc = Document::new("[[note]]").unwrap().snapshot();
    let syntax = PulldownCmarkParser.parse(&doc, &MarkdownDialect::obsidian());
    let before = cost_profile::snapshot();
    let scan = obsidian_extension_set().scan(&doc, &syntax).unwrap();
    let delta = cost_profile::snapshot()
        .checked_delta_since(before)
        .unwrap();
    assert_eq!(scan.matches().len(), 1);
    assert_eq!((delta.scan_candidates, delta.scan_accepted), (1, 1));
    assert!(delta.scan_match_slots >= 1);
}

#[test]
#[cfg(target_pointer_width = "64")]
fn extension_heap_census_includes_unused_owned_capacity() {
    use mdedit_markdown::{
        ExtensionAttribute, ExtensionCandidate, ExtensionId, ExtensionMatch, ExtensionScanContext,
        ExtensionSet, SyntaxExtension,
    };
    assert_eq!(size_of::<ExtensionMatch>(), 72);
    assert_eq!(size_of::<ExtensionAttribute>(), 40);
    struct Scanner;
    impl SyntaxExtension for Scanner {
        fn id(&self) -> ExtensionId {
            ExtensionId::new("cost-census")
        }
        fn scan(&self, context: &ExtensionScanContext<'_>) -> Vec<ExtensionCandidate> {
            let mut value = String::with_capacity(100);
            value.push('x');
            vec![
                ExtensionCandidate::new("one", context.source_range(0, 1).unwrap())
                    .with_attribute("key", value),
            ]
        }
    }
    let doc = Document::new("abc").unwrap().snapshot();
    let syntax = PulldownCmarkParser.parse(&doc, &MarkdownDialect::obsidian());
    let scanned = cost_profile::with_baseline(true, || {
        ExtensionSet::new()
            .with_extension(Scanner)
            .scan(&doc, &syntax)
    })
    .unwrap();
    assert_eq!(scanned.profile_heap_capacity(), 4 * 72 + 4 * 40 + 100);
    let cloned = scanned.clone();
    assert_eq!(cloned, scanned);
    assert!(cloned.profile_heap_capacity() < scanned.profile_heap_capacity());
}

#[test]
fn scan_buffer_reuse_matches_heap_policy_for_dense_and_conflicting_input() {
    use mdedit_markdown::{
        ExtensionCandidate, ExtensionId, ExtensionScanContext, ExtensionSet, SyntaxExtension,
    };
    struct Scanner {
        conflict: bool,
    }
    impl SyntaxExtension for Scanner {
        fn id(&self) -> ExtensionId {
            ExtensionId::new("reuse-test")
        }
        fn scan(&self, c: &ExtensionScanContext<'_>) -> Vec<ExtensionCandidate> {
            (0..1000)
                .map(|i| {
                    let start = if self.conflict { 0 } else { i };
                    ExtensionCandidate::new(
                        ["a", "b", "c"][i % 3],
                        c.source_range(start, start + 1).unwrap(),
                    )
                    .with_priority((i % 7) as u16)
                    .with_attribute("ordinal", i.to_string())
                })
                .collect()
        }
    }
    let doc = Document::new(&"a".repeat(1000)).unwrap().snapshot();
    let syntax = PulldownCmarkParser.parse(&doc, &MarkdownDialect::obsidian());
    for conflict in [false, true] {
        let scanners = ExtensionSet::new().with_extension(Scanner { conflict });
        let before = cost_profile::with_baseline(true, || scanners.scan(&doc, &syntax)).unwrap();
        let old = cost_profile::snapshot();
        let after = scanners.scan(&doc, &syntax).unwrap();
        let work = cost_profile::snapshot().checked_delta_since(old).unwrap();
        assert_eq!(before, after);
        assert_eq!(work.scan_candidates, 1000);
        assert_eq!(work.scan_accepted, if conflict { 1 } else { 1000 });
        assert_eq!(work.scan_match_slots, work.scan_accepted);
        assert!(after.profile_heap_capacity() < before.profile_heap_capacity());
    }
}
#[test]
fn parser_storage_policy_is_independent_nested_and_panic_safe() {
    use mdedit_markdown::cost_profile;
    assert!(!cost_profile::is_parser_baseline());
    cost_profile::with_parser_baseline(true, || {
        assert!(cost_profile::is_parser_baseline());
        assert!(pulldown_cmark::mdedit_storage::is_baseline());
        assert!(!cost_profile::is_baseline());
        cost_profile::with_parser_baseline(false, || {
            assert!(!cost_profile::is_parser_baseline());
            assert!(!pulldown_cmark::mdedit_storage::is_baseline());
        });
        assert!(cost_profile::is_parser_baseline());
        let _ = std::panic::catch_unwind(|| {
            cost_profile::with_parser_baseline(false, || panic!("restore"));
        });
        assert!(cost_profile::is_parser_baseline());
        assert!(pulldown_cmark::mdedit_storage::is_baseline());
    });
    assert!(!cost_profile::is_parser_baseline());
    assert!(!pulldown_cmark::mdedit_storage::is_baseline());
}

#[test]
fn text_policy_is_independent_nested_and_panic_safe() {
    use mdedit_markdown::cost_profile;
    assert!(!cost_profile::is_text_baseline());
    cost_profile::with_text_baseline(true, || {
        assert!(cost_profile::is_text_baseline());
        assert!(!cost_profile::is_parser_baseline());
        assert!(!cost_profile::is_baseline());
        let _ = std::panic::catch_unwind(|| {
            cost_profile::with_text_baseline(false, || {
                assert!(!cost_profile::is_text_baseline());
                panic!("restore");
            });
        });
        assert!(cost_profile::is_text_baseline());
    });
    assert!(!cost_profile::is_text_baseline());
}
