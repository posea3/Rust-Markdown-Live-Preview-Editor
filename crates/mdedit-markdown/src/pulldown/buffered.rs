//! Bounded child buffers; frames deeper than the window keep the original Vec path.
#[cfg(feature = "builder-assembly-profiling")]
use super::assembly;
#[cfg(feature = "child-payload-profiling")]
use super::child_payload;
use super::{
    Event, OpenNode, Range, RawFallbackReason, Revision, SyntaxKind, SyntaxNode, SyntaxSnapshot,
    TextRange, TextSize, checked_range, node_from_event, node_from_tag,
};
#[cfg(feature = "parse-allocation-profiling")]
use super::{builder, ownership};

const DEPTH: usize = 16;
const INLINE: usize = 4;

#[derive(Default)]
struct Children {
    inline: [Option<SyntaxNode>; INLINE],
    len: usize,
    spilled: Vec<SyntaxNode>,
}
impl Children {
    #[cfg(feature = "child-payload-profiling")]
    fn push_scope(&self) -> child_payload::Scope {
        use child_payload::Scope::*;
        if self.spilled.capacity() != 0 {
            if self.spilled.len() == self.spilled.capacity() {
                SpillGrow
            } else {
                SpillPush
            }
        } else if self.len < INLINE {
            PushInline
        } else {
            SpillAlloc
        }
    }
    #[cfg(feature = "child-payload-profiling")]
    fn finish_scope(&self) -> child_payload::Scope {
        use child_payload::Scope::*;
        if self.spilled.capacity() != 0 {
            FinishSpilled
        } else {
            match self.len {
                0 => FinishEmpty,
                1 => FinishSingle,
                _ => FinishMulti,
            }
        }
    }
    #[cfg_attr(feature = "builder-stack-labels", inline(never))]
    fn push(&mut self, child: SyntaxNode, midpoint: bool) {
        if self.spilled.capacity() != 0 {
            // Newly buffered depths formerly used 4/8/16 Vec slots. Skip the
            // first four-slot request, insert one 12-slot midpoint, then return
            // to the original 16/32/... ladder. Capacity never exceeds that
            // ladder, and wide frames avoid unbounded small-step growth.
            if midpoint && self.spilled.len() == self.spilled.capacity() {
                let target = match self.spilled.capacity() {
                    8 => Some(12),
                    12 => Some(16),
                    _ => None,
                };
                if let Some(target) = target {
                    self.spilled.reserve_exact(target - self.spilled.len());
                }
            }
            self.spilled.push(child);
        } else if self.len < INLINE {
            self.inline[self.len] = Some(child);
            self.len += 1;
        } else {
            let mut values = Vec::with_capacity(INLINE * 2);
            for value in &mut self.inline {
                values.push(value.take().expect("buffered child exists"));
            }
            values.push(child);
            self.spilled = values;
        }
    }
    #[cfg_attr(feature = "builder-stack-labels", inline(never))]
    fn finish_legacy(mut self) -> Vec<SyntaxNode> {
        if self.spilled.capacity() != 0 {
            return self.spilled;
        }
        let mut values = finish_vec_allocate(self.len);
        finish_vec_transfer(&mut self.inline[..self.len], &mut values);
        values
    }

    #[cfg_attr(feature = "builder-stack-labels", inline(never))]
    fn finish(&mut self) -> Vec<SyntaxNode> {
        if self.spilled.capacity() == 0 && (2..=INLINE).contains(&self.len) {
            return self.finish_multi();
        }
        let len = std::mem::take(&mut self.len);
        if self.spilled.capacity() != 0 {
            return std::mem::take(&mut self.spilled);
        }
        let mut values = finish_vec_allocate(len);
        finish_vec_transfer(&mut self.inline[..len], &mut values);
        values
    }

    #[cfg_attr(feature = "child-payload-stack-labels", inline(never))]
    #[cfg_attr(not(feature = "child-payload-stack-labels"), inline(always))]
    fn finish_multi(&mut self) -> Vec<SyntaxNode> {
        debug_assert_eq!(self.spilled.capacity(), 0);
        let len = std::mem::take(&mut self.len);
        let [a, b, c, d] = &mut self.inline;
        match len {
            2 => vec![
                a.take().expect("buffered child exists"),
                b.take().expect("buffered child exists"),
            ],
            3 => vec![
                a.take().expect("buffered child exists"),
                b.take().expect("buffered child exists"),
                c.take().expect("buffered child exists"),
            ],
            4 => vec![
                a.take().expect("buffered child exists"),
                b.take().expect("buffered child exists"),
                c.take().expect("buffered child exists"),
                d.take().expect("buffered child exists"),
            ],
            _ => unreachable!("multi finish requires two to four inline children"),
        }
    }

    #[cfg_attr(feature = "builder-stack-labels", inline(never))]
    fn finish_policy(&mut self, legacy: bool) -> Vec<SyntaxNode> {
        if legacy {
            std::mem::take(self).finish_legacy()
        } else {
            self.finish()
        }
    }
}

#[cfg_attr(feature = "child-payload-stack-labels", inline(never))]
#[cfg_attr(not(feature = "child-payload-stack-labels"), inline(always))]
fn finish_vec_allocate(len: usize) -> Vec<SyntaxNode> {
    Vec::with_capacity(len)
}
#[cfg_attr(feature = "child-payload-stack-labels", inline(never))]
#[cfg_attr(not(feature = "child-payload-stack-labels"), inline(always))]
fn finish_vec_transfer(slots: &mut [Option<SyntaxNode>], values: &mut Vec<SyntaxNode>) {
    for slot in slots {
        values.push(slot.take().expect("buffered child exists"));
    }
}

pub(super) fn build<'a>(
    revision: Revision,
    source: &'a str,
    events: impl IntoIterator<Item = (Event<'a>, Range<usize>)>,
    #[cfg(feature = "parse-allocation-profiling")] profile: Option<&ownership::Counters>,
    #[cfg(feature = "parse-allocation-profiling")] builder_profile: Option<&builder::Counters>,
    #[cfg(feature = "builder-assembly-profiling")] assembly_profile: Option<&assembly::Counters>,
    #[cfg(feature = "child-payload-profiling")] detail_profile: Option<&child_payload::Counters>,
) -> SyntaxSnapshot {
    let legacy_finish = {
        #[cfg(feature = "cost-profiling")]
        {
            crate::cost_profile::is_text_baseline()
        }
        #[cfg(not(feature = "cost-profiling"))]
        {
            false
        }
    };
    #[cfg(feature = "cost-profiling")]
    let mut work = crate::cost_profile::ParseWork {
        events: 0,
        nodes: 1,
    };
    let Ok(source_len) = TextSize::try_from_usize(source.len()) else {
        unreachable!("DocumentSnapshot already enforces the mdedit source-size limit");
    };
    let whole_range =
        TextRange::new(TextSize::ZERO, source_len).expect("whole source range is ordered");
    // Keep OpenNode and its heap Vec identical to the legacy baseline. Only a
    // fixed number of shallow frames use extra stack scratch.
    let mut children: [Children; DEPTH] = std::array::from_fn(|_| Children::default());
    let mut stack = assembly_work!(
        assembly_profile,
        Frames,
        builder_work!(
            builder_profile,
            Stack,
            vec![OpenNode {
                node: SyntaxNode::new(SyntaxKind::Document, whole_range),
                expected_end: None
            }]
        )
    );
    for (event, byte_range) in events {
        #[cfg(feature = "cost-profiling")]
        {
            work.events += 1;
        }
        let Some(range) = checked_range(source, byte_range) else {
            return SyntaxSnapshot::raw_fallback(
                revision,
                source_len,
                RawFallbackReason::InvalidSourceRange,
            );
        };
        let child = match event {
            Event::Start(tag) => {
                #[cfg(feature = "cost-profiling")]
                {
                    work.nodes += 1;
                }
                let expected_end = tag.to_end();
                let node = assembly_work!(
                    assembly_profile,
                    TagPayload,
                    builder_work!(
                        builder_profile,
                        Payload,
                        node_from_tag(
                            tag,
                            range,
                            #[cfg(feature = "parse-allocation-profiling")]
                            profile
                        )
                    )
                );
                assembly_work!(
                    assembly_profile,
                    Frames,
                    builder_work!(
                        builder_profile,
                        Stack,
                        stack.push(OpenNode {
                            node,
                            expected_end: Some(expected_end)
                        })
                    )
                );
                continue;
            }
            Event::End(end) => {
                if stack.len() == 1 {
                    return SyntaxSnapshot::raw_fallback(
                        revision,
                        source_len,
                        RawFallbackReason::UnbalancedEvents,
                    );
                }
                let mut open = stack.pop().expect("non-root frame exists");
                if open.expected_end != Some(end) {
                    return SyntaxSnapshot::raw_fallback(
                        revision,
                        source_len,
                        RawFallbackReason::MismatchedEndTag,
                    );
                }
                let depth = stack.len();
                if depth < DEPTH {
                    let values = assembly_work!(
                        assembly_profile,
                        ChildFinish,
                        builder_work!(
                            builder_profile,
                            Children,
                            child_work!(
                                detail_profile,
                                children[depth].finish_scope(),
                                children[depth].finish_policy(legacy_finish)
                            )
                        )
                    );
                    open.node = open.node.with_children(values);
                }
                open.node
            }
            leaf => {
                #[cfg(feature = "cost-profiling")]
                {
                    work.nodes += 1;
                }
                assembly_work!(
                    assembly_profile,
                    LeafPayload,
                    builder_work!(
                        builder_profile,
                        Payload,
                        node_from_event(
                            leaf,
                            range,
                            #[cfg(feature = "parse-allocation-profiling")]
                            profile,
                            #[cfg(feature = "child-payload-profiling")]
                            detail_profile
                        )
                    )
                )
            }
        };
        let depth = stack.len() - 1;
        builder_work!(builder_profile, Children, {
            if depth < DEPTH {
                assembly_work!(
                    assembly_profile,
                    ShallowPush,
                    child_work!(
                        detail_profile,
                        children[depth].push_scope(),
                        children[depth].push(child, depth >= 8)
                    )
                );
            } else {
                assembly_work!(
                    assembly_profile,
                    DeepPush,
                    stack
                        .last_mut()
                        .expect("document root remains")
                        .node
                        .push_child(child)
                );
            }
        });
    }
    if stack.len() != 1 {
        return SyntaxSnapshot::raw_fallback(
            revision,
            source_len,
            RawFallbackReason::UnbalancedEvents,
        );
    }
    let root = stack.pop().expect("document root exists").node;
    let values = assembly_work!(
        assembly_profile,
        ChildFinish,
        builder_work!(
            builder_profile,
            Children,
            child_work!(
                detail_profile,
                children[0].finish_scope(),
                children[0].finish_policy(legacy_finish)
            )
        )
    );
    SyntaxSnapshot::parsed(revision, source_len, root.with_children(values))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn multi_finish_moves_owned_values_once_and_reuses_every_inline_slot() {
        use crate::SyntaxMetadata;
        let mut children = Children::default();
        for len in [2, 3, 4, 4, 2, 3] {
            let mut expected = Vec::new();
            let mut pointers = Vec::new();
            for index in 0..len {
                let content = format!("owned 한🙂 {len}/{index}");
                pointers.push(content.as_ptr());
                let node =
                    SyntaxNode::new(SyntaxKind::InlineCode, TextRange::empty(TextSize::ZERO))
                        .with_metadata(SyntaxMetadata::InlineCode { content });
                expected.push(node.clone());
                children.push(node, false);
            }
            let values = children.finish_multi();
            assert_eq!(values, expected);
            assert_eq!(values.len(), len);
            assert_eq!(values.capacity(), len);
            for (node, pointer) in values.iter().zip(pointers) {
                let SyntaxMetadata::InlineCode { content } = node.metadata() else {
                    panic!("owned inline payload lost")
                };
                assert_eq!(content.as_ptr(), pointer);
            }
            assert_eq!(children.len, 0);
            assert!(children.inline.iter().all(Option::is_none));
            assert_eq!(children.spilled.capacity(), 0);
        }
    }
    use crate::SyntaxMetadata;
    use pulldown_cmark::{Tag, TagEnd};

    #[test]
    fn small_and_spilled_children_keep_owned_values_and_order() {
        let range = TextRange::new(TextSize::ZERO, TextSize::new(1)).unwrap();
        for n in [0_usize, 1, 2, 3, 4, 5, 257] {
            let mut values = Children::default();
            let mut expected = Vec::new();
            for i in 0..n {
                let node = SyntaxNode::new(SyntaxKind::InlineCode, range).with_metadata(
                    SyntaxMetadata::InlineCode {
                        content: format!("한글-{i}"),
                    },
                );
                expected.push(node.clone());
                values.push(node, false);
            }
            let actual = values.finish();
            assert_eq!(actual, expected);
            assert_eq!(actual.clone(), expected);
            assert!(actual.capacity() <= n.max(1).next_power_of_two());
        }
        if cfg!(target_pointer_width = "64") {
            assert_eq!(size_of::<OpenNode>(), 56);
        }
        assert!(size_of::<[Children; DEPTH]>() <= 4096);
    }

    #[test]
    fn deep_frames_and_early_fallback_match_the_legacy_builder() {
        let mut nested = Vec::new();
        for _ in 0..257 {
            nested.push((Event::Start(Tag::Paragraph), 0..1));
        }
        nested.push((Event::Text("x".into()), 0..1));
        for _ in 0..257 {
            nested.push((Event::End(TagEnd::Paragraph), 0..1));
        }
        for events in [
            nested,
            vec![(Event::End(TagEnd::Paragraph), 0..1)],
            vec![
                (Event::Start(Tag::Strong), 0..1),
                (Event::End(TagEnd::Paragraph), 0..1),
            ],
            vec![
                (Event::Start(Tag::Paragraph), 0..1),
                (Event::Text("x".into()), 0..2),
            ],
            vec![(Event::Start(Tag::Paragraph), 0..1)],
        ] {
            let old = super::super::build_snapshot_legacy(
                Revision::initial(),
                "x",
                events.clone(),
                #[cfg(feature = "parse-allocation-profiling")]
                None,
                #[cfg(feature = "parse-allocation-profiling")]
                None,
            );
            let new = build(
                Revision::initial(),
                "x",
                events,
                #[cfg(feature = "parse-allocation-profiling")]
                None,
                #[cfg(feature = "parse-allocation-profiling")]
                None,
                #[cfg(feature = "builder-assembly-profiling")]
                None,
                #[cfg(feature = "child-payload-profiling")]
                None,
            );
            assert_eq!(old.status(), new.status());
            assert_eq!(old.root(), new.root());
        }
    }

    #[test]
    fn one_buffer_can_finish_repeated_inline_spilled_and_empty_frames() {
        let mut buffer = Children::default();
        let range = TextRange::new(TextSize::ZERO, TextSize::new(1)).unwrap();
        for n in [4_usize, 0, 1, 5, 0, 2, 257, 3, 0] {
            for i in 0..n {
                buffer.push(
                    SyntaxNode::new(SyntaxKind::InlineCode, range).with_metadata(
                        SyntaxMetadata::InlineCode {
                            content: i.to_string(),
                        },
                    ),
                    false,
                );
            }
            let values = buffer.finish();
            assert_eq!(values.len(), n);
            for (i, node) in values.iter().enumerate() {
                assert_eq!(
                    node.metadata(),
                    &SyntaxMetadata::InlineCode {
                        content: i.to_string()
                    }
                );
            }
            assert_eq!(buffer.len, 0);
            assert!(buffer.spilled.is_empty());
            assert!(buffer.inline.iter().all(Option::is_none));
        }
    }

    #[cfg(feature = "payload-diagnostics")]
    #[test]
    fn sixteen_frame_window_has_exact_small_children_and_legacy_deep_fallback() {
        for depth in [8, 14, 15, 16, 17, 257] {
            for count in [0, 1, 4, 5, 8, 9, 10, 12, 13, 16, 17, 33] {
                let mut events = vec![(Event::Start(Tag::Paragraph), 0..1); depth];
                for _ in 0..count {
                    events.push((Event::Text("x".into()), 0..1));
                }
                events.extend(vec![(Event::End(TagEnd::Paragraph), 0..1); depth]);
                let old = super::super::build_snapshot_legacy(
                    Revision::initial(),
                    "x",
                    events.clone(),
                    #[cfg(feature = "parse-allocation-profiling")]
                    None,
                    #[cfg(feature = "parse-allocation-profiling")]
                    None,
                );
                let new = build(
                    Revision::initial(),
                    "x",
                    events,
                    #[cfg(feature = "parse-allocation-profiling")]
                    None,
                    #[cfg(feature = "parse-allocation-profiling")]
                    None,
                    #[cfg(feature = "builder-assembly-profiling")]
                    None,
                    #[cfg(feature = "child-payload-profiling")]
                    None,
                );
                assert_eq!(old.root(), new.root());
                assert_eq!(old.status(), new.status());
                let mut node = new.root();
                for _ in 0..depth {
                    node = &node.children()[0];
                }
                assert_eq!(node.children().len(), count);
                if depth < 16 && count <= 4 {
                    assert_eq!(node.child_capacity(), count, "depth={depth},count={count}");
                } else if depth < 16 && (9..=12).contains(&count) {
                    assert_eq!(
                        node.child_capacity(),
                        12,
                        "deep midpoint depth={depth},count={count}"
                    );
                } else if depth >= 16 {
                    let mut legacy = old.root();
                    for _ in 0..depth {
                        legacy = &legacy.children()[0];
                    }
                    assert_eq!(node.child_capacity(), legacy.child_capacity());
                }
            }
        }
        #[cfg(target_pointer_width = "64")]
        {
            assert_eq!(size_of::<OpenNode>(), 56);
            assert_eq!(size_of::<[Children; DEPTH]>(), 3584);
        }
        assert!(size_of::<[Children; DEPTH]>() <= 4096);
    }

    #[test]
    fn deep_midpoint_returns_to_geometric_growth_and_preserves_owned_order() {
        let range = TextRange::empty(TextSize::ZERO);
        for count in [0_usize, 1, 4, 5, 8, 9, 10, 12, 13, 16, 17, 33, 257] {
            let mut buffer = Children::default();
            for index in 0..count {
                buffer.push(
                    SyntaxNode::new(SyntaxKind::InlineCode, range).with_metadata(
                        SyntaxMetadata::InlineCode {
                            content: format!("한🙂-{index}"),
                        },
                    ),
                    true,
                );
            }
            let values = buffer.finish();
            assert_eq!(values.len(), count);
            assert!(values.capacity() <= count.max(1).next_power_of_two());
            if (9..=12).contains(&count) {
                assert_eq!(values.capacity(), 12);
            }
            for (index, value) in values.iter().enumerate() {
                assert_eq!(
                    value.metadata(),
                    &SyntaxMetadata::InlineCode {
                        content: format!("한🙂-{index}")
                    }
                );
            }
            assert!(buffer.spilled.is_empty());
            assert!(buffer.inline.iter().all(Option::is_none));
        }
    }
}
