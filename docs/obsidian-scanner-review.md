# Obsidian scanner/protection review — 2026-12-08

Reviewed external `ff95f64d10f58f64be1a0b2cd7faf4da35b1eda6` against integrated
main `0bbddccc4eee87eb2844815f116bcdfe0a28c450`. The user explicitly authorized
review and integration of valid corrections. The original branch is preserved;
the reviewed integration branch adds compatibility and work-bound repairs.

The original protected-opener bug is real: an unmatched `[[`, `%%` or `==`
inside literal syntax can consume a later genuine pair. The original fixes also
introduced two scanner regressions and a generic extension contract change.
One fresh gpt-6.2-astra/high read-only review identified four Important findings;
they were graded before one TDD/full-suite fix pass. There was no re-review.

| Finding | Reproduction and correction |
|---|---|
| Quadratic long-line wiki scanning | Test-only logical searched-prefix counts exceeded3.16million for1024 ordinary/nested/protected nested wiki tokens (bounds147556/73948/73996). Cache each line boundary and consume bracket delimiters monotonically; all three now satisfy24*source-bytes+100. These counts describe logical search work, not physical bytes or measured CPU. |
| Outside opener steals later genuine pairs | `==stray \`==\` then ==good==` and the comment equivalent failed before repair. Visible openers retain ordinary literal closers for core suppression; protected openers cannot borrow a closer outside their span. Six crossing/closed/inside cases pass. |
| Math protection breaks third-party defaults | A generic MarkdownText scanner saw1 match instead of3 across visible/inline-math/display-math/code input. Restore the published generic protected set; collect and filter math only for Obsidian. MarkdownText keeps3 and AllSource4, with existing code protection unchanged. Obsidian math filtering also covers block IDs. |
| List fix lacked a failing base case | `- outer\n  \t- inner\n` yields only0..1 with the old algorithm, versus0..1 and11..12 after the tab-aware fix. The added space-only nesting cases already passed on base. Credit the tab correction, not a newly demonstrated deep-space defect. |

Existing Korean targets/aliases/embeds, same-line nested recovery, single-line
wiki behavior, escape handling and complete protected-candidate suppression
continue through the suite. Scope math to parser-identified math spans: a
blockquote-looking line can break the underlying Markdown paragraph before a
math span forms; this integration does not implement a different math grammar.

Verification: workspace tests, all-feature Markdown tests, vendor78 tests,
workspace/all-featureMarkdown Clippy with warnings denied and formatting pass.
The integration PR carries the exact-head remote CI and main merge/main CI
attestation. No historical performance evidence or root lockA05 was rewritten.

## Deferred minors

- Exact suppressed-wiki diagnostic kind/range after a stray outside opener needs
  a dedicated contract test; required pairing recovery may incidentally improve
  coverage but does not establish that diagnostic contract.
- Obsidian still collects/traverses/sorts protected ranges separately from the
  generic merge engine. Sharing it is a later optimization.
- `is_protected_kind` crate visibility can be narrowed if it remains internal-only.

## Reviewer exclusions and calls

- Syntax and document snapshots must belong to the same document. Cost if wrong:
  invalid same-revision/length caller pairs can expose UTF-8 boundary problems.
- Parser-produced opaque spans do not split an ASCII delimiter. Synthetic split
  boundaries are outside this integration; custom malformed syntax needs a
  separate validation contract if that assumption changes.
- Pre-existing overlapping escaped delimiter/triple-bracket/attribute-separator/
  alias-only grammar is unchanged. Cost if wrong: those limitations remain.
- Empty list markers and broader Obsidian/multiline-highlight grammar are
  unchanged. Cost if wrong: unsupported edge grammar remains unchanged.
