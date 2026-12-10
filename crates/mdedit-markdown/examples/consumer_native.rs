//! Bounded prepared batches for native production build / unique AST drop stacks.
use mdedit_core::{Document, Revision};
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

type Events<'a> = Vec<(Event<'a>, Range<usize>)>;
fn batch_size(fixture: &str, route: &str) -> Option<usize> {
    match (fixture, route) {
        ("mixed-1mb", "build") => Some(16),
        ("mixed-1mb", "drop") => Some(64),
        ("mixed-10mb", "build") => Some(1),
        ("mixed-10mb", "drop") => Some(4),
        _ => None,
    }
}
#[inline(never)]
fn mdedit_stack_build_work<'a>(
    revision: Revision,
    source: &'a str,
    inputs: &mut [Events<'a>],
    sink: &mut Vec<SyntaxSnapshot>,
) -> usize {
    let mut count = 0;
    for input in inputs {
        sink.push(black_box(build_prepared(
            revision,
            black_box(source),
            input.drain(..),
        )));
        count += 1;
    }
    count
}
#[inline(never)]
fn mdedit_stack_drop_work(sink: &mut Vec<SyntaxSnapshot>) -> usize {
    let mut count = 0;
    for tree in sink.drain(..) {
        drop(black_box(tree));
        count += 1;
    }
    count
}
fn digest(syntax: &SyntaxSnapshot) -> u64 {
    let mut d = kernel::Digest::new();
    write!(d, "{:?}", syntax.root()).expect("infallible digest");
    d.0
}
fn main() -> Result<(), Box<dyn Error>> {
    let args: Vec<_> = std::env::args().skip(1).collect();
    if args.len() != 4 || args[2] != "optimized" {
        return Err("fixture build|drop optimized batch required".into());
    }
    let n: usize = args[3].parse()?;
    if batch_size(&args[0], &args[1]) != Some(n) {
        return Err("native prepared batch differs".into());
    }
    let f = phase8_fixture::Fixture::from_name(&args[0]).ok_or("fixture differs")?;
    let route = &args[1];
    let run = kernel::run_id()?;
    let source = f.source();
    let document = Document::new(&source)?;
    let snapshot = document.snapshot();
    let proof = kernel::event_proof(&source);
    let expected = digest(&PulldownCmarkParser.parse(&snapshot, &MarkdownDialect::obsidian()));
    let mut sd = kernel::Digest::new();
    sd.write_str(&source)?;
    // One complete warmup. Proof/default parse and all preparation are untagged.
    drop(black_box(build_prepared(
        snapshot.revision(),
        &source,
        Parser::new_ext(&source, kernel::options()).into_offset_iter(),
    )));
    let mut inputs = Vec::with_capacity(if route == "build" { n } else { 0 });
    let mut trees = Vec::with_capacity(n);
    for _ in 0..n {
        let events: Events<'_> = Parser::new_ext(&source, kernel::options())
            .into_offset_iter()
            .collect();
        if events.len() as u64 != proof.events {
            return Err("prepared event count differs".into());
        }
        if route == "build" {
            inputs.push(events);
        } else {
            let tree = build_prepared(snapshot.revision(), &source, events);
            if digest(&tree) != expected {
                return Err("prepared tree differs".into());
            }
            trees.push(tree);
        }
    }
    println!(
        "NATIVE,1,{run},{},{},{route},{n},{},{},{},{},{},{},{expected}",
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
    let worked = if route == "build" {
        mdedit_stack_build_work(snapshot.revision(), &source, &mut inputs, &mut trees)
    } else {
        mdedit_stack_drop_work(&mut trees)
    };
    let wall = start.elapsed().as_nanos();
    println!("END,1,{run},{worked},{wall},{expected}");
    io::stdout().flush()?;
    kernel::ack(&format!("PROOF,1,{run}"))?;
    if worked != n || trees.len() != if route == "build" { n } else { 0 } {
        return Err("native consumed work differs".into());
    }
    for tree in &trees {
        if digest(tree) != expected {
            return Err("native built tree differs".into());
        }
    }
    println!("PROOF,1,{run},{},{expected},{},{n}", sd.0, source.len());
    println!("DONE,1,{run}");
    // Batch vector storage and build-result destruction are outside both tags.
    drop(inputs);
    drop(trees);
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use mdedit_core::Document;
    use mdedit_markdown::{MarkdownDialect, MarkdownParser, PulldownCmarkParser};
    use pulldown_cmark::{Options, Parser};
    #[test]
    fn bounded_batches_retain_all_owned_trees_then_drop_every_last_owner() {
        assert_eq!(batch_size("mixed-1mb", "build"), Some(16));
        assert_eq!(batch_size("mixed-1mb", "drop"), Some(64));
        assert_eq!(batch_size("mixed-10mb", "build"), Some(1));
        assert_eq!(batch_size("mixed-10mb", "drop"), Some(4));
        assert_eq!(batch_size("mixed-10kb", "build"), None);
        let source = "# 한🙂\n\n[a](note) `owned` **value**\n";
        let doc = Document::new(source).unwrap();
        let snap = doc.snapshot();
        let mut inputs: Vec<Vec<_>> = (0..2)
            .map(|_| {
                Parser::new_ext(source, Options::from_bits(36254).unwrap())
                    .into_offset_iter()
                    .collect()
            })
            .collect();
        let mut sink = Vec::with_capacity(2);
        assert_eq!(
            mdedit_stack_build_work(snap.revision(), source, &mut inputs, &mut sink),
            2
        );
        assert_eq!(sink.len(), 2);
        for tree in &sink {
            assert_eq!(
                *tree,
                PulldownCmarkParser.parse(&snap, &MarkdownDialect::obsidian())
            );
        }
        assert!(inputs.iter().all(Vec::is_empty));
        assert_eq!(mdedit_stack_drop_work(&mut sink), 2);
        assert!(sink.is_empty());
    }
}
