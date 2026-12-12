//! Dedicated-process request scopes; never enabled in ordinary/native CPU builds.
use stats_alloc::{INSTRUMENTED_SYSTEM, Stats};
use std::cell::Cell;

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct BuilderAssemblyMetric {
    pub operations: u64,
    pub allocations: usize,
    pub deallocations: usize,
    pub reallocations: usize,
    pub bytes_allocated: usize,
    pub bytes_deallocated: usize,
    pub bytes_reallocated: isize,
}
impl BuilderAssemblyMetric {
    pub(super) fn from_stats(r: Stats, operations: u64) -> Self {
        Self {
            operations,
            allocations: r.allocations,
            deallocations: r.deallocations,
            reallocations: r.reallocations,
            bytes_allocated: r.bytes_allocated,
            bytes_deallocated: r.bytes_deallocated,
            bytes_reallocated: r.bytes_reallocated,
        }
    }
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct BuilderAssemblyProfile {
    pub metrics: [BuilderAssemblyMetric; 8],
}
impl BuilderAssemblyProfile {
    pub const NAMES: [&'static str; 8] = [
        "frames",
        "tag_payload",
        "leaf_payload",
        "child_push_shallow",
        "child_push_deep",
        "child_finish",
        "other",
        "total",
    ];
}
#[derive(Clone, Copy)]
pub(super) enum Scope {
    Frames,
    TagPayload,
    LeafPayload,
    ShallowPush,
    DeepPush,
    ChildFinish,
}
#[derive(Default)]
pub(super) struct Counters {
    stats: [Cell<Stats>; 6],
    operations: [Cell<u64>; 6],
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
impl Counters {
    pub fn finish(&self, total: Stats) -> BuilderAssemblyProfile {
        let mut metrics = [BuilderAssemblyMetric::default(); 8];
        let mut sum = Stats::default();
        let mut operations = 0;
        for (i, metric) in metrics[..6].iter_mut().enumerate() {
            let stats = self.stats[i].get();
            sum = add(sum, stats);
            operations += self.operations[i].get();
            *metric = BuilderAssemblyMetric::from_stats(stats, self.operations[i].get());
        }
        metrics[6] = BuilderAssemblyMetric::from_stats(total - sum, 0);
        metrics[7] = BuilderAssemblyMetric::from_stats(total, operations);
        BuilderAssemblyProfile { metrics }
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
            .expect("bounded builder operations"),
    );
    value
}
