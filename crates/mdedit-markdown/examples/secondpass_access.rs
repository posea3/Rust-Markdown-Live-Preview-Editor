//! Counter-perturbed diagnostic only; never an ordinary CPU producer.
use mdedit_core::Document;
use mdedit_markdown::{MarkdownDialect, MarkdownParser, PulldownCmarkParser};
use pulldown_cmark::Parser;
use std::{
    error::Error,
    fmt::Write as _,
    hint::black_box,
    io::{self, Write},
    time::Instant,
};
#[path = "support/secondpass_kernel.rs"]
mod kernel;
#[path = "support/phase8_fixture.rs"]
mod phase8_fixture;

fn main() -> Result<(), Box<dyn Error>> {
    let args: Vec<_> = std::env::args().skip(1).collect();
    if args.len() != 4 || args[1] != "events" || args[2] != "optimized" || args[3] != "1" {
        return Err("access diagnostic requires fixture events optimized1".into());
    }
    let fixture = phase8_fixture::Fixture::from_name(&args[0]).ok_or("unknown fixture")?;
    let run = kernel::run_id()?;
    let source = fixture.source();
    let document = Document::new(&source)?;
    let snapshot = document.snapshot();
    drop(
        Parser::new_ext(&source, kernel::options())
            .into_offset_iter()
            .last(),
    );
    let mut sd = kernel::Digest::new();
    sd.write_str(&source)?;
    println!(
        "PAYLOAD,1,{run},{},{},events,optimized,1,1,{},{},0,0",
        std::process::id(),
        fixture.name(),
        source.len(),
        sd.0
    );
    println!("READY,1,{run}");
    io::stdout().flush()?;
    kernel::ack(&format!("GO,1,{run}"))?;
    let start = Instant::now();
    let parser = Parser::new_ext(black_box(&source), kernel::options());
    let initial = parser.mdedit_node_access_profile();
    let mut events = parser.into_offset_iter();
    let mut count = 0_u64;
    for event in events.by_ref() {
        drop(black_box(event));
        count += 1;
    }
    let final_counts = events.mdedit_node_access_profile();
    drop(events);
    let wall = start.elapsed().as_nanos();
    println!("END,1,{run},1,{wall},0,0,0,0,0,0,{}", sd.0);
    io::stdout().flush()?;
    kernel::ack(&format!("PROOF,1,{run}"))?;
    if initial.overflowed || final_counts.overflowed {
        return Err("node access counter overflow".into());
    }
    eprintln!(
        "ACCESS,1,{run},{},{},{},{},{count},0",
        initial.shared, initial.mutable, final_counts.shared, final_counts.mutable
    );
    let proof = kernel::event_proof(&source);
    eprintln!(
        "EVENTS,1,{run},{},{},{},{},{count}",
        proof.options, proof.events, proof.ends, proof.digest
    );
    let syntax = PulldownCmarkParser.parse(&snapshot, &MarkdownDialect::obsidian());
    let mut digest = kernel::Digest::new();
    write!(digest, "{:?}", syntax.root())?;
    println!("PROOF,1,{run},{},{},{}", sd.0, digest.0, source.len());
    println!("DONE,1,{run}");
    Ok(())
}
