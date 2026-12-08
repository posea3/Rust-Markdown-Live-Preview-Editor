//! Prepared-input consumer/build and last-owner AST destruction. No counters.
use mdedit_core::Document;
use mdedit_markdown::{
    MarkdownDialect, MarkdownParser, PulldownCmarkParser, SyntaxSnapshot, build_prepared,
};
use pulldown_cmark::{Event, Parser};
use std::{
    error::Error,
    fmt::Write as _,
    hint::black_box,
    io::{self, Write},
    ops::Range,
    time::Instant,
};
#[path = "support/secondpass_kernel.rs"]
mod kernel;
#[path = "support/phase8_fixture.rs"]
mod phase8_fixture;

#[inline(never)]
fn mdedit_consumer_build_work<'a>(
    revision: mdedit_core::Revision,
    source: &'a str,
    events: impl Iterator<Item = (Event<'a>, Range<usize>)>,
) -> SyntaxSnapshot {
    black_box(build_prepared(revision, black_box(source), events))
}
#[inline(never)]
fn mdedit_consumer_drop_work(syntax: SyntaxSnapshot) {
    drop(black_box(syntax));
}
fn digest(syntax: &SyntaxSnapshot) -> u64 {
    let mut d = kernel::Digest::new();
    write!(d, "{:?}", syntax.root()).expect("infallible digest");
    d.0
}
fn main() -> Result<(), Box<dyn Error>> {
    let args: Vec<_> = std::env::args().skip(1).collect();
    if args.len() != 3 {
        return Err("fixture build|drop iterations required".into());
    }
    let f = phase8_fixture::Fixture::from_name(&args[0]).ok_or("fixture differs")?;
    let route = &args[1];
    let n: u32 = args[2].parse()?;
    if !matches!(route.as_str(), "build" | "drop") || !(1..=64).contains(&n) {
        return Err("consumer batch differs".into());
    }
    let run = kernel::run_id()?;
    let source = f.source();
    let document = Document::new(&source)?;
    let snapshot = document.snapshot();
    let proof = kernel::event_proof(&source);
    let expected = digest(&PulldownCmarkParser.parse(&snapshot, &MarkdownDialect::obsidian()));
    let mut sd = kernel::Digest::new();
    sd.write_str(&source)?;
    let warm = Parser::new_ext(&source, kernel::options()).into_offset_iter();
    mdedit_consumer_drop_work(mdedit_consumer_build_work(
        snapshot.revision(),
        &source,
        warm,
    ));
    println!(
        "CONSUMER,1,{run},{},{},{route},{n},{},{},{},{},{},{},{expected}",
        std::process::id(),
        f.name(),
        source.len(),
        sd.0,
        proof.options,
        proof.events,
        proof.ends,
        proof.digest
    );
    for i in 1..=n {
        // One prepared buffer at a time, never N copies of the 10MB event set.
        let mut events: Vec<_> = Parser::new_ext(&source, kernel::options())
            .into_offset_iter()
            .collect();
        if events.len() as u64 != proof.events {
            return Err("event count differs".into());
        }
        let prepared = if route == "drop" {
            Some(mdedit_consumer_build_work(
                snapshot.revision(),
                &source,
                events.drain(..),
            ))
        } else {
            None
        };
        let before = prepared.as_ref().map(digest);
        if before.is_some_and(|d| d != expected) {
            return Err("prepared tree differs".into());
        }
        println!("READY,1,{run},{i}");
        io::stdout().flush()?;
        kernel::ack(&format!("GO,1,{run},{i}"))?;
        let start = Instant::now();
        let result = if let Some(syntax) = prepared {
            mdedit_consumer_drop_work(syntax);
            None
        } else {
            Some(mdedit_consumer_build_work(
                snapshot.revision(),
                &source,
                events.drain(..),
            ))
        };
        let wall = start.elapsed().as_nanos();
        println!("END,1,{run},{i},{wall}");
        io::stdout().flush()?;
        kernel::ack(&format!("ACK,1,{run},{i}"))?;
        // Retain the build result through END/ACK, then prove and destroy it.
        let actual = result
            .as_ref()
            .map(digest)
            .or(before)
            .ok_or("missing proof")?;
        if actual != expected {
            return Err("built tree differs".into());
        }
        println!("PROOF,1,{run},{i},{actual}");
        drop(result);
        drop(events);
    }
    println!("DONE,1,{run}");
    Ok(())
}
