#![cfg(feature = "source-text-profiling")]

use mdedit_core::{
    Change, ChangeSet, Document, TextRange, TextSize, Transaction, TransactionKind,
    source_text_profile::{SourceTextStats, reset, snapshot},
};

#[test]
fn counts_real_multichunk_copies_without_changing_snapshot_revisions() {
    reset();
    let original = "한e\u{301}\r\n**bold** tail\n".repeat(4096);
    let mut document = Document::new(&original).unwrap();
    let old = document.snapshot();
    let before = snapshot();
    assert_eq!(old.text(), original);
    let first = snapshot().checked_delta_since(before).unwrap();
    assert_eq!(first.calls, 1);
    assert_eq!(first.input_bytes, original.len() as u64);
    assert!(first.chunks > 1);
    assert!(first.wall_ns > 0);
    assert!(!first.overflowed);

    let point = TextRange::new(TextSize::ZERO, TextSize::ZERO).unwrap();
    document
        .apply(Transaction::new(
            document.revision(),
            ChangeSet::new(vec![Change::new(point, "x")]).unwrap(),
            TransactionKind::Programmatic,
        ))
        .unwrap();
    let edited = document.snapshot();
    assert_ne!(old.revision(), edited.revision());
    assert_eq!(edited.text(), format!("x{original}"));
    assert_eq!(old.text(), original);
    let total = snapshot().checked_delta_since(before).unwrap();
    assert_eq!(total.calls, 3);
    assert_eq!(total.input_bytes, (3 * original.len() + 1) as u64);
    assert!(total.chunks >= first.chunks * 2);
}

#[test]
fn empty_copies_and_document_text_have_explicit_zero_byte_work() {
    reset();
    let document = Document::new("").unwrap();
    assert_eq!(document.snapshot().text(), "");
    assert_eq!(document.text(), "");
    let counts = snapshot();
    assert_eq!(counts.calls, 2);
    assert_eq!(counts.input_bytes, 0);
    assert!(counts.chunks <= 2);
    assert!(!counts.overflowed);
}

#[test]
fn counters_are_thread_local_and_reset_is_detectable() {
    reset();
    assert_eq!(Document::new("parent").unwrap().text(), "parent");
    let parent = snapshot();
    let child = std::thread::spawn(|| {
        reset();
        assert_eq!(Document::new("한").unwrap().snapshot().text(), "한");
        snapshot()
    })
    .join()
    .unwrap();
    assert_eq!(child.calls, 1);
    assert_eq!(child.input_bytes, 3);
    assert_eq!(snapshot(), parent);
    reset();
    assert!(snapshot().checked_delta_since(parent).is_none());
    assert!(
        SourceTextStats {
            overflowed: true,
            ..parent
        }
        .checked_delta_since(parent)
        .is_none()
    );
}
