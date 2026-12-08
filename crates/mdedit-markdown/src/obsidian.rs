use std::ops::Range;

use crate::extension::collect_obsidian_protected_ranges;
use crate::{
    ExtensionCandidate, ExtensionId, ExtensionOverlapPolicy, ExtensionScanContext, ExtensionSet,
    SyntaxExtension, SyntaxKind,
};

pub const OBSIDIAN_EXTENSION_ID: ExtensionId = ExtensionId::new("obsidian");

pub const WIKILINK: &str = "wikilink";
pub const EMBED: &str = "embed";
pub const HIGHLIGHT: &str = "highlight";
pub const COMMENT: &str = "comment";
pub const CALLOUT: &str = "callout";
pub const BLOCK_ID: &str = "block-id";

#[derive(Clone, Copy, Debug, Default)]
pub struct ObsidianSyntaxExtension;

impl SyntaxExtension for ObsidianSyntaxExtension {
    fn id(&self) -> ExtensionId {
        OBSIDIAN_EXTENSION_ID
    }

    fn scan(&self, context: &ExtensionScanContext<'_>) -> Vec<ExtensionCandidate> {
        let source = context.source();
        // 보호 영역(코드·HTML·프론트매터·수식)을 한 번 수집해 짝 없는 리터럴 기호가
        // 보호 영역 바깥의 정상 Obsidian 문법을 삼키지 않도록 경계로 사용한다.
        let mut protected: Vec<(Range<usize>, SyntaxKind)> =
            collect_obsidian_protected_ranges(context.syntax().root())
                .into_iter()
                .map(|(range, kind)| (range.as_usize_range(), kind))
                .collect();
        protected.sort_unstable_by_key(|(range, _)| (range.start, range.end));

        let mut matches = Vec::new();

        #[cfg(feature = "cost-profiling")]
        crate::cost_profile::measure("scan.comments", || {
            scan_comments(context, source, &protected, &mut matches)
        });
        #[cfg(not(feature = "cost-profiling"))]
        scan_comments(context, source, &protected, &mut matches);
        #[cfg(feature = "cost-profiling")]
        crate::cost_profile::measure("scan.wikilinks", || {
            scan_wikilinks(context, source, &protected, &mut matches)
        });
        #[cfg(not(feature = "cost-profiling"))]
        scan_wikilinks(context, source, &protected, &mut matches);
        #[cfg(feature = "cost-profiling")]
        crate::cost_profile::measure("scan.highlights", || {
            scan_highlights(context, source, &protected, &mut matches)
        });
        #[cfg(not(feature = "cost-profiling"))]
        scan_highlights(context, source, &protected, &mut matches);
        #[cfg(feature = "cost-profiling")]
        crate::cost_profile::measure("scan.callouts", || {
            scan_callouts(context, source, &mut matches)
        });
        #[cfg(not(feature = "cost-profiling"))]
        scan_callouts(context, source, &mut matches);
        #[cfg(feature = "cost-profiling")]
        crate::cost_profile::measure("scan.block_ids", || {
            scan_block_ids(context, source, &mut matches)
        });
        #[cfg(not(feature = "cost-profiling"))]
        scan_block_ids(context, source, &mut matches);

        // Generic MarkdownText scanners retain their published math contract.
        // All five Obsidian families suppress math here; legacy protected kinds
        // still reach the merge engine for its existing suppression diagnostics.
        matches.retain(|candidate| {
            !first_protection_is_math(&protected, candidate.range().as_usize_range())
        });
        matches
    }
}

#[must_use]
pub fn obsidian_extension_set() -> ExtensionSet {
    ExtensionSet::new().with_extension(ObsidianSyntaxExtension)
}

fn scan_comments(
    context: &ExtensionScanContext<'_>,
    source: &str,
    protected: &[(Range<usize>, SyntaxKind)],
    output: &mut Vec<ExtensionCandidate>,
) {
    let mut cursor = 0;
    while let Some(open) = find_unescaped(source, "%%", cursor) {
        if let Some(region) = protected_containing(protected, open) {
            // 같은 보호 영역 안에서 온전히 닫히는 경우만 기존 억제 진단을 위해 후보를 남기고,
            // 닫히지 않는 짝 없는 `%%`는 보호 영역 끝으로 건너뛰어 바깥 주석을 보호한다.
            let Some(close) = find_unescaped_bounded(source, "%%", open + 2, region.end) else {
                cursor = region.end.max(open + 2);
                continue;
            };
            let end = close + 2;
            if let Some(range) = context.source_range(open, end) {
                output.push(
                    ExtensionCandidate::new(COMMENT, range)
                        .with_priority(300)
                        .with_overlap_policy(ExtensionOverlapPolicy::Exclusive),
                );
            }
            cursor = end;
            continue;
        }

        let Some(close) = find_unescaped(source, "%%", open + 2) else {
            break;
        };
        let end = close + 2;
        if let Some(range) = context.source_range(open, end) {
            output.push(
                ExtensionCandidate::new(COMMENT, range)
                    .with_priority(300)
                    .with_overlap_policy(ExtensionOverlapPolicy::Exclusive),
            );
        }
        cursor = end;
    }
}

fn scan_wikilinks(
    context: &ExtensionScanContext<'_>,
    source: &str,
    protected: &[(Range<usize>, SyntaxKind)],
    output: &mut Vec<ExtensionCandidate>,
) {
    let mut cursor = 0;
    while cursor < source.len() {
        let tail = &source[cursor..];
        let newline = tail.find(['\n', '\r']);
        #[cfg(test)]
        record_search_bytes(newline.map_or(tail.len(), |offset| offset + 1));
        let line_end = newline.map_or(source.len(), |offset| cursor + offset);
        let mut open: Option<(usize, Option<usize>)> = None;
        while let Some((index, opening)) = next_wiki_delimiter(source, cursor, line_end) {
            cursor = index + 2;
            // An opener inside a literal region cannot borrow a later closer.
            if open.is_some_and(|(_, bound)| bound.is_some_and(|end| index >= end)) {
                open = None;
            }
            if opening {
                let region = protected_containing(protected, index);
                // Nested recovery applies to visible openings. A literal opener
                // cannot replace an outside opener: its closer must still finish
                // the old crossing candidate so later genuine pairs survive.
                if open.is_none() || region.is_none() {
                    open = Some((index, region.map(|range| range.end)));
                }
            } else if let Some((start, _)) = open.take() {
                push_wikilink(context, source, start, index, output);
            }
        }
        cursor = line_end + usize::from(line_end < source.len());
    }
}

fn next_wiki_delimiter(source: &str, mut cursor: usize, end: usize) -> Option<(usize, bool)> {
    let bytes = source.as_bytes();
    while cursor < end {
        let found = source[cursor..end].find(['[', ']']);
        #[cfg(test)]
        record_search_bytes(found.map_or(end - cursor, |offset| offset + 1));
        let index = cursor + found?;
        cursor = index + 1;
        if cursor < end && bytes[cursor] == bytes[index] {
            cursor += 1;
            if !is_escaped(source, index) {
                return Some((index, bytes[index] == b'['));
            }
        }
    }
    None
}

fn push_wikilink(
    context: &ExtensionScanContext<'_>,
    source: &str,
    open: usize,
    close: usize,
    output: &mut Vec<ExtensionCandidate>,
) {
    let embed = open > 0 && source.as_bytes()[open - 1] == b'!' && !is_escaped(source, open - 1);
    let start = if embed { open - 1 } else { open };
    let end = close + 2;
    let body = &source[open + 2..close];
    if body.trim().is_empty() {
        return;
    }
    let Some(range) = context.source_range(start, end) else {
        return;
    };
    let (target, display) = body
        .split_once('|')
        .map_or((body, None), |(left, right)| (left, Some(right)));
    let (path, fragment) = target
        .split_once('#')
        .map_or((target, None), |(left, right)| (left, Some(right)));
    let mut candidate = ExtensionCandidate::new(if embed { EMBED } else { WIKILINK }, range)
        .with_priority(220)
        .with_overlap_policy(if embed {
            ExtensionOverlapPolicy::Exclusive
        } else {
            ExtensionOverlapPolicy::AllowContained
        })
        .with_attribute("target", target)
        .with_attribute("path", path)
        .with_attribute("embed", if embed { "true" } else { "false" });
    if let Some(display) = display {
        candidate = candidate.with_attribute("display", display);
    }
    if let Some(fragment) = fragment {
        candidate = candidate.with_attribute("fragment", fragment);
        if let Some(block_id) = fragment.strip_prefix('^') {
            candidate = candidate.with_attribute("block-id", block_id);
        } else {
            candidate = candidate.with_attribute("heading", fragment);
        }
    }
    output.push(candidate);
}

fn scan_highlights(
    context: &ExtensionScanContext<'_>,
    source: &str,
    protected: &[(Range<usize>, SyntaxKind)],
    output: &mut Vec<ExtensionCandidate>,
) {
    let mut cursor = 0;
    while let Some(open) = find_unescaped(source, "==", cursor) {
        let line_end = source[open + 2..]
            .find(['\n', '\r'])
            .map_or(source.len(), |offset| open + 2 + offset);

        let close = if let Some(region) = protected_containing(protected, open) {
            let bound = line_end.min(region.end);
            let Some(close) = find_unescaped_bounded(source, "==", open + 2, bound) else {
                cursor = bound.max(open + 2);
                continue;
            };
            close
        } else {
            let Some(close) = find_unescaped_bounded(source, "==", open + 2, line_end) else {
                cursor = open + 2;
                continue;
            };
            close
        };

        let end = close + 2;
        if close > open + 2
            && let Some(range) = context.source_range(open, end)
        {
            output.push(
                ExtensionCandidate::new(HIGHLIGHT, range)
                    .with_priority(120)
                    .with_overlap_policy(ExtensionOverlapPolicy::AllowContained),
            );
        }
        cursor = end;
    }
}

fn scan_callouts(
    context: &ExtensionScanContext<'_>,
    source: &str,
    output: &mut Vec<ExtensionCandidate>,
) {
    let mut line_start = 0;
    while line_start <= source.len() {
        let line_end = source[line_start..]
            .find('\n')
            .map_or(source.len(), |offset| line_start + offset);
        let line = source[line_start..line_end].trim_end_matches('\r');

        if let Some((marker_start, marker_end, callout_type, fold, title)) =
            parse_callout_line(line)
            && let Some(range) =
                context.source_range(line_start + marker_start, line_start + marker_end)
        {
            let mut candidate = ExtensionCandidate::new(CALLOUT, range)
                .with_priority(180)
                .with_overlap_policy(ExtensionOverlapPolicy::Exclusive)
                .with_attribute("type", callout_type.to_ascii_lowercase());

            if let Some(fold) = fold {
                candidate = candidate.with_attribute("fold", fold.to_string());
            }
            if !title.is_empty() {
                candidate = candidate.with_attribute("title", title);
            }
            output.push(candidate);
        }

        if line_end == source.len() {
            break;
        }
        line_start = line_end + 1;
    }
}

fn parse_callout_line(line: &str) -> Option<(usize, usize, &str, Option<char>, &str)> {
    let bytes = line.as_bytes();
    let mut cursor = 0;

    while cursor < bytes.len() && cursor < 3 && bytes[cursor] == b' ' {
        cursor += 1;
    }

    let mut quote_count = 0;
    loop {
        if bytes.get(cursor) != Some(&b'>') {
            break;
        }
        quote_count += 1;
        cursor += 1;
        if matches!(bytes.get(cursor), Some(b' ' | b'\t')) {
            cursor += 1;
        }
    }
    if quote_count == 0 || !line[cursor..].starts_with("[!") {
        return None;
    }

    let marker_start = cursor;
    let type_start = cursor + 2;
    let close = line[type_start..].find(']')? + type_start;
    let callout_type = &line[type_start..close];
    if callout_type.is_empty()
        || !callout_type
            .bytes()
            .all(|byte| byte.is_ascii_alphanumeric() || matches!(byte, b'-' | b'_'))
    {
        return None;
    }

    cursor = close + 1;
    let fold = match bytes.get(cursor) {
        Some(b'+') => {
            cursor += 1;
            Some('+')
        }
        Some(b'-') => {
            cursor += 1;
            Some('-')
        }
        _ => None,
    };

    let title = line[cursor..].trim_start();
    Some((marker_start, cursor, callout_type, fold, title))
}

fn scan_block_ids(
    context: &ExtensionScanContext<'_>,
    source: &str,
    output: &mut Vec<ExtensionCandidate>,
) {
    let mut line_start = 0;
    while line_start <= source.len() {
        let line_end = source[line_start..]
            .find('\n')
            .map_or(source.len(), |offset| line_start + offset);
        let line = source[line_start..line_end].trim_end_matches('\r');

        if let Some(token_start) = block_id_start(line) {
            let absolute_start = line_start + token_start;
            let absolute_end = line_start + line.len();
            if let Some(range) = context.source_range(absolute_start, absolute_end) {
                output.push(
                    ExtensionCandidate::new(BLOCK_ID, range)
                        .with_priority(140)
                        .with_overlap_policy(ExtensionOverlapPolicy::Exclusive)
                        .with_attribute("id", &line[token_start + 1..]),
                );
            }
        }

        if line_end == source.len() {
            break;
        }
        line_start = line_end + 1;
    }
}

fn block_id_start(line: &str) -> Option<usize> {
    let caret = line.rfind('^')?;
    if caret == 0 || !line.as_bytes()[caret - 1].is_ascii_whitespace() {
        return None;
    }

    let id = &line[caret + 1..];
    if id.is_empty()
        || !id
            .bytes()
            .all(|byte| byte.is_ascii_alphanumeric() || byte == b'-')
    {
        return None;
    }

    Some(caret)
}

fn protected_containing(
    protected: &[(Range<usize>, SyntaxKind)],
    pos: usize,
) -> Option<&Range<usize>> {
    let idx = protected.partition_point(|(range, _)| range.start <= pos);
    if idx > 0 {
        let range = &protected[idx - 1].0;
        if pos < range.end {
            return Some(range);
        }
    }
    None
}

fn first_protection_is_math(protected: &[(Range<usize>, SyntaxKind)], range: Range<usize>) -> bool {
    let idx = protected.partition_point(|(protected, _)| protected.end <= range.start);
    protected.get(idx).is_some_and(|(protected, kind)| {
        protected.start < range.end
            && matches!(kind, SyntaxKind::InlineMath | SyntaxKind::DisplayMath)
    })
}

fn find_unescaped(source: &str, needle: &str, from: usize) -> Option<usize> {
    find_unescaped_bounded(source, needle, from, source.len())
}

fn find_unescaped_bounded(source: &str, needle: &str, from: usize, end: usize) -> Option<usize> {
    let mut cursor = from;
    while cursor <= end {
        let found = source[cursor..end].find(needle);
        #[cfg(test)]
        record_search_bytes(found.map_or(end - cursor, |offset| offset + needle.len()));
        let relative = found?;
        let index = cursor + relative;
        if !is_escaped(source, index) {
            return Some(index);
        }
        cursor = index + needle.len();
    }
    None
}

#[cfg(test)]
thread_local! {
    static SEARCH_BYTES: std::cell::Cell<usize> = const { std::cell::Cell::new(0) };
}

#[cfg(test)]
fn record_search_bytes(bytes: usize) {
    SEARCH_BYTES.with(|total| total.set(total.get().saturating_add(bytes)));
}

fn is_escaped(source: &str, index: usize) -> bool {
    let bytes = source.as_bytes();
    let mut cursor = index;
    let mut slashes = 0;

    while cursor > 0 && bytes[cursor - 1] == b'\\' {
        slashes += 1;
        cursor -= 1;
    }

    slashes % 2 == 1
}

#[cfg(test)]
mod tests {
    use super::*;
    use mdedit_core::Document;

    use crate::{ExtensionIssueReason, MarkdownDialect, MarkdownParser, PulldownCmarkParser};

    fn scan(source: &str) -> crate::ExtensionSnapshot {
        let document = Document::new(source).unwrap();
        let snapshot = document.snapshot();
        let syntax = PulldownCmarkParser.parse(&snapshot, &MarkdownDialect::obsidian());
        obsidian_extension_set().scan(&snapshot, &syntax).unwrap()
    }

    fn matches<'a>(
        snapshot: &'a crate::ExtensionSnapshot,
        name: &str,
    ) -> Vec<&'a crate::ExtensionMatch> {
        snapshot
            .matches()
            .iter()
            .filter(|item| item.kind().name() == name)
            .collect()
    }

    #[test]
    fn scans_obsidian_wikilinks_aliases_headings_blocks_and_embeds() {
        let source = concat!(
            "[[Note]] ",
            "[[Note#Heading|Alias]] ",
            "[[Note#^block-id]] ",
            "![[image.png|100]]"
        );
        let snapshot = scan(source);

        let links = matches(&snapshot, WIKILINK);
        assert_eq!(links.len(), 3);
        assert_eq!(links[1].attribute("target"), Some("Note#Heading"));
        assert_eq!(links[1].attribute("heading"), Some("Heading"));
        assert_eq!(links[1].attribute("display"), Some("Alias"));
        assert_eq!(links[2].attribute("block-id"), Some("block-id"));

        let embeds = matches(&snapshot, EMBED);
        assert_eq!(embeds.len(), 1);
        assert_eq!(embeds[0].attribute("path"), Some("image.png"));
        assert_eq!(embeds[0].attribute("display"), Some("100"));
    }

    #[test]
    fn scans_highlights_comments_callouts_and_block_ids() {
        let source = concat!(
            "==highlight==\n",
            "%% inline [[hidden]] %%\n",
            "> [!warning]- Custom title\n",
            "Paragraph text ^block-id\n"
        );
        let snapshot = scan(source);

        assert_eq!(matches(&snapshot, HIGHLIGHT).len(), 1);
        assert_eq!(matches(&snapshot, COMMENT).len(), 1);

        let callouts = matches(&snapshot, CALLOUT);
        assert_eq!(callouts.len(), 1);
        assert_eq!(callouts[0].attribute("type"), Some("warning"));
        assert_eq!(callouts[0].attribute("fold"), Some("-"));
        assert_eq!(callouts[0].attribute("title"), Some("Custom title"));

        let block_ids = matches(&snapshot, BLOCK_ID);
        assert_eq!(block_ids.len(), 1);
        assert_eq!(block_ids[0].attribute("id"), Some("block-id"));

        assert!(matches(&snapshot, WIKILINK).is_empty());
        assert!(snapshot.issues().iter().any(|issue| {
            issue.kind().name() == WIKILINK
                && matches!(issue.reason(), ExtensionIssueReason::Conflict { .. })
        }));
    }

    #[test]
    fn does_not_scan_obsidian_markup_inside_code_or_html() {
        let source = concat!(
            "\x60[[inline-code]]\x60\n\n",
            "\x60\x60\x60md\n==fenced==\n\x60\x60\x60\n\n",
            "<div>[[html-link]]</div>\n"
        );
        let snapshot = scan(source);

        assert!(snapshot.matches().is_empty());
        assert!(snapshot.issues().iter().all(|issue| {
            matches!(
                issue.reason(),
                ExtensionIssueReason::SuppressedByCoreSyntax(_)
            )
        }));
    }

    #[test]
    fn highlight_can_contain_a_wikilink_when_both_are_composable() {
        let source = "==See [[Note]] now==";
        let snapshot = scan(source);

        assert_eq!(matches(&snapshot, HIGHLIGHT).len(), 1);
        assert_eq!(matches(&snapshot, WIKILINK).len(), 1);
    }

    #[test]
    fn block_id_requires_whitespace_and_obsidian_id_characters() {
        let source = concat!(
            "valid ^quote-of-the-day\n",
            "invalid^missing-space\n",
            "invalid ^한글\n"
        );
        let snapshot = scan(source);

        let block_ids = matches(&snapshot, BLOCK_ID);
        assert_eq!(block_ids.len(), 1);
        assert_eq!(block_ids[0].attribute("id"), Some("quote-of-the-day"));
    }

    #[test]
    fn nested_callout_marker_is_recognized() {
        let snapshot = scan("> > [!todo]+ Nested\n");
        let callouts = matches(&snapshot, CALLOUT);

        assert_eq!(callouts.len(), 1);
        assert_eq!(callouts[0].attribute("type"), Some("todo"));
        assert_eq!(callouts[0].attribute("fold"), Some("+"));
    }

    #[test]
    fn callout_title_is_crlf_neutral() {
        let snapshot = scan("> [!warning]- Custom title\r\n> Body\r\n");
        let callouts = matches(&snapshot, CALLOUT);

        assert_eq!(callouts.len(), 1);
        assert_eq!(callouts[0].attribute("title"), Some("Custom title"));
    }

    #[test]
    fn unmatched_delimiters_in_code_do_not_swallow_following_wikilinks_comments_or_highlights() {
        let source = concat!(
            "- **퀵 스위처**: `Ctrl+P` · 본문에서 `[[` 또는 `#` 입력\n",
            "- **링크 이동**: `Ctrl+Click`으로 [[지식 그래프]] · [[한글 IME 테스트]] · [[지식 그래프#핵심 설계|섹션 이동]] · [[미해결 노트]]\n",
            "코드 `[[` 같은 줄의 [[인라인 뒤 링크]] 와 [[미완성 [[중첩 복구]]\n",
            "코드 `%%` 뒤의 %% 진짜 주석 %% 유지\n",
            "코드 `==` 같은 줄의 ==진짜 강조== 유지\n",
            "```md\n",
            "%% 코드블록 안 짝 없는 주석 기호\n",
            "```\n",
            "%% 코드블록 뒤 주석 %%\n",
        );
        let snapshot = scan(source);

        let links: Vec<&str> = matches(&snapshot, WIKILINK)
            .into_iter()
            .filter_map(|item| item.attribute("target"))
            .collect();
        assert_eq!(
            links,
            vec![
                "지식 그래프",
                "한글 IME 테스트",
                "지식 그래프#핵심 설계",
                "미해결 노트",
                "인라인 뒤 링크",
                "중첩 복구",
            ]
        );

        let comments: Vec<&str> = matches(&snapshot, COMMENT)
            .into_iter()
            .map(|item| &source[item.range().as_usize_range()])
            .collect();
        assert_eq!(comments, vec!["%% 진짜 주석 %%", "%% 코드블록 뒤 주석 %%"]);

        let highlights: Vec<&str> = matches(&snapshot, HIGHLIGHT)
            .into_iter()
            .map(|item| &source[item.range().as_usize_range()])
            .collect();
        assert_eq!(highlights, vec!["==진짜 강조=="]);
    }

    #[test]
    fn math_spans_protect_internal_delimiters_and_do_not_swallow_following_markup() {
        let source = concat!(
            "Inline math $a == b == c$ and ==real highlight==\n",
            "Display math:\n\n",
            "$$\n",
            "x[[0]] + y == z == w %% comment\n",
            "$$\n\n",
            "After math [[Valid Link]] and %% Valid Comment %%\n",
        );
        let snapshot = scan(source);

        let links: Vec<&str> = matches(&snapshot, WIKILINK)
            .into_iter()
            .filter_map(|item| item.attribute("target"))
            .collect();
        assert_eq!(links, vec!["Valid Link"]);

        let highlights: Vec<&str> = matches(&snapshot, HIGHLIGHT)
            .into_iter()
            .map(|item| &source[item.range().as_usize_range()])
            .collect();
        assert_eq!(highlights, vec!["==real highlight=="]);

        let comments: Vec<&str> = matches(&snapshot, COMMENT)
            .into_iter()
            .map(|item| &source[item.range().as_usize_range()])
            .collect();
        assert_eq!(comments, vec!["%% Valid Comment %%"]);
    }

    #[test]
    fn wikilinks_do_not_span_multiple_lines() {
        let source = "Unclosed [[first line\nsecond line]] and [[Real Link]]\n";
        let snapshot = scan(source);

        let links: Vec<&str> = matches(&snapshot, WIKILINK)
            .into_iter()
            .filter_map(|item| item.attribute("target"))
            .collect();
        assert_eq!(links, vec!["Real Link"]);
    }

    #[test]
    fn protected_crossing_closers_preserve_following_genuine_pairs() {
        for source in [
            "==stray `==` then ==good==",
            "==stray `literal` closed== then ==good==",
            "%%stray `%%` then %%good%%",
            "%%stray `literal` closed%% then %%good%%",
            "`==` then ==good==",
            "`%%` then %%good%%",
        ] {
            let snapshot = scan(source);
            let name = if source.contains("%%") {
                COMMENT
            } else {
                HIGHLIGHT
            };
            let found: Vec<_> = matches(&snapshot, name)
                .into_iter()
                .map(|item| &source[item.range().as_usize_range()])
                .collect();
            let expected = if name == COMMENT {
                "%%good%%"
            } else {
                "==good=="
            };
            assert_eq!(found, vec![expected], "{source}");
        }
    }

    #[test]
    fn wiki_scanner_logical_search_work_is_bounded_on_long_lines() {
        let cases = [
            ("ordinary", "[[x]] ".repeat(1024)),
            ("nested", format!("{}end]]", "[[ ".repeat(1024))),
            ("protected-nested", format!("`{}end]]`", "[[ ".repeat(1024))),
        ];
        let mut failures = Vec::new();
        for (name, source) in cases {
            SEARCH_BYTES.with(|total| total.set(0));
            let result = scan(&source);
            let work = SEARCH_BYTES.with(std::cell::Cell::get);
            let bound = 24 * source.len() + 100;
            if work > bound {
                failures.push((name, work, bound));
            }
            let expected = usize::from(name != "protected-nested");
            assert_eq!(
                matches(&result, WIKILINK).len(),
                if name == "ordinary" { 1024 } else { expected }
            );
        }
        assert!(
            failures.is_empty(),
            "logical search byte bounds exceeded: {failures:?}"
        );
    }

    #[test]
    fn display_math_protects_block_id_candidates() {
        let source = "$$\nformula ^not-an-id\n$$\n\ntext ^real-id\n";
        let document = Document::new(source).unwrap().snapshot();
        let syntax = PulldownCmarkParser.parse(&document, &MarkdownDialect::obsidian());
        assert!(
            collect_obsidian_protected_ranges(syntax.root())
                .iter()
                .any(|(_, kind)| *kind == SyntaxKind::DisplayMath)
        );
        let snapshot = scan(source);
        assert_eq!(matches(&snapshot, BLOCK_ID).len(), 1);
        assert_eq!(
            matches(&snapshot, BLOCK_ID)[0].attribute("id"),
            Some("real-id")
        );
    }
}
