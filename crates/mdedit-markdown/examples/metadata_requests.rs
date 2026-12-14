//! Four independent serial allocator scopes; CPU acceptance uses another build.
use mdedit_markdown::profile_metadata_inputs;
use stats_alloc::{INSTRUMENTED_SYSTEM, Region, StatsAlloc};
use std::{
    alloc::System,
    error::Error,
    hint::black_box,
    io::{self, Write},
    time::Instant,
};
#[path = "support/phase8_fixture.rs"]
mod fixture;
#[path = "support/metadata_kernel.rs"]
mod kernel;
use kernel::{Route, Work};
#[global_allocator]
static GLOBAL: &StatsAlloc<System> = &INSTRUMENTED_SYSTEM;

fn main() -> Result<(), Box<dyn Error>> {
    let args: Vec<_> = std::env::args().skip(1).collect();
    let name = kernel::request_arguments(&args)?;
    let run = kernel::wire::run_id()?;
    let fixture = fixture::Fixture::from_name(name).ok_or("fixture differs")?;
    let source = fixture.source();
    let name = fixture.name();
    let inputs = profile_metadata_inputs(&source);
    let proof = kernel::SourceProof::new(&source, &inputs)?;
    let routes = [Route::Assemble, Route::Transfer, Route::Clone, Route::Drop];
    let mut work: Vec<_> = routes
        .into_iter()
        .map(|route| Work::new(&inputs, 1, route))
        .collect::<Result<_, _>>()?;
    let mut metrics = Vec::with_capacity(4);
    println!(
        "{}",
        proof.header(
            "METAREQUESTS",
            &run,
            name,
            "all",
            1,
            (proof.shape.count, proof.shape.fingerprint)
        )
    );
    println!("READY,1,{run}");
    io::stdout().flush()?;
    kernel::wire::ack(&format!("GO,1,{run}"))?;
    let start = Instant::now();
    for item in &mut work {
        let region = Region::new(GLOBAL);
        let count = black_box(item.perform());
        let stats = region.change();
        metrics.push((count, stats));
    }
    let wall = start.elapsed().as_nanos();
    println!(
        "END,1,{run},1,{wall},{},{}",
        proof.shape.count, proof.shape.fingerprint
    );
    io::stdout().flush()?;
    kernel::wire::ack(&format!("PROOF,1,{run}"))?;
    for ((route, item), (count, s)) in routes.into_iter().zip(&work).zip(metrics) {
        if count != proof.shape.count {
            return Err("metadata scope count differs".into());
        }
        item.check()?;
        let state = item.state();
        println!(
            "SCOPE,1,{run},{},{count},{},{},{},{},{},{},{},{},{},{}",
            route.name(),
            s.allocations,
            s.deallocations,
            s.reallocations,
            s.bytes_allocated,
            s.bytes_deallocated,
            s.bytes_reallocated,
            state[0],
            state[1],
            state[2],
            state[3]
        );
    }
    println!(
        "PROOF,1,{run},{},{},{},{},{}",
        proof.source, proof.tree, proof.shape.fingerprint, proof.shape.count, proof.bytes
    );
    println!("DONE,1,{run}");
    drop(work);
    Ok(())
}
