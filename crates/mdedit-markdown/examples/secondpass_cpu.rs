//! Feature-free CPU kernels. Events CPU includes construction and parser drop;
//! the events native tag excludes both, but includes event-object drops/counting.
use mdedit_core::{Document, DocumentSnapshot};
use mdedit_markdown::{MarkdownDialect, MarkdownParser, PulldownCmarkParser};
use pulldown_cmark::{OffsetIter, Parser};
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

#[inline(never)]
fn mdedit_stack_parse_work(snapshot: &DocumentSnapshot, n: u32) -> u64 {
    for _ in 0..n {
        drop(black_box(
            PulldownCmarkParser.parse(snapshot, &MarkdownDialect::obsidian()),
        ));
    }
    u64::from(n)
}
#[inline(never)]
fn mdedit_stack_constructor_work(source: &str, n: u32) -> u64 {
    for _ in 0..n {
        drop(black_box(Parser::new_ext(
            black_box(source),
            kernel::options(),
        )));
    }
    u64::from(n)
}
#[inline(never)]
fn mdedit_stack_events_work(events: &mut OffsetIter<'_>) -> u64 {
    let mut count = 0;
    for event in events.by_ref() {
        drop(black_box(event));
        count += 1;
    }
    count
}
fn work(route: &str, source: &str, snapshot: &DocumentSnapshot, n: u32) -> u64 {
    match route {
        "parse" => mdedit_stack_parse_work(snapshot, n),
        "constructor" => mdedit_stack_constructor_work(source, n),
        "events" => {
            let mut count = 0;
            for _ in 0..n {
                let mut events =
                    Parser::new_ext(black_box(source), kernel::options()).into_offset_iter();
                count += mdedit_stack_events_work(&mut events);
                drop(events);
            }
            count
        }
        _ => unreachable!("route validated"),
    }
}
fn main() -> Result<(), Box<dyn Error>> {
    let args: Vec<_> = std::env::args().skip(1).collect();
    if args.len() != 4 {
        return Err("fixture route policy iterations required".into());
    }
    let fixture = phase8_fixture::Fixture::from_name(&args[0]).ok_or("unknown fixture")?;
    let route = &args[1];
    let policy = &args[2];
    let n: u32 = args[3].parse()?;
    if !matches!(route.as_str(), "parse" | "constructor" | "events")
        || policy != "optimized"
        || !(1..=64).contains(&n)
    {
        return Err("second-pass batch differs".into());
    }
    let run = kernel::run_id()?;
    let source = fixture.source();
    let document = Document::new(&source)?;
    let snapshot = document.snapshot();
    black_box(work(route, &source, &snapshot, 1));
    let mut sd = kernel::Digest::new();
    sd.write_str(&source)?;
    println!(
        "PAYLOAD,1,{run},{},{},{route},{policy},{n},1,{},{},0,0",
        std::process::id(),
        fixture.name(),
        source.len(),
        sd.0
    );
    println!("READY,1,{run}");
    io::stdout().flush()?;
    kernel::ack(&format!("GO,1,{run}"))?;
    let start = Instant::now();
    let worked = black_box(work(route, &source, &snapshot, n));
    let wall = start.elapsed().as_nanos();
    println!("END,1,{run},{n},{wall},0,0,0,0,0,0,{}", sd.0);
    io::stdout().flush()?;
    kernel::ack(&format!("PROOF,1,{run}"))?;
    let proof = kernel::event_proof(&source);
    eprintln!(
        "EVENTS,1,{run},{},{},{},{},{worked}",
        proof.options, proof.events, proof.ends, proof.digest
    );
    let syntax = PulldownCmarkParser.parse(&snapshot, &MarkdownDialect::obsidian());
    let mut digest = kernel::Digest::new();
    write!(digest, "{:?}", syntax.root())?;
    println!("PROOF,1,{run},{},{},{}", sd.0, digest.0, source.len());
    println!("DONE,1,{run}");
    Ok(())
}
