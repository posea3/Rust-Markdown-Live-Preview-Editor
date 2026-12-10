#![cfg(feature = "child-payload-profiling")]
use mdedit_core::Document;
use mdedit_markdown::{ChildPayloadProfile, build_prepared, profile_prepared_child_payload};
use pulldown_cmark::{Event, Options, Parser};
use stats_alloc::{INSTRUMENTED_SYSTEM, StatsAlloc};
use std::alloc::System;
#[global_allocator]
static COUNTER: &StatsAlloc<System> = &INSTRUMENTED_SYSTEM;
#[path = "../examples/support/phase8_fixture.rs"]
mod fixture;

// Independent topology walk: only frame child counts, no production buffers or counters.
fn expected_operations(events: &[(Event<'_>, std::ops::Range<usize>)]) -> [u64; 16] {
    let mut rows = [0; 16];
    let mut frames = vec![(0usize, 0usize)];
    rows[0] = 1;
    fn finish(rows: &mut [u64; 16], depth: usize, count: usize) {
        if depth < 16 {
            rows[match count {
                0 => 7,
                1 => 8,
                2..=4 => 9,
                _ => 10,
            }] += 1;
        }
    }
    for (event, _) in events {
        match event {
            Event::Start(_) => {
                rows[0] += 1;
                rows[1] += 1;
                frames.push((0, 0));
                continue;
            }
            Event::End(_) => {
                let depth = frames.len() - 1;
                let (count, _) = frames.pop().unwrap();
                assert!(depth > 0);
                finish(&mut rows, depth, count);
            }
            _ => {
                rows[13] += 1;
                if matches!(
                    event,
                    Event::Code(_)
                        | Event::InlineMath(_)
                        | Event::DisplayMath(_)
                        | Event::FootnoteReference(_)
                ) {
                    rows[11] += 1;
                    rows[12] += 1;
                }
            }
        }
        let depth = frames.len() - 1;
        let (count, capacity) = frames.last_mut().unwrap();
        if depth >= 16 {
            rows[6] += 1;
        } else if *count < 4 {
            rows[2] += 1;
        } else if *count == 4 {
            rows[3] += 1;
            *capacity = 8;
        } else if *count == *capacity {
            rows[4] += 1;
            *capacity = match (depth >= 8, *capacity) {
                (true, 8) => 12,
                (true, 12) => 16,
                _ => *capacity * 2,
            };
        } else {
            rows[5] += 1;
        }
        *count += 1;
    }
    assert_eq!(frames.len(), 1);
    finish(&mut rows, 0, frames[0].0);
    rows[15] = rows[..15].iter().sum();
    rows
}

fn check_operation_authority() {
    let mut actual=vec!["fixture,events,ends,digest,frames,tag_payload,push_inline,spill_alloc,spill_grow,spill_push,deep_push,finish_empty,finish_single,finish_multi,finish_spilled,leaf_string,leaf_metadata,leaf_other,other,total".to_owned()];
    for name in [
        "mixed-10kb",
        "mixed-100kb",
        "mixed-1mb",
        "mixed-10mb",
        "single-line",
        "metadata-dense",
        "metadata-scalars",
        "deep-single",
        "deep-wide",
    ] {
        let f = fixture::Fixture::from_name(name).unwrap();
        assert_eq!(f.name(), name);
        let source = f.source();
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
        let ops = expected_operations(&events);
        let text = format!(
            "{name},{},{ends},{digest},{}",
            events.len(),
            ops.map(|n| n.to_string()).join(",")
        );
        println!("AUTHORITY,{text}");
        actual.push(text);
    }
    let expected =
        include_str!("../../../scripts/phase8-child-payload-operations.csv").replace("\r\n", "\n");
    assert_eq!(
        expected,
        actual.join("\n") + "\n",
        "independent event/depth/shape authority"
    );
}

fn reconcile(p: &ChildPayloadProfile) {
    assert_eq!(ChildPayloadProfile::NAMES.len(), 16);
    let rows = &p.metrics;
    macro_rules! sum {
        ($field:ident) => {
            assert_eq!(rows[15].$field, rows[..15].iter().map(|r| r.$field).sum())
        };
    }
    sum!(operations);
    sum!(allocations);
    sum!(deallocations);
    sum!(reallocations);
    sum!(bytes_allocated);
    sum!(bytes_deallocated);
    sum!(bytes_reallocated);
}

#[test]
fn detail_scopes_reconcile_real_values_owned_payloads_shapes_and_fallbacks() {
    check_operation_authority();
    let mut seen = [false; 14];
    for source in [
        String::new(),
        "# heading\n\nplain **한🙂** `owned` $math$ [a](note \"title\")\n".repeat(6),
        format!("{}text `deep`\n", "> ".repeat(96)),
        "a *b* c **d** e `f` g [h](note) i\n".repeat(64),
        format!(
            "{}{}\n",
            "> ".repeat(9),
            "a *b* c **d** e `f` g ".repeat(64)
        ),
        "[^a][^a][^a]\n\n[^a]: x\n".to_owned(),
    ] {
        let doc = Document::new(&source).unwrap();
        let mut events: Vec<_> = Parser::new_ext(&source, Options::from_bits(36254).unwrap())
            .into_offset_iter()
            .collect();
        let expected = build_prepared(doc.revision(), &source, events.clone());
        let operations = expected_operations(&events);
        let (tree, profile) =
            profile_prepared_child_payload(doc.revision(), &source, events.drain(..));
        assert!(events.is_empty());
        assert_eq!(tree, expected);
        assert_eq!(
            format!("{:?}", tree.root()),
            format!("{:?}", expected.root())
        );
        reconcile(&profile);
        assert_eq!(profile.metrics.map(|row| row.operations), operations);
        for (flag, row) in seen.iter_mut().zip(profile.metrics) {
            *flag |= row.operations > 0;
        }
        if source.contains("owned") {
            assert!(profile.metrics[11].operations > 0);
            assert!(profile.metrics[12].allocations > 0);
        }
        drop(events);
        drop(source);
        assert_eq!(tree, expected);
        assert_eq!(tree.clone(), tree);
    }
    // The corpus exercises inline, spill, growth/reuse, all finish shapes and deep storage.
    assert!(
        seen.into_iter().all(|value| value),
        "scope coverage: {seen:?}"
    );
    let source = "한🙂";
    let doc = Document::new(source).unwrap();
    for events in [
        vec![(Event::Text("invalid".into()), 1..2)],
        vec![(
            Event::End(pulldown_cmark::TagEnd::Paragraph),
            0..source.len(),
        )],
        vec![(
            Event::Start(pulldown_cmark::Tag::Paragraph),
            0..source.len(),
        )],
    ] {
        let expected = build_prepared(doc.revision(), source, events.clone());
        let (actual, profile) = profile_prepared_child_payload(doc.revision(), source, events);
        assert_eq!(actual, expected);
        reconcile(&profile);
    }
}
