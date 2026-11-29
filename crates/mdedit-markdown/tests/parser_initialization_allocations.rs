#![cfg(feature = "parse-allocation-profiling")]
use pulldown_cmark::{Options, Parser};
use stats_alloc::{INSTRUMENTED_SYSTEM, StatsAlloc};
use std::{alloc::System, hint::black_box};

#[path = "../examples/support/phase8_fixture.rs"]
mod fixture;

#[global_allocator]
static COUNTER: &StatsAlloc<System> = &INSTRUMENTED_SYSTEM;

fn requests(source: &str, options: Options) -> usize {
    let before = COUNTER.stats();
    let parser = Parser::new_ext(source, options);
    black_box(&parser);
    let work = COUNTER.stats() - before;
    assert_eq!(parser.mdedit_init_allocations().total, work);
    work.bytes_allocated
}

#[test]
fn sparse_and_mixed_constructors_keep_requested_storage_within_measured_budgets() {
    // Separate process; one test owns these process-global counter intervals.
    let _ = Parser::new(""); // initialize optional legacy diagnostic output outside the bound
    for bytes in [0, 1, 4095, 4096, 4097, 8191, 8192, 8193, 1_000_000] {
        let source = "a".repeat(bytes);
        let work = requests(&source, Options::all());
        // Legacy timers add Arc/logging allocations and are a different mode.
        let budget = if cfg!(feature = "parser-internals-profiling") {
            32768
        } else {
            8192
        };
        assert!(
            work <= budget,
            "{bytes} plain bytes requested {work}; budget {budget}"
        );
    }
    let fixture = fixture::Fixture::from_name("mixed-10mb").unwrap();
    assert_eq!(fixture.name(), "mixed-10mb");
    let source = fixture.source();
    let options = Options::from_bits_retain(0x0000_8d9e);
    let work = requests(&source, options);
    assert!(
        work <= 215_000_000,
        "mixed10MB constructor requested {work}; budget215000000"
    );
}
