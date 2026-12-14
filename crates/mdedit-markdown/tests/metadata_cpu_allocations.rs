#![cfg(feature = "metadata-profiling")]
#[path = "../examples/support/metadata_kernel.rs"]
mod kernel;
use kernel::{Route, Work};
use mdedit_markdown::profile_metadata_inputs;
use stats_alloc::{INSTRUMENTED_SYSTEM, Region, StatsAlloc};
use std::alloc::System;

#[global_allocator]
static GLOBAL: &StatsAlloc<System> = &INSTRUMENTED_SYSTEM;

#[test]
fn transfer_has_no_requests_clone_owns_strings_and_drop_releases_payload_not_outer_capacity() {
    // Two independently owned, nonempty footnote labels and two outer boxes.
    let inputs = profile_metadata_inputs("[^a]\n\n[^a]: x\n");
    assert_eq!(inputs.len(), 2);
    for route in [Route::Assemble, Route::Transfer, Route::Clone, Route::Drop] {
        let mut work = Work::new(&inputs, 3, route).unwrap();
        let before = work.state();
        let region = Region::new(GLOBAL);
        let count = work.perform();
        let change = region.change();
        assert_eq!(count, 6);
        assert_eq!(change.reallocations, 0, "{route:?}");
        match route {
            Route::Transfer => {
                assert_eq!(change.allocations, 0);
                assert_eq!(change.deallocations, 0);
                assert_eq!(change.bytes_allocated, 0);
                assert_eq!(change.bytes_deallocated, 0);
            }
            Route::Clone => {
                assert_eq!(change.allocations, 6);
                assert_eq!(change.deallocations, 0);
                assert_eq!(change.bytes_allocated, 6);
            }
            Route::Drop => {
                assert_eq!(change.allocations, 0);
                assert_eq!(change.deallocations, 12);
                assert_eq!(
                    change.bytes_deallocated,
                    6 * std::mem::size_of::<mdedit_markdown::SyntaxMetadata>() + 6
                );
            }
            Route::Assemble => {
                assert!(change.allocations >= 6);
                assert!(
                    change.bytes_allocated
                        >= 6 * std::mem::size_of::<mdedit_markdown::SyntaxMetadata>()
                );
            }
        }
        let after = work.state();
        assert_eq!(
            before[2..],
            after[2..],
            "{route:?}: retained outer capacities"
        );
        work.check().unwrap();
    }
}
