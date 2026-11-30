use super::builder::{Counters, Scope, measure, partition};
use stats_alloc::Stats;

#[test]
fn builder_partition_is_exclusive_in_all_six_fields_including_signed_growth() {
    let counts = Counters::default();
    let value = Stats {
        allocations: 2,
        deallocations: 1,
        reallocations: 3,
        bytes_allocated: 200,
        bytes_deallocated: 100,
        bytes_reallocated: -40,
    };
    counts.set(Scope::Children, value);
    counts.set(Scope::Payload, super::allocation::add_counts(value, value));
    counts.set(Scope::Stack, value);
    let parts = partition(
        &counts,
        value,
        (0..5).fold(Stats::default(), |sum, _| {
            super::allocation::add_counts(sum, value)
        }),
    );
    assert_eq!(parts[0], value);
    assert_eq!(parts[1], value);
    assert_eq!(parts[2], value);
    assert_eq!(parts[3], value);
    assert_eq!(parts[4], value);
    assert_eq!(
        parts[5],
        (0..5).fold(Stats::default(), |sum, _| super::allocation::add_counts(
            sum, value
        ))
    );
}

#[test]
fn builder_scopes_execute_once_and_independent_observers_do_not_mix() {
    let a = Counters::default();
    let b = Counters::default();
    let mut calls = 0;
    let result = measure(Some(&a), Scope::Children, || {
        calls += 1;
        measure(Some(&b), Scope::Stack, || 42)
    });
    assert_eq!(result, 42);
    assert_eq!(calls, 1);
    assert_eq!(a.get(Scope::Stack), Stats::default());
    assert_eq!(b.get(Scope::Children), Stats::default());
    assert_eq!(measure(None, Scope::Payload, || 7), 7);
}

#[test]
fn builder_observer_preserves_early_fallback_and_does_not_convert_later_metadata() {
    use super::*;
    use crate::{ParseStatus, RawFallbackReason};
    use std::cell::Cell;
    let seen = Cell::new(0);
    let owned = ownership::Counters::default();
    let counts = Counters::default();
    let events = [
        (Event::Start(Tag::Paragraph), 0..1),
        (Event::End(TagEnd::Strong), 0..1),
        (Event::Code("later".into()), 0..1),
    ]
    .into_iter()
    .inspect(|_| seen.set(seen.get() + 1));
    let syntax = build_snapshot_impl(
        Revision::initial(),
        "x",
        events,
        Some(&owned),
        Some(&counts),
    );
    assert_eq!(
        syntax.status(),
        ParseStatus::RawFallback(RawFallbackReason::MismatchedEndTag)
    );
    assert_eq!(seen.get(), 2);
    assert_eq!(owned.nonzero_cells(), 0);
    assert_eq!(owned.requests(), Stats::default());
}
