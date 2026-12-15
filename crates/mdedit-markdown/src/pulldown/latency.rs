//! Four coarse intervals on the default streaming ownership path.
use super::*;
use std::{
    sync::atomic::{AtomicU64, Ordering},
    time::Instant,
};

pub(super) struct Clocks {
    pub(super) stages: [u128; 4],
    pub(super) total: u128,
}

pub(super) fn measure(
    snapshot: &DocumentSnapshot,
    dialect: &MarkdownDialect,
) -> (SyntaxSnapshot, Clocks) {
    let t0 = Instant::now();
    let source = snapshot.text_view();
    let t1 = Instant::now();
    let parser = Parser::new_ext(&source, options_for(*dialect)).into_offset_iter();
    let t2 = Instant::now();
    let syntax = build_snapshot(snapshot.revision(), &source, parser);
    let t3 = Instant::now();
    drop(source);
    let t4 = Instant::now();
    (
        syntax,
        Clocks {
            stages: [
                (t1 - t0).as_nanos(),
                (t2 - t1).as_nanos(),
                (t3 - t2).as_nanos(),
                (t4 - t3).as_nanos(),
            ],
            total: (t4 - t0).as_nanos(),
        },
    )
}

pub(super) fn parse(snapshot: &DocumentSnapshot, dialect: &MarkdownDialect) -> SyntaxSnapshot {
    static NEXT: AtomicU64 = AtomicU64::new(1);
    let call = NEXT.fetch_add(1, Ordering::Relaxed);
    let (syntax, clocks) = measure(snapshot, dialect);
    let [source, init, tree, source_drop] = clocks.stages;
    eprintln!(
        "stream-parse,{call},{source},{init},{tree},{source_drop},{}",
        clocks.total
    );
    syntax
}
