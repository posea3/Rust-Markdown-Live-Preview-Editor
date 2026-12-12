//! Dedicated-process detailed scopes. Outer assembly scopes supply the census;
//! leaf residuals exclude the two sequential String/metadata subscopes.
use super::assembly::{BuilderAssemblyMetric as Metric, BuilderAssemblyProfile};
use stats_alloc::{INSTRUMENTED_SYSTEM, Stats};
use std::cell::Cell;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct ChildPayloadProfile {
    pub metrics: [Metric; 16],
}
impl ChildPayloadProfile {
    pub const NAMES: [&'static str; 16] = [
        "frames",
        "tag_payload",
        "push_inline",
        "spill_alloc",
        "spill_grow",
        "spill_push",
        "deep_push",
        "finish_empty",
        "finish_single",
        "finish_multi",
        "finish_spilled",
        "leaf_string",
        "leaf_metadata",
        "leaf_other",
        "other",
        "total",
    ];
}
#[derive(Clone, Copy)]
pub(super) enum Scope {
    PushInline,
    SpillAlloc,
    SpillGrow,
    SpillPush,
    FinishEmpty,
    FinishSingle,
    FinishMulti,
    FinishSpilled,
    LeafString,
    LeafMetadata,
}
#[derive(Default)]
pub(super) struct Counters {
    stats: [Cell<Stats>; 10],
    operations: [Cell<u64>; 10],
}
fn add(a: Stats, b: Stats) -> Stats {
    Stats {
        allocations: a.allocations + b.allocations,
        deallocations: a.deallocations + b.deallocations,
        reallocations: a.reallocations + b.reallocations,
        bytes_allocated: a.bytes_allocated + b.bytes_allocated,
        bytes_deallocated: a.bytes_deallocated + b.bytes_deallocated,
        bytes_reallocated: a.bytes_reallocated + b.bytes_reallocated,
    }
}
fn stats(r: Metric) -> Stats {
    Stats {
        allocations: r.allocations,
        deallocations: r.deallocations,
        reallocations: r.reallocations,
        bytes_allocated: r.bytes_allocated,
        bytes_deallocated: r.bytes_deallocated,
        bytes_reallocated: r.bytes_reallocated,
    }
}
impl Counters {
    pub fn finish(&self, outer: BuilderAssemblyProfile) -> ChildPayloadProfile {
        let mut metrics = [Metric::default(); 16];
        for (target, source) in [(0, 0), (1, 1), (6, 4)] {
            metrics[target] = outer.metrics[source];
        }
        for (source, target) in [2, 3, 4, 5, 7, 8, 9, 10, 11, 12].into_iter().enumerate() {
            metrics[target] =
                Metric::from_stats(self.stats[source].get(), self.operations[source].get());
        }
        metrics[13] = Metric::from_stats(
            stats(outer.metrics[2]) - self.stats[8].get() - self.stats[9].get(),
            outer.metrics[2].operations,
        );
        let mut sum = Stats::default();
        let mut operations = 0;
        for row in &metrics[..14] {
            sum = add(sum, stats(*row));
            operations += row.operations;
        }
        metrics[14] = Metric::from_stats(stats(outer.metrics[7]) - sum, 0);
        metrics[15] = Metric::from_stats(stats(outer.metrics[7]), operations);
        ChildPayloadProfile { metrics }
    }
}
pub(super) fn measure<T>(profile: Option<&Counters>, scope: Scope, work: impl FnOnce() -> T) -> T {
    let Some(profile) = profile else {
        return work();
    };
    let index = scope as usize;
    let before = INSTRUMENTED_SYSTEM.stats();
    let value = work();
    let counts = INSTRUMENTED_SYSTEM.stats() - before;
    profile.stats[index].set(add(profile.stats[index].get(), counts));
    profile.operations[index].set(
        profile.operations[index]
            .get()
            .checked_add(1)
            .expect("bounded child/payload operations"),
    );
    value
}
