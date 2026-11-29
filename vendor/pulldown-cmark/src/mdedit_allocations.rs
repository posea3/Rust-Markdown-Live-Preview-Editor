//! Optional constructor request attribution. The consumer installs stats_alloc.
//! Snapshots perturb execution and count process-global System requests.
use stats_alloc::{Stats, INSTRUMENTED_SYSTEM};

pub(crate) fn add(a: Stats, b: Stats) -> Stats {
    Stats {
        allocations: a.allocations + b.allocations,
        deallocations: a.deallocations + b.deallocations,
        reallocations: a.reallocations + b.reallocations,
        bytes_allocated: a.bytes_allocated + b.bytes_allocated,
        bytes_deallocated: a.bytes_deallocated + b.bytes_deallocated,
        bytes_reallocated: a.bytes_reallocated + b.bytes_reallocated,
    }
}

/// Measure only operations that can allocate. No bookkeeping allocation occurs.
pub(crate) fn push<T>(values: &mut Vec<T>, value: T, counts: &mut Stats) {
    if values.len() == values.capacity() {
        let before = INSTRUMENTED_SYSTEM.stats();
        values.push(value);
        *counts = add(*counts, INSTRUMENTED_SYSTEM.stats() - before);
    } else {
        values.push(value);
    }
}

/// Frozen, exclusive constructor allocation request counters and capacities.
///
/// The four categories sum to `total` in each Stats field. These are requests,
/// not exact live heap, copied bytes, or allocator bucket sizes. Other threads
/// may affect process-global snapshots. Event iteration is outside this scope.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct InitAllocationProfile {
    pub tree_nodes: Stats,
    pub tree_spine: Stats,
    pub storage_vectors: Stats,
    pub other: Stats,
    pub total: Stats,
    pub source_bytes: usize,
    pub node_bytes: usize,
    /// Includes the dummy root at index zero.
    pub nodes: usize,
    pub node_capacity: usize,
    pub spine_capacity: usize,
    pub link_capacity: usize,
    pub cow_capacity: usize,
    pub alignment_capacity: usize,
    pub heading_capacity: usize,
}
