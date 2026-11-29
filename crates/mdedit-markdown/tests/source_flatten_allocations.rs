#![cfg(feature = "parse-allocation-profiling")]
use mdedit_core::{Change, ChangeSet, Document, TextRange, TextSize, Transaction, TransactionKind};
use stats_alloc::{INSTRUMENTED_SYSTEM, StatsAlloc};
use std::{alloc::System, hint::black_box};

#[global_allocator]
static COUNTER: &StatsAlloc<System> = &INSTRUMENTED_SYSTEM;

fn check_text(expected: &str, flatten: impl FnOnce() -> String) {
    let before = COUNTER.stats();
    let actual = flatten();
    black_box(&actual);
    let work = COUNTER.stats() - before;
    assert_eq!(actual, expected);
    assert_eq!(
        work.reallocations, 0,
        "flattening should not grow its output"
    );
    assert!(
        work.bytes_allocated <= expected.len() + 512,
        "flattening requested {} bytes for {} source bytes",
        work.bytes_allocated,
        expected.len()
    );
}

#[test]
fn chunked_unicode_crlf_text_and_old_snapshots_flatten_without_output_growth() {
    let empty = Document::new("").unwrap();
    check_text("", || empty.text());
    check_text("", || empty.snapshot().text());
    let original = "한글🙂\r\nabc".repeat(100_000);
    let mut document = Document::new(&original).unwrap();
    let old = document.snapshot();
    check_text(&original, || document.text());
    check_text(&original, || old.text());
    let replacement = "교체🙂\r\n";
    let expected = [&original[..15], replacement, &original[30..]].concat();
    document
        .apply(Transaction::new(
            document.revision(),
            ChangeSet::single(Change::new(
                TextRange::new(TextSize::new(15), TextSize::new(30)).unwrap(),
                replacement,
            )),
            TransactionKind::Typing,
        ))
        .unwrap();
    assert_ne!(document.revision(), old.revision());
    check_text(&expected, || document.text());
    check_text(&expected, || document.snapshot().text());
    check_text(&original, || old.text());
}
