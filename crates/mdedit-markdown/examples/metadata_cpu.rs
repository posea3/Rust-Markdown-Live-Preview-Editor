//! Production metadata assembly and separate owned value transfer/clone/drop CPU.
use mdedit_markdown::profile_metadata_inputs;
use std::{
    error::Error,
    hint::black_box,
    io::{self, Write},
    time::Instant,
};
#[path = "support/phase8_fixture.rs"]
mod fixture;
#[path = "support/metadata_kernel.rs"]
mod kernel;
use kernel::Work;

fn main() -> Result<(), Box<dyn Error>> {
    let args: Vec<_> = std::env::args().skip(1).collect();
    let (name, route, repeat) = kernel::cpu_arguments(&args)?;
    let run = kernel::wire::run_id()?;
    let fixture = fixture::Fixture::from_name(name).ok_or("fixture differs")?;
    let source = fixture.source();
    let name = fixture.name();
    let inputs = profile_metadata_inputs(&source);
    let proof = kernel::SourceProof::new(&source, &inputs)?;
    if proof.shape.count == 0 {
        return Err("metadata CPU requires nonzero work".into());
    }
    let mut warm = Work::new(&inputs, 1, route)?;
    black_box(warm.perform());
    warm.check()?;
    drop(warm);
    let mut work = Work::new(&inputs, repeat, route)?;
    let (count, fingerprint) = work.expected();
    let state = work.state();
    println!(
        "{},{},{}",
        proof.header(
            "METACPU",
            &run,
            name,
            route.name(),
            repeat,
            (count, fingerprint)
        ),
        state[2],
        state[3]
    );
    println!("READY,1,{run}");
    io::stdout().flush()?;
    kernel::wire::ack(&format!("GO,1,{run}"))?;
    let start = Instant::now();
    let actual = black_box(work.perform());
    let wall = start.elapsed().as_nanos();
    let state = work.state();
    println!(
        "END,1,{run},{repeat},{wall},{actual},{},{},{},{}",
        state[0], state[1], state[2], state[3]
    );
    io::stdout().flush()?;
    kernel::wire::ack(&format!("PROOF,1,{run}"))?;
    if actual != count {
        return Err("metadata operation count differs".into());
    }
    work.check()?;
    println!(
        "PROOF,1,{run},{},{},{fingerprint},{count},{}",
        proof.source, proof.tree, proof.bytes
    );
    println!("DONE,1,{run}");
    drop(work);
    Ok(())
}
