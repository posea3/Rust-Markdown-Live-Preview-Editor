#![cfg(feature = "builder-assembly-profiling")]
use mdedit_core::Document;
use mdedit_markdown::{BuilderAssemblyProfile, build_prepared, profile_prepared_builder};
use pulldown_cmark::{Event, Options, Parser};
use stats_alloc::{INSTRUMENTED_SYSTEM, StatsAlloc};
use std::{alloc::System, ops::Range};
#[global_allocator]
static COUNTER: &StatsAlloc<System> = &INSTRUMENTED_SYSTEM;

fn reconcile(profile: &BuilderAssemblyProfile) {
    let rows = &profile.metrics;
    assert_eq!(BuilderAssemblyProfile::NAMES.len(), 8);
    assert_eq!(
        rows[7].operations,
        rows[..7].iter().map(|r| r.operations).sum()
    );
    assert_eq!(
        rows[7].allocations,
        rows[..7].iter().map(|r| r.allocations).sum()
    );
    assert_eq!(
        rows[7].deallocations,
        rows[..7].iter().map(|r| r.deallocations).sum()
    );
    assert_eq!(
        rows[7].reallocations,
        rows[..7].iter().map(|r| r.reallocations).sum()
    );
    assert_eq!(
        rows[7].bytes_allocated,
        rows[..7].iter().map(|r| r.bytes_allocated).sum()
    );
    assert_eq!(
        rows[7].bytes_deallocated,
        rows[..7].iter().map(|r| r.bytes_deallocated).sum()
    );
    assert_eq!(
        rows[7].bytes_reallocated,
        rows[..7].iter().map(|r| r.bytes_reallocated).sum()
    );
}

#[test]
fn scoped_requests_reconcile_and_keep_real_tree_values_and_fallbacks() {
    for source in [
        String::new(),
        "# heading\n\n[a](note \"owned\") **한🙂** `code` $math$\n".repeat(8),
        format!("{}[deep](note \"title\")\n", "> ".repeat(96)),
        "a *b* c **d** e `f` g [h](note) i\n".repeat(12),
    ] {
        let document = Document::new(&source).unwrap();
        let mut events: Vec<_> = Parser::new_ext(&source, Options::from_bits(36254).unwrap())
            .into_offset_iter()
            .collect();
        let count = events.len() as u64;
        let ends = events
            .iter()
            .filter(|(e, _)| matches!(e, Event::End(_)))
            .count() as u64;
        let expected = build_prepared(document.revision(), &source, events.clone());
        let (tree, profile) =
            profile_prepared_builder(document.revision(), &source, events.drain(..));
        assert_eq!(tree, expected);
        assert!(events.is_empty());
        reconcile(&profile);
        assert_eq!(profile.metrics[0].operations, ends + 1);
        assert_eq!(profile.metrics[1].operations, ends);
        assert_eq!(profile.metrics[2].operations, count - 2 * ends);
        assert_eq!(
            profile.metrics[3].operations + profile.metrics[4].operations,
            count - ends
        );
        assert!((1..=ends + 1).contains(&profile.metrics[5].operations));
        if source.contains("note") {
            assert!(profile.metrics[1].allocations > 0);
        }
    }
    let source = "한🙂";
    let document = Document::new(source).unwrap();
    for events in [
        vec![(Event::Text("invalid".into()), Range { start: 1, end: 2 })],
        vec![(
            Event::End(pulldown_cmark::TagEnd::Paragraph),
            0..source.len(),
        )],
        vec![(
            Event::Start(pulldown_cmark::Tag::Paragraph),
            0..source.len(),
        )],
    ] {
        let expected = build_prepared(document.revision(), source, events.clone());
        let (tree, profile) = profile_prepared_builder(document.revision(), source, events);
        assert_eq!(tree, expected);
        reconcile(&profile);
    }
}
