use std::ops::Range;

use crate::extension::collect_protected_ranges;
use crate::{
    ExtensionCandidate, ExtensionId, ExtensionOverlapPolicy, ExtensionScanContext, ExtensionSet,
    SyntaxExtension,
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
        let mut protected: Vec<Range<usize>> = collect_protected_ranges(context.syntax().root())
            .into_iter()
            .map(|(range, _)| range.as_usize_range())
            .collect();
        protected.sort_unstable_by_key(|range| (range.start, range.end));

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
    protected: &[Range<usize>],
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

        let Some(close) =
            find_unescaped_outside_protected(source, "%%", open + 2, source.len(), protected)
        else {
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
    protected: &[Range<usize>],
    output: &mut Vec<ExtensionCandidate>,
) {
    let mut cursor = 0;
    while let Some(open) = find_unescaped(source, "[[", cursor) {
        let line_end = source[open + 2..]
            .find(['\n', '\r'])
            .map_or(source.len(), |offset| open + 2 + offset);

        let close = if let Some(region) = protected_containing(protected, open) {
            // 인라인 코드(예: `` `[[` ``) 등 보호 영역 내부에서 닫히지 않는 `[[`가
            // 같은 줄/다음 줄의 진짜 위키링크 `]]`와 잘못 짝지어지는 것을 차단한다.
            let bound = line_end.min(region.end);
            let Some(close) = find_unescaped_bounded(source, "]]", open + 2, bound) else {
                cursor = bound.max(open + 2);
                continue;
            };
            if let Some(nested_open) = find_unescaped_bounded(source, "[[", open + 2, close) {
                cursor = nested_open;
                continue;
            }
            close
        } else {
            let Some(close) =
                find_unescaped_outside_protected(source, "]]", open + 2, line_end, protected)
            else {
                cursor = line_end.max(open + 2);
                continue;
            };
            // 같은 줄에서 닫히기 전에 또 다른 `[[`가 나오면 안쪽 `[[`부터 다시 매칭한다.
            if let Some(nested_open) =
                find_unescaped_outside_protected(source, "[[", open + 2, close, protected)
            {
                cursor = nested_open;
                continue;
            }
            close
        };

        let embed =
            open > 0 && source.as_bytes()[open - 1] == b'!' && !is_escaped(source, open - 1);
        let start = if embed { open - 1 } else { open };
        let end = close + 2;
        let body = &source[open + 2..close];

        if body.trim().is_empty() {
            cursor = end;
            continue;
        }

        let Some(range) = context.source_range(start, end) else {
            cursor = end;
            continue;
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
        cursor = end;
    }
}

fn scan_highlights(
    context: &ExtensionScanContext<'_>,
    source: &str,
    protected: &[Range<usize>],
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
            let Some(close) =
                find_unescaped_outside_protected(source, "==", open + 2, line_end, protected)
            else {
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

fn protected_containing(protected: &[Range<usize>], pos: usize) -> Option<&Range<usize>> {
    let idx = protected.partition_point(|range| range.start <= pos);
    if idx > 0 {
        let range = &protected[idx - 1];
        if pos < range.end {
            return Some(range);
        }
    }
    None
}

fn find_unescaped_outside_protected(
    source: &str,
    needle: &str,
    from: usize,
    end: usize,
    protected: &[Range<usize>],
) -> Option<usize> {
    let mut cursor = from;
    while cursor < end {
        let index = find_unescaped_bounded(source, needle, cursor, end)?;
        if let Some(region) = protected_containing(protected, index) {
            cursor = region.end.max(index + needle.len());
            continue;
        }
        return Some(index);
    }
    None
}

fn find_unescaped(source: &str, needle: &str, from: usize) -> Option<usize> {
    find_unescaped_bounded(source, needle, from, source.len())
}

fn find_unescaped_bounded(source: &str, needle: &str, from: usize, end: usize) -> Option<usize> {
    let mut cursor = from;
    while cursor <= end {
        let relative = source[cursor..end].find(needle)?;
        let index = cursor + relative;
        if !is_escaped(source, index) {
            return Some(index);
        }
        cursor = index + needle.len();
    }
    None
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
}
