//! Narrow host fast path. ParsedSource retains its own scan and delimiters.
//! Consumers still reconcile block IDs and publish a new projection per revision.

use mdedit_core::{Document, DocumentSnapshot, Revision, TextRange, TextSize};

use super::{ParseStatus, SyntaxKind, SyntaxNode, SyntaxSnapshot};
use crate::{
    DelimiterError, DelimiterResolver, DelimiterSnapshot, ExtensionError, ExtensionSet,
    ExtensionSnapshot, MarkdownDialect, MarkdownParser, PulldownCmarkParser,
    extension::collect_obsidian_protected_ranges, obsidian_extension_set,
};

/// Keep the source, dialect and its tree inseparable: a revision number and
/// length alone cannot establish the origin of an arbitrary SyntaxSnapshot.
pub struct ParsedSource {
    document: DocumentSnapshot,
    dialect: MarkdownDialect,
    syntax: SyntaxSnapshot,
    obsidian: Option<ExtensionSnapshot>,
    delimiters: Option<DelimiterSnapshot>,
    // Only the last proven snapshot pair is eligible, never a chain.
    edited_paragraph: Option<(Revision, TextRange, usize)>,
}

impl ParsedSource {
    #[must_use]
    pub fn parse(document: DocumentSnapshot, dialect: MarkdownDialect) -> Self {
        let syntax = PulldownCmarkParser.parse(&document, &dialect);
        Self {
            document,
            dialect,
            syntax,
            obsidian: None,
            delimiters: None,
            edited_paragraph: None,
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

    /// Release the temporary source text held during one host refresh.
    pub fn release_shared_text(&mut self) {
        self.document.release_shared_text();
    }

    /// Resolve punctuation for this source and syntax only. The cached
    /// result survives a proven local edit; a miss uses the full resolver.
    pub fn prepare_delimiters(&mut self) -> Result<(), DelimiterError> {
        if self.delimiters.is_none() {
            self.delimiters = Some(DelimiterResolver.resolve(&self.document, &self.syntax)?);
        }
        Ok(())
    }

    #[must_use]
    pub fn delimiters(&self) -> Option<&DelimiterSnapshot> {
        self.delimiters.as_ref()
    }

    /// Prepare the built-in Obsidian metadata for this exact parsed source.
    /// Pass the previously returned set to retain its identity if an edit
    /// preserved the scan. A missing or invalidated set always makes a fresh
    /// built-in scan. Unrelated registries are discarded, not run: use
    /// ExtensionSet::scan directly for application-supplied extensions.
    pub fn prepare_obsidian_scan(
        &mut self,
        previous: Option<ExtensionSet>,
    ) -> Result<ExtensionSet, ExtensionError> {
        #[cfg(feature = "cost-profiling")]
        let previous = previous.filter(|_| !crate::cost_profile::is_baseline());
        if let (Some(scanners), Some(scan)) = (previous, &self.obsidian)
            && scanners.configuration_id() == scan.configuration_id()
        {
            return Ok(scanners);
        }
        let scanners = obsidian_extension_set();
        self.obsidian = Some(scanners.scan(&self.document, &self.syntax)?);
        self.edited_paragraph = None;
        Ok(scanners)
    }

    /// None until prepared or when editing invalidated the previous scan.
    #[must_use]
    pub fn obsidian_extensions(&self) -> Option<&ExtensionSnapshot> {
        self.obsidian.as_ref()
    }

    /// Return the old range and new node only for a proven net edit
    /// preserving this pair's own built-in scanner. A fresh parse/scan always
    /// gets a new set, even if caller-supplied revisions and lengths coincide.
    /// This guarantee is specific to ParsedSource, not arbitrary scanner IDs.
    #[must_use]
    pub fn paragraph_after_scan(
        &self,
        revision: Revision,
        scan: crate::ExtensionConfigId,
    ) -> Option<(TextRange, &SyntaxNode)> {
        let (base, old, index) = self.edited_paragraph?;
        if self.obsidian.as_ref()?.configuration_id() != scan || revision != base {
            return None;
        }
        Some((old, self.syntax.root.children.get(index)?))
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
        let delta = next
            .len()
            .ok()?
            .get()
            .checked_sub(self.syntax.source_len.get())?;
        let at = TextSize::new(caret.get().checked_sub(delta)?);
        self.try_paragraph_edit(next, TextRange::empty(at), caret)
    }

    /// Try replacing an old range by a new one with the same start ending
    /// at the new caret. The proposed range and revision are not trusted:
    /// both snapshots must agree outside the edit. Failure leaves the pair
    /// untouched, success reports the bytes passed to the local parser.
    #[must_use]
    pub fn try_paragraph_edit(
        &mut self,
        next: &DocumentSnapshot,
        replaced: TextRange,
        caret: TextSize,
    ) -> Option<usize> {
        if self.document.revision().get().checked_add(1)? != next.revision().get() {
            return None;
        }
        self.apply_paragraph_edit(next, replaced, caret)
    }

    /// A committed word and its following separator may arrive as two edits
    /// before the host redraws. Only certify their *net* effect between the
    /// two actual snapshots, never the unseen intermediate revision. This
    /// does not combine editor transactions or change undo boundaries.
    #[must_use]
    pub fn try_coalesced_word_insert(
        &mut self,
        next: &DocumentSnapshot,
        at: TextSize,
        caret: TextSize,
    ) -> Option<usize> {
        if self.document.revision().get().checked_add(2)? != next.revision().get()
            || caret.get().checked_sub(at.get())? > 96
        {
            return None;
        }
        let source = next.text_view();
        let mut chars = source.get(at.to_usize()..caret.to_usize())?.chars();
        let last = chars.next_back()?;
        if !(last == ' ' || is_sentence_punctuation(last))
            || chars.as_str().is_empty()
            || !chars.all(|c| is_letter(c) || c.is_ascii_digit())
        {
            return None;
        }
        drop(source);
        self.apply_paragraph_edit(next, TextRange::empty(at), caret)
    }

    fn apply_paragraph_edit(
        &mut self,
        next: &DocumentSnapshot,
        replaced: TextRange,
        caret: TextSize,
    ) -> Option<usize> {
        if self.dialect != MarkdownDialect::obsidian() || self.syntax.status != ParseStatus::Parsed
        {
            return None;
        }
        let len = next.len().ok()?;
        let at = replaced.start();
        let inserted = TextRange::new(at, caret).ok()?;
        if inserted.len().get().max(replaced.len().get()) > 96
            || self
                .syntax
                .source_len
                .get()
                .checked_sub(replaced.end().get())?
                != len.get().checked_sub(caret.get())?
        {
            return None;
        }
        let children = &self.syntax.root.children;
        let index = children.partition_point(|node| node.range.end() < at);
        let block = children.get(index)?;
        let range = block.range.as_usize_range();
        if block.kind != SyntaxKind::Paragraph
            || range.len() > 4096
            || at <= block.range.start()
            || replaced.end() > block.range.end()
        {
            return None;
        }

        // Verify all unchanged bytes even across rope leaves. Both changed
        // slices use only simple text and safe punctuation. Never cut through a
        // UTF-8 scalar.
        let old = self.document.text_view();
        let new = next.text_view();
        let pos = at.to_usize();
        let end = replaced.end().to_usize();
        let removed = old.get(replaced.as_usize_range())?;
        let added = new.get(inserted.as_usize_range())?;
        if removed == added
            || !removed.chars().chain(added.chars()).all(is_edit_char)
            || old.get(..pos)? != new.get(..pos)?
            || old.get(end..)? != new.get(caret.to_usize()..)?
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
        let suffix = old.get(end..range.end)?;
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
            || suffix
                .chars()
                .next()
                .is_some_and(|c| !c.is_ascii() && !is_letter(c) && !is_sentence_punctuation(c))
            || !(before.is_empty() || before.ends_with("\n\n") || before.ends_with("\n\r\n"))
            || !(after.is_empty() || after.starts_with('\n') || after.starts_with("\r\n"))
            || (!after.is_empty() && !paragraph.ends_with('\n'))
            || !prefix.starts_with(is_letter)
            || !prefix.chars().all(is_prefix_char)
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
        // The whole old body excludes colons, and neither edit slice
        // accepts colons, so deletion cannot create a new definition.
        let new_end = range.end.checked_sub(end)?.checked_add(caret.to_usize())?;
        let replacement = new.get(range.start..new_end)?;
        if replacement.len() > 4096 {
            return None;
        }
        let parsed = parse_line(replacement, block.range.start(), self.dialect)?;
        let root_range = TextRange::new(TextSize::ZERO, len).ok()?;

        // Wiki delimiters can only appear in the byte-identical suffix:
        // neither the prefix nor the edit can contain brackets or escapes.
        // But inserting or deleting a separator between ! and [[ can toggle
        // an embed, including its overlap policy. Rescan at that boundary.
        // The body still excludes %, =, > and ^ (comments, highlights,
        // callouts and block IDs). Protection or crossing ranges invalidate
        // the scan independently, including suppressed diagnostics.
        if let Some(scan) = &mut self.obsidian
            && ((prefix.ends_with('!') && suffix.starts_with("[["))
                || !collect_obsidian_protected_ranges(block).is_empty()
                || !collect_obsidian_protected_ranges(&parsed).is_empty()
                || !scan.rebase_obsidian_prefix(replaced, caret, next.revision(), len))
        {
            self.obsidian = None;
        }

        // Keep the archived full-resolver diagnostic path. Any local failure
        // invalidates only this cache; prepare_delimiters then resolves afresh.
        #[cfg(feature = "cost-profiling")]
        if crate::cost_profile::is_baseline() {
            self.delimiters = None;
        }
        if let Some(delimiters) = &mut self.delimiters
            && !delimiters.replace_paragraph(&new, block.range, &parsed, next.revision(), len)
        {
            self.delimiters = None;
        }

        self.edited_paragraph = Some((self.document.revision(), block.range, index));
        let children = &mut self.syntax.root.children;
        children[index] = parsed;
        shift(&mut children[index + 1..], replaced.end(), caret);
        self.syntax.root.range = root_range;
        self.syntax.source_len = len;
        self.syntax.revision = next.revision();
        let parsed_bytes = paragraph.len() + replacement.len();
        drop(old);
        drop(new);
        self.document = next.clone();
        Some(parsed_bytes)
    }
}

fn is_sentence_punctuation(c: char) -> bool {
    matches!(c, '.' | ',' | '?' | '。' | '、' | '，' | '．' | '！' | '？')
}

fn is_edit_char(c: char) -> bool {
    c == ' ' || c.is_ascii_digit() || is_letter(c) || is_sentence_punctuation(c)
}

// Only the verified, unchanged prefix admits ASCII !, which can introduce an
// image or wiki embed. The leading letter and blank-line checks still apply.
fn is_prefix_char(c: char) -> bool {
    c == '!' || is_edit_char(c)
}

fn is_letter(c: char) -> bool {
    c.is_ascii_alphabetic()
        || matches!(
            c,
            '가'..='힣'
                | 'ぁ'..='ゖ' | 'ァ'..='ヺ' | 'ー'
                | '\u{3400}'..='\u{4dbf}' | '\u{4e00}'..='\u{9fff}'
        )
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
    shift(std::slice::from_mut(&mut node), TextSize::ZERO, base);
    Some(node)
}

// SyntaxMetadata owns values, not offsets. The next document length bounds
// every translated range. Keep scratch storage proportional to depth rather
// than the number of siblings; no recursion or cloned syntax.
fn shift(nodes: &mut [SyntaxNode], from: TextSize, to: TextSize) {
    if from == to {
        return;
    }
    // All suffix nodes start at or after the old edit end. Subtract
    // before adding to allow both contraction and growth up to u32::MAX.
    let translate = |offset: TextSize| TextSize::new((offset.get() - from.get()) + to.get());
    let mut stack = vec![nodes.iter_mut()];
    while let Some(siblings) = stack.last_mut() {
        let Some(node) = siblings.next() else {
            stack.pop();
            continue;
        };
        node.range = TextRange::new(translate(node.range.start()), translate(node.range.end()))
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
    fn coalesced_insert_certifies_only_the_exact_old_source_and_final_word() {
        let source = "Plain **word** [[note]]\n\n# end\n";
        let at = TextSize::new(6);
        let mut parsed = ParsedSource::parse(
            Document::new(source).unwrap().snapshot(),
            MarkdownDialect::obsidian(),
        );
        let scanners = parsed.prepare_obsidian_scan(None).unwrap();
        let scan = scanners.configuration_id();
        let old = parsed.document().revision();
        let (mut doc, split) = edit(source, 6, "x");
        let between = doc.revision();
        let add = |doc: &mut Document, start, text: &str| {
            doc.apply(Transaction::new(
                doc.revision(),
                ChangeSet::single(Change::new(TextRange::empty(start), text)),
                TransactionKind::Typing,
            ))
            .unwrap();
        };
        let caret = TextSize::new(8);
        let mut disjoint = doc.clone();
        add(&mut disjoint, TextSize::new(12), " ");
        add(&mut doc, split, " ");
        let mut distant = doc.clone();
        add(&mut distant, split, "a");
        let (mut long, end) = edit(source, 6, &"a".repeat(96));
        add(&mut long, end, " ");
        let (mut other, _) = edit(&source.replace("end", "bad"), 6, "x");
        add(&mut other, split, " ");
        let next = doc.snapshot();
        assert!(parsed.try_paragraph_insert(&next, caret).is_none());
        for (snapshot, hint) in [
            (disjoint.snapshot(), caret),
            (distant.snapshot(), TextSize::new(9)),
            (long.snapshot(), TextSize::new(103)),
            (other.snapshot(), caret),
            (next.clone(), TextSize::new(7)),
        ] {
            assert!(
                parsed
                    .try_coalesced_word_insert(&snapshot, at, hint)
                    .is_none()
            );
            assert_eq!(parsed.document().revision(), old);
            assert_eq!(parsed.document().text(), source);
        }
        parsed.try_coalesced_word_insert(&next, at, caret).unwrap();
        assert_eq!(
            parsed.syntax(),
            &PulldownCmarkParser.parse(&next, &MarkdownDialect::obsidian())
        );
        assert!(parsed.paragraph_after_scan(old, scan).is_some());
        assert!(parsed.paragraph_after_scan(between, scan).is_none());
        assert!(parsed.paragraph_after_scan(next.revision(), scan).is_none());
        let new_scan = parsed.prepare_obsidian_scan(None).unwrap();
        assert!(parsed.paragraph_after_scan(old, scan).is_none());
        assert!(
            parsed
                .paragraph_after_scan(old, new_scan.configuration_id())
                .is_none()
        );
    }

    #[test]
    fn delimiter_edits_resolve_flanking_and_shift_suffixes_in_traversal_order() {
        let dialect = MarkdownDialect::obsidian();
        let line = "Plain _word_ ***nested*** ~~strike~~ [[doc]]";
        for gap in ["\n\n", "\r\n\r\n"] {
            let prefix = format!("[](/first){gap}{line}{gap}Plain ");
            let source = format!(
                "{prefix}_word_ ***nested*** ~~strike~~ [[doc]]{gap}{line}{gap}\
                 [](/last) **뒤** [link](https://example.org){gap}> *ok*"
            );
            let mut doc = Document::new(&source).unwrap();
            let mut pair = ParsedSource::parse(doc.snapshot(), dialect);
            assert!(pair.delimiters().is_none());
            pair.prepare_delimiters().unwrap();
            let original = pair.delimiters().unwrap().clone();
            assert!(
                original.issues().len() >= 2,
                "requires issues before and after"
            );
            let at = TextSize::try_from_usize(prefix.len()).unwrap();
            let mut end = at;
            // Inserting a word immediately before _word_ removes its emphasis.
            // Replace it at equal and unequal byte widths, then delete.
            for insert in ["x", "한", "あ", "中文", ""] {
                let replaced = TextRange::new(at, end).unwrap();
                doc.apply(Transaction::new(
                    doc.revision(),
                    ChangeSet::single(Change::new(replaced, insert)),
                    TransactionKind::Typing,
                ))
                .unwrap();
                end = TextSize::try_from_usize(prefix.len() + insert.len()).unwrap();
                let next = doc.snapshot();
                pair.try_paragraph_edit(&next, replaced, end).unwrap();
                let syntax = PulldownCmarkParser.parse(&next, &dialect);
                let expected = DelimiterResolver.resolve(&next, &syntax).unwrap();
                let actual = pair.delimiters().expect("reused before full preparation");
                assert_eq!(actual, &expected);
                assert_eq!(
                    actual.spans().len() != original.spans().len(),
                    !insert.is_empty()
                );
            }
            assert_eq!(pair.delimiters().unwrap().spans(), original.spans());
        }
    }

    #[cfg(feature = "cost-profiling")]
    #[test]
    fn diagnostic_baseline_forces_full_resolution_after_edit() {
        let source = "Plain _word_";
        let mut pair = ParsedSource::parse(
            Document::new(source).unwrap().snapshot(),
            MarkdownDialect::obsidian(),
        );
        pair.prepare_delimiters().unwrap();
        let (next, caret) = edit(source, 6, "x");
        crate::cost_profile::with_baseline(true, || {
            pair.try_paragraph_insert(&next.snapshot(), caret).unwrap();
            assert!(pair.delimiters().is_none());
            pair.prepare_delimiters().unwrap();
            assert_eq!(
                pair.delimiters().unwrap(),
                &DelimiterResolver
                    .resolve(&next.snapshot(), pair.syntax())
                    .unwrap()
            );
        });
    }

    #[test]
    fn rejected_proof_keeps_original_delimiters() {
        for source in [
            "Plain [a]\n\n[a]: /x",
            "Plain *bold*\ncontinued",
            "Plain **x**",
        ] {
            let mut pair = ParsedSource::parse(
                Document::new(source).unwrap().snapshot(),
                MarkdownDialect::obsidian(),
            );
            pair.prepare_delimiters().unwrap();
            let original = pair.delimiters().unwrap().clone();
            let insertion = if source.ends_with("**") { "*" } else { "한" };
            let (next, caret) = edit(source, 6, insertion);
            assert!(pair.try_paragraph_insert(&next.snapshot(), caret).is_none());
            assert_eq!(pair.delimiters(), Some(&original));
        }
    }

    #[test]
    fn scan_is_owned_by_one_pair_even_at_equal_revision_and_length() {
        let make = |source| {
            ParsedSource::parse(
                Document::new(source).unwrap().snapshot(),
                MarkdownDialect::obsidian(),
            )
        };
        let mut one = make("Plain [[one]]");
        let mut two = make("Plain [[two]]");
        let other = one.prepare_obsidian_scan(None).unwrap();
        let own = two.prepare_obsidian_scan(None).unwrap();
        let old_scan = two.obsidian_extensions().unwrap().clone();
        let (invalid, caret) = edit("Plain [[one]]", 6, "x");
        assert_eq!(two.try_paragraph_insert(&invalid.snapshot(), caret), None);
        assert_eq!(two.obsidian_extensions().unwrap(), &old_scan);
        let other_id = other.configuration_id();
        let fresh = two.prepare_obsidian_scan(Some(other)).unwrap();
        assert_ne!(fresh.configuration_id(), own.configuration_id());
        assert_ne!(fresh.configuration_id(), other_id);
        assert_eq!(
            two.obsidian_extensions().unwrap().matches()[0].attribute("target"),
            Some("two")
        );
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
        let (punctuation, _) = edit(source, 6, "[a]");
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
            (punctuation.snapshot(), caret),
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
    fn equal_length_replacement_requires_exact_range_and_unchanged_surroundings() {
        let source = "Plain かな _em_\r\n\r\n![img](a)\r\n";
        let dialect = MarkdownDialect::obsidian();
        let mut pair = ParsedSource::parse(Document::new(source).unwrap().snapshot(), dialect);
        let original = pair.syntax().clone();
        let range = TextRange::new(TextSize::new(6), TextSize::new(12)).unwrap();
        let replace = |input: &str| {
            let mut doc = Document::new(input).unwrap();
            doc.apply(Transaction::new(
                doc.revision(),
                ChangeSet::single(Change::new(range, "仮名")),
                TransactionKind::ImeCommit,
            ))
            .unwrap();
            doc.snapshot()
        };
        let next = replace(source);
        for (candidate, replaced, caret) in [
            (
                replace(&source.replace("Plain", "Other")),
                range,
                range.end(),
            ),
            (replace(&source.replace("(a)", "(b)")), range, range.end()),
            (next.clone(), TextRange::empty(range.end()), range.end()),
            (
                next.clone(),
                TextRange::new(TextSize::new(7), range.end()).unwrap(),
                range.end(),
            ),
            (next.clone(), range, TextSize::new(11)),
            (next.clone(), range, TextSize::new(u32::MAX)),
        ] {
            assert_eq!(pair.try_paragraph_edit(&candidate, replaced, caret), None);
            assert_eq!(*pair.syntax(), original);
            assert_eq!(pair.document().text(), source);
        }
        assert!(pair.try_paragraph_edit(&next, range, range.end()).is_some());
        assert_eq!(*pair.syntax(), PulldownCmarkParser.parse(&next, &dialect));
    }

    #[test]
    fn multilingual_insertions_do_not_relax_size_or_delimiter_guards() {
        let dialect = MarkdownDialect::obsidian();
        for (source, inserted, expected) in [
            (
                String::from("Plain _word_\n\n![a](img)"),
                String::from("abc"),
                true,
            ),
            ("x".repeat(4095), "a".to_string(), true),
            ("x".repeat(4096), "a".to_string(), false),
            ("中文".to_string(), "文".repeat(32), true),
            ("中文".to_string(), "文".repeat(33), false),
            ("前言 _汉字_".to_string(), " ".to_string(), true),
            ("前言".to_string(), "\u{fe00}".to_string(), false),
        ] {
            let mut pair = ParsedSource::parse(Document::new(&source).unwrap().snapshot(), dialect);
            let at = source.find(' ').unwrap_or(source.len());
            let (doc, caret) = edit(&source, at, &inserted);
            let next = doc.snapshot();
            assert_eq!(pair.try_paragraph_insert(&next, caret).is_some(), expected);
            if expected {
                assert_eq!(*pair.syntax(), PulldownCmarkParser.parse(&next, &dialect));
            }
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
            for prefix in [
                "Word",
                "Word ",
                "한글",
                "한글  ",
                "Hello, world.",
                "Next?!",
                "日本語。、",
                "中文，．！？",
            ] {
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
                    pair.prepare_delimiters().unwrap();
                    assert!(
                        pair.try_paragraph_insert(&next.snapshot(), caret).is_some(),
                        "{head:?} {suffix:?}"
                    );
                    assert_eq!(
                        *pair.syntax(),
                        PulldownCmarkParser.parse(&next.snapshot(), &MarkdownDialect::obsidian()),
                        "{text:?}"
                    );
                    assert_eq!(
                        pair.delimiters().unwrap(),
                        &DelimiterResolver
                            .resolve(&next.snapshot(), pair.syntax())
                            .unwrap(),
                        "{text:?}"
                    );
                }
            }
        }
    }
}
