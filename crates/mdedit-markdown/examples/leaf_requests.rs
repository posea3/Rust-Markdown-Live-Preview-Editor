//! Single-build allocator scopes; preparation/proofs/destruction are uncounted.
use mdedit_core::Document;
use mdedit_markdown::{
    ChildPayloadProfile, MarkdownDialect, MarkdownParser, ParseStatus, PulldownCmarkParser,
    SyntaxSnapshot, profile_prepared_child_payload,
};
use pulldown_cmark::Parser;
use stats_alloc::{INSTRUMENTED_SYSTEM, StatsAlloc};
use std::{
    alloc::System,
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
#[global_allocator]
static COUNTER: &StatsAlloc<System> = &INSTRUMENTED_SYSTEM;
fn digest(tree: &SyntaxSnapshot) -> u64 {
    let mut d = kernel::Digest::new();
    write!(d, "{:?}", tree.root()).expect("infallible digest");
    d.0
}
fn main() -> Result<(), Box<dyn Error>> {
    let args: Vec<_> = std::env::args().skip(1).collect();
    if args.len() != 4 || args[1..] != ["assembly", "optimized", "1"] {
        return Err("fixture assembly optimized 1 required".into());
    }
    let f = phase8_fixture::Fixture::from_name(&args[0]).ok_or("fixture differs")?;
    let run = kernel::run_id()?;
    let source = f.source();
    let document = Document::new(&source)?;
    let snapshot = document.snapshot();
    let expected = digest(&PulldownCmarkParser.parse(&snapshot, &MarkdownDialect::obsidian()));
    let proof = kernel::event_proof(&source);
    let mut sd = kernel::Digest::new();
    sd.write_str(&source)?;
    let mut warm: Vec<_> = Parser::new_ext(&source, kernel::options())
        .into_offset_iter()
        .collect();
    drop(black_box(profile_prepared_child_payload(
        snapshot.revision(),
        &source,
        warm.drain(..),
    )));
    drop(warm);
    let mut input: Vec<_> = Parser::new_ext(&source, kernel::options())
        .into_offset_iter()
        .collect();
    if input.len() as u64 != proof.events {
        return Err("prepared event count differs".into());
    }
    println!(
        "CHILD,1,{run},{},{},assembly,optimized,1,1,{},{},{},{},{},{},{expected}",
        std::process::id(),
        f.name(),
        source.len(),
        sd.0,
        proof.options,
        proof.events,
        proof.ends,
        proof.digest
    );
    println!("READY,1,{run}");
    io::stdout().flush()?;
    kernel::ack(&format!("GO,1,{run}"))?;
    let start = Instant::now();
    let (tree, profile) = black_box(profile_prepared_child_payload(
        snapshot.revision(),
        black_box(&source),
        input.drain(..),
    ));
    let wall = start.elapsed().as_nanos();
    println!("END,1,{run},1,{wall},{expected}");
    io::stdout().flush()?;
    kernel::ack(&format!("PROOF,1,{run}"))?;
    if !input.is_empty() || tree.status() != ParseStatus::Parsed || digest(&tree) != expected {
        return Err("builder result/ownership proof differs".into());
    }
    for (name, r) in ChildPayloadProfile::NAMES.into_iter().zip(profile.metrics) {
        println!(
            "SCOPE,1,{run},{name},{},{},{},{},{},{},{}",
            r.operations,
            r.allocations,
            r.deallocations,
            r.reallocations,
            r.bytes_allocated,
            r.bytes_deallocated,
            r.bytes_reallocated
        );
    }
    println!("PROOF,1,{run},{},{expected},{},1", sd.0, source.len());
    println!("DONE,1,{run}");
    drop(tree);
    drop(input);
    Ok(())
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn prepared_profile_keeps_owned_metadata_after_input_and_source_drop() {
        let source = "# 한🙂\n\n[label](note \"owned title\") `owned code`\n".to_owned();
        let doc = Document::new(&source).unwrap();
        let mut events: Vec<_> = Parser::new_ext(&source, kernel::options())
            .into_offset_iter()
            .collect();
        let expected = PulldownCmarkParser.parse(&doc.snapshot(), &MarkdownDialect::obsidian());
        let (tree, profile) =
            profile_prepared_child_payload(doc.revision(), &source, events.drain(..));
        assert!(events.is_empty());
        assert!(profile.metrics[1].allocations > 0);
        assert!(profile.metrics[12].allocations > 0);
        drop(events);
        drop(doc);
        drop(source);
        assert_eq!(tree, expected);
    }
}
