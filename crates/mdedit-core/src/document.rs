use std::{
    borrow::Cow,
    sync::{Arc, OnceLock},
};

use crop::Rope;
use thiserror::Error;

use crate::{
    AppliedTransaction, Change, ChangeMap, ChangeSet, TextRange, TextRangeError, TextSize,
    Transaction, TransactionError, TransactionKind,
};

fn rope_text(rope: &Rope) -> String {
    #[cfg(feature = "source-text-profiling")]
    let started = std::time::Instant::now();
    #[cfg(feature = "source-text-profiling")]
    let mut chunks = 0;
    // The byte length is exact, including UTF-8 and CRLF. Display's generic
    // ToString path otherwise grows the output while traversing chunks.
    let mut text = String::with_capacity(rope.byte_len());
    for chunk in rope.chunks() {
        text.push_str(chunk);
        #[cfg(feature = "source-text-profiling")]
        {
            chunks += 1;
        }
    }
    #[cfg(feature = "source-text-profiling")]
    crate::source_text_profile::record(rope.byte_len(), chunks, started.elapsed().as_nanos());
    text
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub struct Revision(u64);

impl Revision {
    #[must_use]
    pub const fn initial() -> Self {
        Self(0)
    }

    #[must_use]
    pub const fn get(self) -> u64 {
        self.0
    }

    fn next(self) -> Self {
        Self(self.0.saturating_add(1))
    }
}

#[derive(Clone, Debug)]
pub struct Document {
    rope: Rope,
    revision: Revision,
}

impl Document {
    pub fn new(text: &str) -> Result<Self, DocumentError> {
        TextSize::try_from_usize(text.len())?;
        Ok(Self {
            rope: Rope::from(text),
            revision: Revision::initial(),
        })
    }

    #[must_use]
    pub const fn revision(&self) -> Revision {
        self.revision
    }

    pub fn len(&self) -> Result<TextSize, DocumentError> {
        Ok(TextSize::try_from_usize(self.rope.byte_len())?)
    }

    #[must_use]
    pub fn is_empty(&self) -> bool {
        self.rope.byte_len() == 0
    }

    #[must_use]
    pub fn text(&self) -> String {
        rope_text(&self.rope)
    }

    pub fn slice(&self, range: TextRange) -> Result<String, DocumentError> {
        self.validate_range(range)?;
        Ok(self.rope.byte_slice(range.as_usize_range()).to_string())
    }

    #[must_use]
    pub fn snapshot(&self) -> DocumentSnapshot {
        DocumentSnapshot {
            rope: self.rope.clone(),
            revision: self.revision,
            shared_text: None,
        }
    }

    pub fn apply(
        &mut self,
        transaction: Transaction,
    ) -> Result<AppliedTransaction, TransactionError> {
        if transaction.base_revision != self.revision {
            return Err(TransactionError::StaleRevision {
                expected: transaction.base_revision,
                actual: self.revision,
            });
        }

        let document_len = TextSize::try_from_usize(self.rope.byte_len())
            .map_err(|_| TransactionError::DocumentTooLarge)?;

        for change in transaction.changes.changes() {
            if change.range.end() > document_len {
                return Err(TransactionError::OutOfBounds {
                    range: change.range,
                    document_len,
                });
            }
            if !self.is_char_boundary(change.range.start().to_usize())
                || !self.is_char_boundary(change.range.end().to_usize())
            {
                return Err(TransactionError::InvalidUtf8Boundary {
                    range: change.range,
                });
            }
        }

        let change_map = ChangeMap::from_changes(transaction.changes.changes())?;
        let old_revision = self.revision;
        let history_group = transaction.history_group;

        let mut inverse_changes = Vec::with_capacity(transaction.changes.changes().len());
        for change in transaction.changes.changes() {
            let removed = self
                .rope
                .byte_slice(change.range.as_usize_range())
                .to_string();

            let new_start = change_map
                .map_old_to_new(change.range.start(), crate::Affinity::Before)?
                .offset;
            let inserted_len = change.inserted_len()?;
            let new_end = TextSize::new(
                new_start
                    .get()
                    .checked_add(inserted_len.get())
                    .ok_or(TransactionError::DocumentTooLarge)?,
            );
            let inverse_range = TextRange::new(new_start, new_end)
                .map_err(|_| TransactionError::DocumentTooLarge)?;
            inverse_changes.push(Change::new(inverse_range, removed));
        }

        for change in transaction.changes.changes().iter().rev() {
            self.rope.delete(change.range.as_usize_range());
            if !change.insert.is_empty() {
                self.rope
                    .insert(change.range.start().to_usize(), &change.insert);
            }
        }

        self.revision = self.revision.next();

        let inverse = Transaction {
            base_revision: self.revision,
            changes: ChangeSet::new(inverse_changes)?,
            selection: None,
            kind: TransactionKind::Programmatic,
            history_group,
        };

        Ok(AppliedTransaction {
            old_revision,
            new_revision: self.revision,
            change_map,
            inverse,
            selection_after: transaction.selection,
        })
    }

    fn validate_range(&self, range: TextRange) -> Result<(), DocumentError> {
        let len = self.len()?;
        if range.end() > len {
            return Err(DocumentError::OutOfBounds {
                range,
                document_len: len,
            });
        }
        if !self.is_char_boundary(range.start().to_usize())
            || !self.is_char_boundary(range.end().to_usize())
        {
            return Err(DocumentError::InvalidUtf8Boundary { range });
        }
        Ok(())
    }

    fn is_char_boundary(&self, byte: usize) -> bool {
        self.rope.is_char_boundary(byte)
    }
}

#[derive(Clone)]
pub struct DocumentSnapshot {
    rope: Rope,
    revision: Revision,
    shared_text: Option<Arc<OnceLock<String>>>,
}

// Keep the transient duplicate source out of diagnostics.
impl std::fmt::Debug for DocumentSnapshot {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.debug_struct("DocumentSnapshot")
            .field("rope", &self.rope)
            .field("revision", &self.revision)
            .finish()
    }
}

impl DocumentSnapshot {
    /// A revision and length do not uniquely identify a document. Compare
    /// rope chunks directly when reusing a snapshot across a host operation.
    #[must_use]
    pub fn matches_document(&self, document: &Document) -> bool {
        self.revision == document.revision && self.rope == document.rope
    }

    /// Opt in to one lazy, contiguous UTF-8 copy for a multi-stage read.
    /// Clones made after opting in share the same allocation. Neither the
    /// originating document nor independent snapshots ever retain this cache.
    #[must_use]
    pub fn with_shared_text(mut self) -> Self {
        self.shared_text.get_or_insert_with(Arc::default);
        self
    }

    /// Borrow this snapshot's shared text, or flatten as usual if not opted in.
    /// Only the immutable rope itself can supply the shared text: equal revision
    /// numbers and byte lengths do not identify equivalent documents.
    #[must_use]
    pub fn text_view(&self) -> Cow<'_, str> {
        match &self.shared_text {
            Some(shared) => Cow::Borrowed(shared.get_or_init(|| self.text())),
            None => Cow::Owned(self.text()),
        }
    }

    /// Stop retaining the flat copy before keeping this snapshot long-term.
    /// Other opted-in clones must also be released or dropped to free it.
    pub fn release_shared_text(&mut self) {
        self.shared_text = None;
    }

    #[must_use]
    pub const fn revision(&self) -> Revision {
        self.revision
    }

    #[must_use]
    pub fn text(&self) -> String {
        rope_text(&self.rope)
    }

    pub fn len(&self) -> Result<TextSize, TextRangeError> {
        TextSize::try_from_usize(self.rope.byte_len())
    }
}

#[derive(Clone, Debug, Error, PartialEq, Eq)]
pub enum DocumentError {
    #[error(transparent)]
    TextRange(#[from] TextRangeError),

    #[error("range {range:?} is outside document length {document_len:?}")]
    OutOfBounds {
        range: TextRange,
        document_len: TextSize,
    },

    #[error("range {range:?} is not on a UTF-8 character boundary")]
    InvalidUtf8Boundary { range: TextRange },
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{Change, ChangeSet};

    fn range(start: u32, end: u32) -> TextRange {
        TextRange::new(TextSize::new(start), TextSize::new(end)).unwrap()
    }

    #[test]
    fn shared_text_is_opt_in_local_to_immutable_snapshot_clones() {
        use std::borrow::Cow;
        let original = "abc\r\n한글 中文 日本語 👋🏽\n".repeat(600);
        let mut doc = Document::new(&original).unwrap();
        let plain = doc.snapshot();
        assert!(matches!(plain.text_view(), Cow::Owned(_)));
        let mut shared = plain.clone().with_shared_text();
        let mut clone = shared.clone().with_shared_text();
        assert!(matches!(clone.text_view(), Cow::Borrowed(_)));
        assert_eq!(shared.text_view().as_ptr(), clone.text_view().as_ptr());
        assert_eq!(shared.text_view(), original);
        let mut owned = shared.text();
        owned.clear();
        assert_eq!(shared.text_view(), original);

        let other = Document::new(&"x".repeat(original.len()))
            .unwrap()
            .snapshot()
            .with_shared_text();
        assert_eq!(other.revision(), shared.revision());
        assert_eq!(other.len(), shared.len());
        assert_ne!(other.text_view(), shared.text_view());

        doc.apply(Transaction::new(
            doc.revision(),
            ChangeSet::single(Change::new(range(0, 3), "xyz")),
            TransactionKind::Typing,
        ))
        .unwrap();
        assert_eq!(shared.text_view(), original);
        let changed = doc.snapshot().with_shared_text();
        assert_eq!(changed.text_view(), doc.text());
        assert_ne!(changed.text_view(), shared.text_view());

        clone.release_shared_text();
        assert!(matches!(clone.text_view(), Cow::Owned(_)));
        assert!(matches!(shared.text_view(), Cow::Borrowed(_)));
        shared.release_shared_text();
        assert!(matches!(shared.text_view(), Cow::Owned(_)));
        assert_eq!(shared.text_view(), original);
    }

    #[cfg(feature = "source-text-profiling")]
    #[test]
    fn shared_text_counts_only_real_rope_traversals() {
        use crate::source_text_profile;
        for source in ["", "plain", "한국어\r\n日本語\n中文"] {
            let doc = Document::new(source).unwrap();
            let before = source_text_profile::snapshot();
            let mut snapshot = doc.snapshot().with_shared_text();
            let clone = snapshot.clone();
            assert_eq!(source_text_profile::snapshot(), before);
            assert_eq!(clone.text_view(), source);
            assert_eq!(snapshot.text_view(), source);
            assert_eq!(snapshot.text_view(), source);
            let delta = source_text_profile::snapshot()
                .checked_delta_since(before)
                .unwrap();
            assert_eq!((delta.calls, delta.input_bytes), (1, source.len() as u64));
            snapshot.release_shared_text();
            assert_eq!(snapshot.text_view(), source);
            let delta = source_text_profile::snapshot()
                .checked_delta_since(before)
                .unwrap();
            assert_eq!(
                (delta.calls, delta.input_bytes),
                (2, 2 * source.len() as u64)
            );
        }
    }

    #[test]
    fn applies_replacement_and_builds_inverse() {
        let mut doc = Document::new("abcdef").unwrap();
        let tx = Transaction::new(
            doc.revision(),
            ChangeSet::single(Change::new(range(2, 4), "XYZ")),
            TransactionKind::Typing,
        );
        let applied = doc.apply(tx).unwrap();
        assert_eq!(doc.text(), "abXYZef");

        let inverse = applied.inverse;
        doc.apply(inverse).unwrap();
        assert_eq!(doc.text(), "abcdef");
    }

    #[test]
    fn applies_multiple_changes_in_source_coordinates() {
        let mut doc = Document::new("abcdefghij").unwrap();
        let changes = ChangeSet::new(vec![
            Change::new(range(1, 3), "X"),
            Change::new(range(7, 9), "YZ"),
        ])
        .unwrap();

        doc.apply(Transaction::new(
            doc.revision(),
            changes,
            TransactionKind::Programmatic,
        ))
        .unwrap();

        assert_eq!(doc.text(), "aXdefgYZj");
    }

    #[test]
    fn rejects_mid_codepoint_edit() {
        let mut doc = Document::new("한글").unwrap();
        let tx = Transaction::new(
            doc.revision(),
            ChangeSet::single(Change::new(range(1, 1), "x")),
            TransactionKind::Typing,
        );

        assert!(matches!(
            doc.apply(tx),
            Err(TransactionError::InvalidUtf8Boundary { .. })
        ));
    }

    #[test]
    fn preserves_crlf_exactly_through_edit_and_inverse() {
        let original = "a\r\nb\r\n";
        let mut doc = Document::new(original).unwrap();
        let tx = Transaction::new(
            doc.revision(),
            ChangeSet::single(Change::new(range(3, 4), "B")),
            TransactionKind::Typing,
        );

        let applied = doc.apply(tx).unwrap();
        assert_eq!(doc.text(), "a\r\nB\r\n");
        doc.apply(applied.inverse).unwrap();
        assert_eq!(doc.text(), original);
    }

    #[test]
    fn large_unicode_replacement_crosses_chunks_and_preserves_snapshots_through_inverse() {
        let original = "한글🙂\r\nabc".repeat(100_000);
        let replacement = "교체🙂\r\nXYZ".repeat(2048);
        let mut doc = Document::new(&original).unwrap();
        let old = doc.snapshot();
        let edited_range = range(45_000, 75_000);
        // This pins the input class using the actual rope, rather than
        // assuming a particular crop leaf size from source byte length.
        assert!(
            doc.rope
                .byte_slice(edited_range.as_usize_range())
                .chunks()
                .count()
                >= 4
        );
        let expected = [&original[..45_000], &replacement, &original[75_000..]].concat();
        let applied = doc
            .apply(Transaction::new(
                doc.revision(),
                ChangeSet::single(Change::new(edited_range, replacement)),
                TransactionKind::Typing,
            ))
            .unwrap();
        let edited = doc.snapshot();
        assert_eq!(doc.text(), expected);
        assert_eq!(edited.text(), expected);
        assert_eq!(old.text(), original);
        assert!(edited.revision() > old.revision());
        doc.apply(applied.inverse).unwrap();
        assert_eq!(doc.text(), original);
        assert_eq!(doc.snapshot().text(), original);
        assert_eq!(old.text(), original);
        assert_eq!(edited.text(), expected);
        assert!(doc.revision() > edited.revision());
    }

    #[test]
    fn one_megabyte_document_round_trips_small_edit() {
        let original = "a".repeat(1024 * 1024);
        let mut doc = Document::new(&original).unwrap();
        let tx = Transaction::new(
            doc.revision(),
            ChangeSet::single(Change::new(range(500_000, 500_001), "XYZ")),
            TransactionKind::Typing,
        );

        let applied = doc.apply(tx).unwrap();
        doc.apply(applied.inverse).unwrap();
        assert_eq!(doc.text(), original);
    }
}
