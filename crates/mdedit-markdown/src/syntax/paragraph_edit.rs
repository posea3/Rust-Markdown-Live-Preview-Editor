//! Narrow host fast path. Only syntax is reusable. Consumers still scan
//! extensions, reconcile block IDs and rebuild all projections for the new revision.

use mdedit_core::{Document, DocumentSnapshot, TextRange, TextSize};

use super::{ParseStatus, SyntaxKind, SyntaxNode, SyntaxSnapshot};
use crate::{MarkdownDialect, MarkdownParser, PulldownCmarkParser};

/// Keep the source, dialect and its tree inseparable: a revision number and
/// length alone cannot establish the origin of an arbitrary SyntaxSnapshot.
pub struct ParsedSource {
    document: DocumentSnapshot,
    dialect: MarkdownDialect,
    syntax: SyntaxSnapshot,
}

impl ParsedSource {
    #[must_use]
    pub fn parse(document: DocumentSnapshot, dialect: MarkdownDialect) -> Self {
        let syntax = PulldownCmarkParser.parse(&document, &dialect);
        Self {
            document,
            dialect,
            syntax,
        }
    }

    #[must_use]
    pub fn document(&self) -> &DocumentSnapshot {
        &self.document
    }

    #[must_use]
    pub fn syntax(&self) -> &SyntaxSnapshot {
        &self.syntax
    }

    /// Try a small insertion ending at `caret`. None leaves this pair untouched;
    /// the caller must do a normal parse. Success reports bytes passed to the
    /// parser (old paragraph proof + replacement), not bytes scanned or moved.
    #[must_use]
    pub fn try_paragraph_insert(
        &mut self,
        next: &DocumentSnapshot,
        caret: TextSize,
    ) -> Option<usize> {
        if self.dialect != MarkdownDialect::obsidian()
            || self.syntax.status != ParseStatus::Parsed
            || self.document.revision().get().checked_add(1)? != next.revision().get()
        {
            return None;
        }
        let len = next.len().ok()?;
        let delta = len.get().checked_sub(self.syntax.source_len.get())?;
        if !(3..=96).contains(&delta) || delta % 3 != 0 {
            return None;
        }
        let at = TextSize::new(caret.get().checked_sub(delta)?);
        let children = &self.syntax.root.children;
        let index = children.partition_point(|node| node.range.end() < at);
        let block = children.get(index)?;
        let range = block.range.as_usize_range();
        if block.kind != SyntaxKind::Paragraph || range.len() > 4096 || at <= block.range.start() {
            return None;
        }

        // No guesses based on caret/revision or hashes. Require a single exact
        // insertion and no other source changes, even across rope leaves.
        let old = self.document.text();
        let new = next.text();
        let pos = at.to_usize();
        let end = caret.to_usize();
        if !new.get(pos..end)?.chars().all(is_syllable)
            || old.get(..pos)? != new.get(..pos)?
            || old.get(pos..)? != new.get(end..)?
        {
            return None;
        }

        // Every vendored reference definition ends its label with literal ]:.
        // References anywhere can change: the expansion limit depends on the
        // whole source length. Exclude footnote definitions the same way.
        if old.contains("]:") {
            return None;
        }

        let before = &old[..range.start];
        let after = &old[range.end..];
        let prefix = old.get(range.start..pos)?;
        let paragraph = &old[range.clone()];
        let body = paragraph
            .strip_suffix("\r\n")
            .or_else(|| paragraph.strip_suffix('\n'))
            .unwrap_or(paragraph);

        // An unindented top-level paragraph, separated by actual blank lines
        // (or document boundaries). Its first word remains a word. No line
        // structure, HTML, escapes, code, math, table or definition syntax.
        // Allow local emphasis and wiki links; *never* infer their flanking
        // from the previous tree. Re-run the same parser on the entire line.
        // The old/new paragraph proof compares nested nodes. Bound its
        // depth even for an adversarial run of delimiters.
        if body
            .bytes()
            .filter(|c| matches!(c, b'*' | b'_' | b'~' | b'['))
            .count()
            > 64
            || old
                .get(pos..range.end)?
                .chars()
                .next()
                .is_some_and(|c| !c.is_ascii() && !is_syllable(c))
            || !(before.is_empty() || before.ends_with("\n\n") || before.ends_with("\n\r\n"))
            || !(after.is_empty() || after.starts_with('\n') || after.starts_with("\r\n"))
            || (!after.is_empty() && !paragraph.ends_with('\n'))
            || !prefix.starts_with(is_letter)
            || !prefix.chars().all(|c| c == ' ' || is_letter(c))
            || !body
                .chars()
                .all(|c| !c.is_ascii() || c.is_ascii_alphanumeric() || " .,!?*_~[]".contains(c))
        {
            return None;
        }

        // Reject even a syntactically ordinary line if it behaved differently
        // in its original context. Do every fallible check before mutation.
        if parse_line(paragraph, block.range.start(), self.dialect)? != *block {
            return None;
        }
        let replacement = new.get(range.start..range.end.checked_add(delta as usize)?)?;
        let parsed = parse_line(replacement, block.range.start(), self.dialect)?;
        let root_range = TextRange::new(TextSize::ZERO, len).ok()?;

        let children = &mut self.syntax.root.children;
        children[index] = parsed;
        shift(&mut children[index + 1..], delta);
        self.syntax.root.range = root_range;
        self.syntax.source_len = len;
        self.syntax.revision = next.revision();
        self.document = next.clone();
        Some(paragraph.len() + replacement.len())
    }
}

fn is_syllable(c: char) -> bool {
    ('가'..='힣').contains(&c)
}

fn is_letter(c: char) -> bool {
    c.is_ascii_alphabetic() || is_syllable(c)
}

fn parse_line(text: &str, base: TextSize, dialect: MarkdownDialect) -> Option<SyntaxNode> {
    let line = Document::new(text).ok()?.snapshot();
    let mut parsed = PulldownCmarkParser.parse(&line, &dialect);
    if parsed.status != ParseStatus::Parsed || parsed.root.children.len() != 1 {
        return None;
    }
    let mut node = parsed.root.children.pop()?;
    if node.kind != SyntaxKind::Paragraph || node.range != parsed.root.range {
        return None;
    }
    shift(std::slice::from_mut(&mut node), base.get());
    Some(node)
}

// SyntaxMetadata owns values, not offsets. The next document length bounds
// every translated range. Keep scratch storage proportional to depth rather
// than the number of siblings; no recursion or cloned syntax.
fn shift(nodes: &mut [SyntaxNode], delta: u32) {
    let mut stack = vec![nodes.iter_mut()];
    while let Some(siblings) = stack.last_mut() {
        let Some(node) = siblings.next() else {
            stack.pop();
            continue;
        };
        node.range = TextRange::new(
            TextSize::new(node.range.start().get() + delta),
            TextSize::new(node.range.end().get() + delta),
        )
        .expect("translation preserves source order");
        if !node.children.is_empty() {
            stack.push(node.children.iter_mut());
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use mdedit_core::{Change, ChangeSet, Transaction, TransactionKind};

    fn edit(source: &str, index: usize, insert: &str) -> (Document, TextSize) {
        let mut document = Document::new(source).unwrap();
        let at = TextSize::try_from_usize(index).unwrap();
        document
            .apply(Transaction::new(
                document.revision(),
                ChangeSet::single(Change::new(TextRange::empty(at), insert)),
                TransactionKind::Typing,
            ))
            .unwrap();
        (
            document,
            TextSize::try_from_usize(index + insert.len()).unwrap(),
        )
    }

    #[test]
    fn rejected_updates_never_relabel_or_partially_shift_cached_syntax() {
        let source = "Plain example\n\n![alt](img)\n\n# 마지막\n";
        let mut pair = ParsedSource::parse(
            Document::new(source).unwrap().snapshot(),
            MarkdownDialect::obsidian(),
        );
        let (next, caret) = edit(source, 6, "한");
        let (other, _) = edit(&source.replace("img", "bad"), 6, "한");
        let (prefix, _) = edit(&source.replace("Plain", "Other"), 6, "한");
        let (not_hangul, _) = edit(source, 6, "abc");
        let mut stale = next.clone();
        stale
            .apply(Transaction::new(
                stale.revision(),
                ChangeSet::single(Change::new(TextRange::empty(caret), "글")),
                TransactionKind::Typing,
            ))
            .unwrap();
        let old = pair.syntax().clone();
        for (candidate, hint) in [
            (next.snapshot(), TextSize::new(8)),
            (next.snapshot(), TextSize::new(u32::MAX)),
            (other.snapshot(), caret),
            (prefix.snapshot(), caret),
            (not_hangul.snapshot(), caret),
            (stale.snapshot(), TextSize::new(caret.get() + 3)),
        ] {
            assert_eq!(pair.try_paragraph_insert(&candidate, hint), None);
            assert_eq!(*pair.syntax(), old);
            assert_eq!(pair.document().text(), source);
        }
        let bytes = pair.try_paragraph_insert(&next.snapshot(), caret);
        assert_eq!(bytes, Some(2 * "Plain example\n".len() + "한".len()));
        assert_eq!(
            *pair.syntax(),
            PulldownCmarkParser.parse(&next.snapshot(), &MarkdownDialect::obsidian())
        );
        for dialect in [
            MarkdownDialect::gfm(),
            MarkdownDialect::commonmark(),
            MarkdownDialect::extended(),
        ] {
            let mut pair = ParsedSource::parse(Document::new(source).unwrap().snapshot(), dialect);
            assert_eq!(pair.try_paragraph_insert(&next.snapshot(), caret), None);
        }
    }

    #[test]
    fn single_line_marker_flanking_and_shifted_metadata_match_full_obsidian_parse() {
        for suffix in [
            "*word*",
            "**word**",
            "_word_",
            "~~word~~",
            "*한글**🙂*",
            "[[문서]]",
            "a🙂",
            "[missing]",
            " This is *a **b** c*",
            "***갈***",
            "[[one]][[two]]",
            "___word___",
        ] {
            for prefix in ["Word", "Word ", "한글", "한글  "] {
                for line_break in ["\n", "\r\n"] {
                    let gap = line_break.repeat(2);
                    let head = format!("> **앞**{gap}{prefix}");
                    let text = format!(
                        "{head}{suffix}{gap}![x](img \"title\")\n\n|a|b|\n|-|-|\n|1|2|\n\n- [x] task\n\n$$x$$\n\n~~~rs\n한글\n~~~\n\n끝"
                    );
                    let (next, caret) = edit(&text, head.len(), "한");
                    let mut pair = ParsedSource::parse(
                        Document::new(&text).unwrap().snapshot(),
                        MarkdownDialect::obsidian(),
                    );
                    assert!(
                        pair.try_paragraph_insert(&next.snapshot(), caret).is_some(),
                        "{head:?} {suffix:?}"
                    );
                    assert_eq!(
                        *pair.syntax(),
                        PulldownCmarkParser.parse(&next.snapshot(), &MarkdownDialect::obsidian()),
                        "{text:?}"
                    );
                }
            }
        }
    }
}
