use super::*;
use mdedit_core::Document;

#[test]
fn coarse_streaming_intervals_partition_total_and_preserve_exact_syntax() {
    for text in [
        "",
        "한🙂\r\n\r\n**bold**",
        "# h\n\n- a\n- b\n\n$$\nx\n$$\n",
        "<div>raw</div>\n",
    ] {
        for dialect in [MarkdownDialect::commonmark(), MarkdownDialect::obsidian()] {
            let snapshot = Document::new(text).unwrap().snapshot();
            let (actual, clocks) = latency::measure(&snapshot, &dialect);
            let expected = reference::ReferenceParser.parse(&snapshot, &dialect);
            assert_eq!(actual, expected);
            assert_eq!(clocks.stages.iter().sum::<u128>(), clocks.total);
        }
    }
}
