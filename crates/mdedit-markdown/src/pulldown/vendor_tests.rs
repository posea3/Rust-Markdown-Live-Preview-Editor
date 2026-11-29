use super::*;
use pulldown_cmark_reference as upstream;

#[test]
fn growing_tree_capacity_boundaries_match_upstream_events_and_ranges() {
    let stanza =
        "# 한🙂\r\n\r\n- [ ] **a**\n- `unclosed\n\n| a | b |\n| - | - |\n| [x](/y) | c |\n\n";
    for bytes in [4095, 4096, 4097, 8191, 8192, 8193, 65535, 65536, 65537] {
        let mut source = stanza.repeat(bytes / stanza.len() + 1);
        let mut end = bytes;
        while !source.is_char_boundary(end) {
            end -= 1;
        }
        source.truncate(end);
        for options in [Options::empty(), Options::all()] {
            let actual = Parser::new_ext(&source, options)
                .into_offset_iter()
                .collect::<Vec<_>>();
            let expected = upstream::Parser::new_ext(
                &source,
                upstream::Options::from_bits_retain(options.bits()),
            )
            .into_offset_iter()
            .collect::<Vec<_>>();
            assert_eq!(
                format!("{actual:?}"),
                format!("{expected:?}"),
                "bytes={bytes}, options={options:?}"
            );
        }
    }
}

#[test]
fn kernel_benchmark_options_match_obsidian_dialect() {
    assert_eq!(options_for(MarkdownDialect::obsidian()).bits(), 0x0000_8d9e);
}

#[test]
fn full_events_offsets_iterator_forms_and_exhaustion_match_untouched_upstream() {
    // Upstream is Send but not Sync because its tree stores Cell<ListFlags>.
    fn send<T: Send>() {}
    send::<Parser<'static>>();
    send::<pulldown_cmark::OffsetIter<'static>>();
    send::<upstream::Parser<'static>>();
    send::<upstream::OffsetIter<'static>>();
    let fragments = [
        "",
        "한🙂\r\n",
        "***a*** ~~b~~\n\n",
        "`a` ``b ` c`` `unclosed\n\n",
        "$a$ $$b$$ ${x$} $y$\n\n",
        "[x][ref] ![a](b \"title\")\n\n[ref]: /url\n\n",
        "| a | b |\n| - | - |\n| *c* | 한 |\n\n",
        "> [!note] a\r\n> body\r\n\r\n- [ ] a\n- b\n\n",
        "# head {#id .c k=\"v\"}\n\n",
        "[^a]: note\n\nref [^a]\n\n",
        "<div>raw</div>\n\n",
        "---\nx: y\n---\n\n",
        "a\nb  \nc\\\nd\n\n",
    ];
    for bits in [
        0,
        options_for(MarkdownDialect::gfm()).bits(),
        options_for(MarkdownDialect::obsidian()).bits(),
        Options::all().bits(),
    ] {
        for sample in 0..128 {
            let source = (0..1 + sample % 9)
                .map(|index| fragments[(sample * 7 + index * 3) % fragments.len()])
                .collect::<String>();
            let opts = Options::from_bits_retain(bits);
            let original = upstream::Options::from_bits_retain(bits);
            let events = Parser::new_ext(&source, opts).collect::<Vec<_>>();
            let expected = upstream::Parser::new_ext(&source, original).collect::<Vec<_>>();
            assert_eq!(
                format!("{events:?}"),
                format!("{expected:?}"),
                "sample={sample} bits={bits}"
            );
            let mut offsets = Parser::new_ext(&source, opts).into_offset_iter();
            let actual = offsets.by_ref().collect::<Vec<_>>();
            let expected = upstream::Parser::new_ext(&source, original)
                .into_offset_iter()
                .collect::<Vec<_>>();
            assert_eq!(format!("{actual:?}"), format!("{expected:?}"));
            assert!(offsets.next().is_none());
            assert!(offsets.next().is_none());
            assert_eq!(
                events,
                actual
                    .into_iter()
                    .map(|(event, _)| event)
                    .collect::<Vec<_>>()
            );
        }
    }
}

#[test]
fn broken_link_callback_arguments_order_results_and_early_drop_match_upstream() {
    let source = "[missing] [x][NOPE] ![image][none]\n\n[ok]: /url\n\n[ok] [missing]\n";
    for take in [1, 3, usize::MAX] {
        let mut trace = Vec::new();
        let mut original_trace = Vec::new();
        let events = {
            let callback = |link: pulldown_cmark::BrokenLink<'_>| {
                trace.push(format!("{link:?}"));
                Some(("/fallback".into(), "title".into()))
            };
            Parser::new_with_broken_link_callback(source, Options::all(), Some(callback))
                .into_offset_iter()
                .take(take)
                .collect::<Vec<_>>()
        };
        let expected = {
            let callback = |link: upstream::BrokenLink<'_>| {
                original_trace.push(format!("{link:?}"));
                Some(("/fallback".into(), "title".into()))
            };
            upstream::Parser::new_with_broken_link_callback(
                source,
                upstream::Options::all(),
                Some(callback),
            )
            .into_offset_iter()
            .take(take)
            .collect::<Vec<_>>()
        };
        assert_eq!(trace, original_trace);
        assert_eq!(format!("{events:?}"), format!("{expected:?}"));
    }
}
