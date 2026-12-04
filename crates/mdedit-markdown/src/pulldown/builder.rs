//! Explicit builder intervals. Payload includes strings until partitioning.
use super::allocation::add_counts;
use crate::{SyntaxKind, SyntaxSnapshot};
use stats_alloc::{INSTRUMENTED_SYSTEM, Stats};
use std::cell::Cell;

#[derive(Clone, Copy)]
pub(super) enum Scope {
    Children,
    Payload,
    Stack,
}
#[derive(Default)]
pub(super) struct Counters {
    children: Cell<Stats>,
    payload: Cell<Stats>,
    stack: Cell<Stats>,
}
impl Counters {
    fn cell(&self, scope: Scope) -> &Cell<Stats> {
        match scope {
            Scope::Children => &self.children,
            Scope::Payload => &self.payload,
            Scope::Stack => &self.stack,
        }
    }
    pub fn get(&self, scope: Scope) -> Stats {
        self.cell(scope).get()
    }
    #[cfg(test)]
    pub fn set(&self, scope: Scope, stats: Stats) {
        self.cell(scope).set(stats);
    }
}
pub(super) fn measure<T>(profile: Option<&Counters>, scope: Scope, work: impl FnOnce() -> T) -> T {
    let Some(profile) = profile else {
        return work();
    };
    let before = INSTRUMENTED_SYSTEM.stats();
    let value = work();
    let counts = INSTRUMENTED_SYSTEM.stats() - before;
    let cell = profile.cell(scope);
    cell.set(add_counts(cell.get(), counts));
    value
}
pub(super) fn partition(profile: &Counters, strings: Stats, total: Stats) -> [Stats; 6] {
    let children = profile.get(Scope::Children);
    let payload = profile.get(Scope::Payload);
    let stack = profile.get(Scope::Stack);
    [
        children,
        payload - strings,
        stack,
        strings,
        total - add_counts(add_counts(children, payload), stack),
        total,
    ]
}
pub(super) fn emit(
    call: u64,
    profile: &Counters,
    strings: Stats,
    total: Stats,
    syntax: &SyntaxSnapshot,
) {
    let stages = [
        "children",
        "node_payload",
        "builder_stack",
        "metadata_strings",
        "other",
        "total",
    ];
    for (stage, r) in stages.into_iter().zip(partition(profile, strings, total)) {
        eprintln!(
            "builder-metric,{call},{stage},{},{},{},{},{},{}",
            r.allocations,
            r.deallocations,
            r.reallocations,
            r.bytes_allocated,
            r.bytes_deallocated,
            r.bytes_reallocated
        );
    }
    let mut shape = [0usize; 9];
    let mut pending = vec![syntax.root()];
    while let Some(node) = pending.pop() {
        let n = node.children().len();
        match node.kind() {
            SyntaxKind::Paragraph => {
                shape[0] += 1;
                match n {
                    1 => shape[1] += 1,
                    2 => shape[2] += 1,
                    3.. => shape[3] += 1,
                    _ => {}
                }
                shape[4] += node.child_capacity();
            }
            SyntaxKind::ListItem => {
                shape[5] += 1;
                match n {
                    1 => shape[6] += 1,
                    2 => shape[7] += 1,
                    _ => {}
                }
                shape[8] += node.child_capacity();
            }
            _ => {}
        }
        pending.extend(node.children());
    }
    eprintln!(
        "builder-shape,{call},{},{},{},{},{},{},{},{},{}",
        shape[0], shape[1], shape[2], shape[3], shape[4], shape[5], shape[6], shape[7], shape[8]
    );
    eprintln!("builder-end,{call},complete");
}
