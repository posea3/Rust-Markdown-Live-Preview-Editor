//! Process-global request attribution. Only enabled in diagnostic builds.
//! Iterator snapshots preserve streaming but perturb execution time.
use super::{Parser, build_snapshot_impl, options_for, ownership};
use crate::{MarkdownDialect, SyntaxMetadata, SyntaxNode, SyntaxSnapshot};
use mdedit_core::DocumentSnapshot;
use stats_alloc::{INSTRUMENTED_SYSTEM, Stats};
use std::{
    cell::Cell,
    sync::atomic::{AtomicU64, Ordering},
};

pub(super) fn add_counts(left: Stats, right: Stats) -> Stats {
    Stats {
        allocations: left.allocations + right.allocations,
        deallocations: left.deallocations + right.deallocations,
        reallocations: left.reallocations + right.reallocations,
        bytes_allocated: left.bytes_allocated + right.bytes_allocated,
        bytes_deallocated: left.bytes_deallocated + right.bytes_deallocated,
        bytes_reallocated: left.bytes_reallocated + right.bytes_reallocated,
    }
}

struct CountedEvents<'a, I> {
    inner: I,
    counts: &'a Cell<Stats>,
}
impl<'a, I> CountedEvents<'a, I> {
    fn new(inner: I, counts: &'a Cell<Stats>) -> Self {
        Self { inner, counts }
    }
}
impl<I: Iterator> Iterator for CountedEvents<'_, I> {
    type Item = I::Item;
    fn next(&mut self) -> Option<Self::Item> {
        let before = INSTRUMENTED_SYSTEM.stats();
        let event = self.inner.next();
        let delta = INSTRUMENTED_SYSTEM.stats() - before;
        self.counts.set(add_counts(self.counts.get(), delta));
        event
    }
}

pub(super) fn parse(snapshot: &DocumentSnapshot, dialect: &MarkdownDialect) -> SyntaxSnapshot {
    static NEXT: AtomicU64 = AtomicU64::new(1);
    let call = NEXT.fetch_add(1, Ordering::Relaxed);
    eprintln!("alloc-begin,{call},streaming");
    let before = INSTRUMENTED_SYSTEM.stats();
    let source = snapshot.text_view();
    let source_text = INSTRUMENTED_SYSTEM.stats() - before;
    let before = INSTRUMENTED_SYSTEM.stats();
    let parser = Parser::new_ext(&source, options_for(*dialect));
    let parser_init = INSTRUMENTED_SYSTEM.stats() - before;
    let init = parser.mdedit_init_allocations();
    let decoded = Cell::new(Stats::default());
    let ownership = ownership::Counters::default();
    let builder = super::builder::Counters::default();
    let before = INSTRUMENTED_SYSTEM.stats();
    let syntax = build_snapshot_impl(
        snapshot.revision(),
        &source,
        CountedEvents::new(parser.into_offset_iter(), &decoded),
        Some(&ownership),
        Some(&builder),
    );
    // build_snapshot owns the iterator: parser teardown is included here,
    // including an early fallback. Destruction of yielded events belongs to
    // the consumer, rather than to its preceding next() call.
    let build = INSTRUMENTED_SYSTEM.stats() - before;
    let decode_events = decoded.get();
    let syntax_and_parser_drop = build - decode_events;
    let before = INSTRUMENTED_SYSTEM.stats();
    drop(source);
    let source_drop = INSTRUMENTED_SYSTEM.stats() - before;
    let total = [
        source_text,
        parser_init,
        decode_events,
        syntax_and_parser_drop,
        source_drop,
    ]
    .into_iter()
    .fold(Stats::default(), add_counts);
    for (stage, counts) in [
        ("source_text", source_text),
        ("parser_init", parser_init),
        ("decode_events", decode_events),
        ("syntax_and_parser_drop", syntax_and_parser_drop),
        ("source_drop", source_drop),
        ("total", total),
    ] {
        eprintln!(
            "alloc-metric,{call},{stage},{},{},{},{},{},{}",
            counts.allocations,
            counts.deallocations,
            counts.reallocations,
            counts.bytes_allocated,
            counts.bytes_deallocated,
            counts.bytes_reallocated
        );
    }
    // Structural traversal and diagnostic emission are outside attributed
    // totals, but remain inside the featured outer parse call.
    let mut pending = vec![syntax.root()];
    let (mut nodes, mut slots, mut metadata_nodes, mut metadata_bytes) = (0, 0, 0, 0);
    while let Some(node) = pending.pop() {
        nodes += 1;
        slots += node.child_capacity();
        metadata_nodes += usize::from(!matches!(node.metadata(), SyntaxMetadata::None));
        metadata_bytes += node.metadata_heap_bytes();
        pending.extend(node.children());
    }
    eprintln!(
        "alloc-shape,{call},{nodes},{slots},{metadata_nodes},{},{},{metadata_bytes}",
        size_of::<SyntaxNode>(),
        size_of::<SyntaxMetadata>()
    );
    for (stage, counts) in [
        ("tree_nodes", init.tree_nodes),
        ("tree_spine", init.tree_spine),
        ("storage_vectors", init.storage_vectors),
        ("other", init.other),
        ("total", init.total),
    ] {
        eprintln!(
            "init-metric,{call},{stage},{},{},{},{},{},{}",
            counts.allocations,
            counts.deallocations,
            counts.reallocations,
            counts.bytes_allocated,
            counts.bytes_deallocated,
            counts.bytes_reallocated
        );
    }
    eprintln!(
        "init-shape,{call},{},{},{},{},{},{},{},{},{}",
        init.source_bytes,
        init.node_bytes,
        init.nodes,
        init.node_capacity,
        init.spine_capacity,
        init.link_capacity,
        init.cow_capacity,
        init.alignment_capacity,
        init.heading_capacity
    );
    eprintln!("init-end,{call},complete");
    ownership.emit(call);
    super::builder::emit(
        call,
        &builder,
        ownership.requests(),
        syntax_and_parser_drop,
        &syntax,
    );
    super::storage::Profile::collect(&syntax).emit(call);
    eprintln!("alloc-end,{call},complete");
    syntax
}

#[cfg(test)]
mod tests {
    use super::super::{Event, Revision, TagEnd, build_snapshot};
    use super::*;
    use crate::{ParseStatus, RawFallbackReason};
    use stats_alloc::Stats;
    use std::{cell::Cell, rc::Rc};

    #[test]
    fn accumulated_counts_preserve_signed_reallocation_and_distinct_operations() {
        let first = Stats {
            allocations: 2,
            deallocations: 1,
            reallocations: 3,
            bytes_allocated: 200,
            bytes_deallocated: 100,
            bytes_reallocated: -40,
        };
        let next = Stats {
            allocations: 5,
            deallocations: 4,
            reallocations: 1,
            bytes_allocated: 300,
            bytes_deallocated: 200,
            bytes_reallocated: 10,
        };
        let combined = add_counts(first, next);
        assert_eq!(
            combined,
            Stats {
                allocations: 7,
                deallocations: 5,
                reallocations: 4,
                bytes_allocated: 500,
                bytes_deallocated: 300,
                bytes_reallocated: -30
            }
        );
        assert_eq!(combined - next, first);
    }

    #[test]
    fn allocation_iterator_keeps_first_fallback_and_early_consumption() {
        let seen = Rc::new(Cell::new(0));
        let events = [
            (Event::End(TagEnd::Paragraph), 0..1),
            (Event::Text("later".into()), 0..1),
        ]
        .into_iter()
        .inspect(|_| seen.set(seen.get() + 1));
        let counts = Cell::new(Stats::default());
        let syntax = build_snapshot(
            Revision::initial(),
            "a",
            CountedEvents::new(events, &counts),
        );
        assert_eq!(
            syntax.status(),
            ParseStatus::RawFallback(RawFallbackReason::UnbalancedEvents)
        );
        assert_eq!(seen.get(), 1);
    }
}
