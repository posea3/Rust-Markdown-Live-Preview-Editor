//! Immutable byte-line lookup owned by one render, with no cross-frame cache.
use glyphon::Cursor;

pub(crate) struct DisplayLineIndex {
    len: usize,
    starts: Vec<usize>,
}
impl DisplayLineIndex {
    pub(crate) fn new(text: &str) -> Self {
        let mut starts = vec![0];
        for (index, byte) in text.bytes().enumerate() {
            if byte == b'\n' {
                starts.push(index + 1);
            }
        }
        Self {
            len: text.len(),
            starts,
        }
    }
    pub(crate) fn cursor(&self, offset: usize) -> Cursor {
        let offset = offset.min(self.len);
        let line = self.starts.partition_point(|start| *start <= offset) - 1;
        Cursor::new(line, offset - self.starts[line])
    }
    #[cfg(feature = "native-host-profiling")]
    pub(crate) fn cursor_with_work(&self, offset: usize) -> (Cursor, u64) {
        let offset = offset.min(self.len);
        let mut comparisons = 0;
        let line = self.starts.partition_point(|start| {
            comparisons += 1;
            *start <= offset
        }) - 1;
        (Cursor::new(line, offset - self.starts[line]), comparisons)
    }
}

#[cfg(test)]
mod tests {
    use super::DisplayLineIndex;

    fn position(index: &DisplayLineIndex, offset: usize) -> (usize, usize) {
        let cursor = index.cursor(offset);
        (cursor.line, cursor.index)
    }

    #[test]
    fn empty_text_and_overshoot_clamp_to_empty_cursor() {
        let index = DisplayLineIndex::new("");
        for offset in [0, 1, usize::MAX] {
            assert_eq!(position(&index, offset), (0, 0));
        }
    }

    #[test]
    fn consecutive_and_trailing_lf_keep_empty_lines() {
        let index = DisplayLineIndex::new("\n\n");
        for (offset, expected) in [(0, (0, 0)), (1, (1, 0)), (2, (2, 0)), (3, (2, 0))] {
            assert_eq!(position(&index, offset), expected);
        }
    }

    #[test]
    fn crlf_and_unicode_offsets_remain_byte_indices() {
        let index = DisplayLineIndex::new("한🙂\r\nx\n");
        for (offset, expected) in [
            (0, (0, 0)),
            (1, (0, 1)),
            (3, (0, 3)),
            (4, (0, 4)),
            (7, (0, 7)),
            (8, (0, 8)),
            (9, (1, 0)),
            (10, (1, 1)),
            (11, (2, 0)),
            (usize::MAX, (2, 0)),
        ] {
            assert_eq!(position(&index, offset), expected);
        }
    }

    #[test]
    fn rebuilt_frame_does_not_reuse_previous_newline_positions() {
        let first = DisplayLineIndex::new("ab\ncd");
        let next = DisplayLineIndex::new("a\nb\ncd");
        assert_eq!(position(&first, 4), (1, 1));
        assert_eq!(position(&next, 4), (2, 0));
        assert_eq!(position(&first, 4), (1, 1));
    }

    #[test]
    fn every_small_fixture_byte_offset_matches_original_conversion() {
        for text in ["plain", "\r\n", "a\r\n한🙂\n\nz", "한🙂"] {
            let index = DisplayLineIndex::new(text);
            for offset in 0..=text.len() + 2 {
                let old = crate::display_offset_to_cursor(text, offset);
                assert_eq!(position(&index, offset), (old.line, old.index));
            }
        }
    }

    #[cfg(feature = "native-host-profiling")]
    #[test]
    fn late_lookup_work_is_bounded_by_line_search_comparisons() {
        let text = "x\n".repeat(16_384);
        let index = DisplayLineIndex::new(&text);
        let (cursor, comparisons) = index.cursor_with_work(text.len());
        assert_eq!((cursor.line, cursor.index), (16_384, 0));
        assert!((1..=16).contains(&comparisons));
    }
}
