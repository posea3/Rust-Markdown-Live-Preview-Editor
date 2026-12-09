#![cfg(feature = "builder-assembly-profiling")]
use mdedit_core::Document;
use mdedit_markdown::{BuilderAssemblyProfile, build_prepared, profile_prepared_builder};
use pulldown_cmark::{Event, Options, Parser};
use stats_alloc::{INSTRUMENTED_SYSTEM, StatsAlloc};
use std::{alloc::System, ops::Range};
#[global_allocator]
static COUNTER: &StatsAlloc<System> = &INSTRUMENTED_SYSTEM;
#[path = "../examples/support/phase8_fixture.rs"]
mod fixture;

// Independent event-depth model: no SyntaxNode, builder or allocator counters.
fn operation_counts(events: &[(Event<'_>, Range<usize>)]) -> [u64; 8] {
    let mut counts = [1, 0, 0, 0, 0, 1, 0, 0];
    let mut depth = 0;
    for (event, _) in events {
        match event {
            Event::Start(_) => {
                depth += 1;
                counts[0] += 1;
                counts[1] += 1;
                continue;
            }
            Event::End(_) => {
                assert!(depth > 0);
                if depth < 16 {
                    counts[5] += 1;
                }
                depth -= 1;
            }
            _ => counts[2] += 1,
        }
        counts[if depth < 16 { 3 } else { 4 }] += 1;
    }
    assert_eq!(depth, 0);
    counts[7] = counts[..7].iter().sum();
    counts
}

fn check_fixture_operation_authority() {
    let table = include_str!("../../../scripts/phase8-builder-assembly-operations.csv");
    let mut fixtures = 0;
    for row in table.lines().skip(1) {
        let fields: Vec<_> = row.split(',').collect();
        assert_eq!(fields.len(), 12);
        let corpus = fixture::Fixture::from_name(fields[0]).unwrap();
        assert_eq!(corpus.name(), fields[0]);
        let source = corpus.source();
        let events: Vec<_> = Parser::new_ext(&source, Options::from_bits(36254).unwrap())
            .into_offset_iter()
            .collect();
        let ends = events
            .iter()
            .filter(|(e, _)| matches!(e, Event::End(_)))
            .count();
        let mut digest = 0xcbf29ce484222325u64;
        for (event, range) in &events {
            for byte in format!("{event:?}@{range:?}").bytes() {
                digest = (digest ^ u64::from(byte)).wrapping_mul(0x100000001b3);
            }
        }
        assert_eq!(events.len().to_string(), fields[1]);
        assert_eq!(ends.to_string(), fields[2]);
        assert_eq!(digest.to_string(), fields[3]);
        for (value, text) in operation_counts(&events).into_iter().zip(&fields[4..]) {
            assert_eq!(value.to_string(), *text, "{} operation profile", fields[0]);
        }
        fixtures += 1;
    }
    assert_eq!(fixtures, 9);
}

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
    check_fixture_operation_authority();
    let deep_control = format!("{}text\n", "> ".repeat(20));
    for source in [
        String::new(),
        "# heading\n\n[a](note \"owned\") **한🙂** `code` $math$\n".repeat(8),
        format!("{}[deep](note \"title\")\n", "> ".repeat(96)),
        "a *b* c **d** e `f` g [h](note) i\n".repeat(12),
        deep_control.clone(),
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
        let expected_operations = operation_counts(&events);
        if source == deep_control {
            assert_eq!(expected_operations, [22, 21, 1, 16, 6, 16, 0, 82]);
        }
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
        assert_eq!(
            profile.metrics.map(|row| row.operations),
            expected_operations
        );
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
