#![cfg(feature = "mdedit-node-access-profiling")]
use pulldown_cmark::{Event, Options, Parser};

#[test]
fn constructor_and_second_pass_accesses_keep_the_exact_event_stream() {
    for source in [
        "",
        "한🙂 **bold** [link](target)",
        "- one\n  - two\n",
        "|a|b|\n|-|-|\n|1|2|\n",
        "$x$ and `code`\r\n",
    ] {
        let options = Options::ENABLE_TABLES | Options::ENABLE_MATH;
        let parser = Parser::new_ext(source, options);
        let initial = parser.mdedit_node_access_profile();
        let mut offsets = parser.into_offset_iter();
        assert_eq!(offsets.mdedit_node_access_profile(), initial);
        let mut events = Vec::new();
        while let Some((event, range)) = offsets.next() {
            assert!(range.start <= range.end && range.end <= source.len());
            assert!(source.is_char_boundary(range.start) && source.is_char_boundary(range.end));
            events.push(event);
        }
        let final_counts = offsets.mdedit_node_access_profile();
        assert!(final_counts.shared >= initial.shared && final_counts.mutable >= initial.mutable);
        assert!(!initial.overflowed && !final_counts.overflowed);
        assert_eq!(offsets.next(), None);
        assert_eq!(offsets.mdedit_node_access_profile(), final_counts);
        let direct: Vec<Event<'_>> = Parser::new_ext(source, options).collect();
        assert_eq!(events, direct);
        if !source.is_empty() {
            assert!(final_counts.shared > initial.shared);
        }
    }
}

#[test]
fn diagnostic_parser_keeps_send() {
    fn assert_send<T: Send>() {}
    assert_send::<Parser<'static>>();
}

#[test]
fn end_events_need_only_one_item_and_one_sibling_shared_request() {
    let source = "**한🙂** and *word*\n\nnext";
    let mut offsets = Parser::new_ext(source, Options::empty()).into_offset_iter();
    let mut events = Vec::new();
    loop {
        let before = offsets.mdedit_node_access_profile();
        let Some((event, range)) = offsets.next() else {
            break;
        };
        let after = offsets.mdedit_node_access_profile();
        if matches!(event, Event::End(_)) {
            assert_eq!(after.shared - before.shared, 2, "offset end {event:?}");
            assert_eq!(after.mutable, before.mutable);
        }
        assert!(range.start <= range.end && range.end <= source.len());
        assert!(source.is_char_boundary(range.start) && source.is_char_boundary(range.end));
        events.push(event);
    }
    let mut parser = Parser::new_ext(source, Options::empty());
    let mut direct = Vec::new();
    loop {
        let before = parser.mdedit_node_access_profile();
        let Some(event) = parser.next() else { break };
        let after = parser.mdedit_node_access_profile();
        if matches!(event, Event::End(_)) {
            assert_eq!(after.shared - before.shared, 2, "direct end {event:?}");
            assert_eq!(after.mutable, before.mutable);
        }
        direct.push(event);
    }
    assert_eq!(events, direct);
    assert_eq!(
        events.iter().filter(|e| matches!(e, Event::End(_))).count(),
        4
    );
}
