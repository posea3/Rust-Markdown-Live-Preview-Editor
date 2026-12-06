//! Ordinary full-parse batches. Cargo must prove every relevant feature is off.
use mdedit_core::Document;
use mdedit_markdown::{MarkdownDialect, MarkdownParser, PulldownCmarkParser};
use std::{
    error::Error,
    fmt::{self, Write as _},
    hint::black_box,
    io::{self, Write},
    time::Instant,
};
#[path = "support/phase8_fixture.rs"]
mod phase8_fixture;
struct Digest(u64);
impl fmt::Write for Digest {
    fn write_str(&mut self, text: &str) -> fmt::Result {
        for byte in text.bytes() {
            self.0 = (self.0 ^ u64::from(byte)).wrapping_mul(0x100000001b3);
        }
        Ok(())
    }
}
fn ack(expected: &str) -> Result<(), Box<dyn Error>> {
    let mut line = String::new();
    io::stdin().read_line(&mut line)?;
    if line.trim_end_matches(['\r', '\n']) != expected {
        return Err("ordinary parse ACK differs".into());
    }
    Ok(())
}
fn main() -> Result<(), Box<dyn Error>> {
    let args: Vec<_> = std::env::args().skip(1).collect();
    if args.len() != 4
        || args[1] != "parse"
        || !matches!(args[2].as_str(), "baseline" | "optimized")
    {
        return Err("ordinary parse identity differs".into());
    }
    let fixture = phase8_fixture::Fixture::from_name(&args[0]).ok_or("unknown fixture")?;
    let iterations: u32 = args[3].parse()?;
    if !(1..=64).contains(&iterations) {
        return Err("ordinary parse batch bound differs".into());
    }
    let run = std::env::var("MDEDIT_COPY_RUN_ID")?;
    if run.len() != 32
        || !run
            .bytes()
            .all(|b| b.is_ascii_digit() || (b'a'..=b'f').contains(&b))
    {
        return Err("ordinary parse run differs".into());
    }
    let source = fixture.source();
    let document = Document::new(&source)?;
    let snapshot = document.snapshot();
    let dialect = MarkdownDialect::obsidian();
    let work = || drop(black_box(PulldownCmarkParser.parse(&snapshot, &dialect)));
    work();
    let mut source_digest = Digest(0xcbf29ce484222325);
    source_digest.write_str(&source)?;
    println!(
        "COPY,1,{run},{},{},parse,{},{iterations},1,{},{},0,0",
        std::process::id(),
        fixture.name(),
        args[2],
        source.len(),
        source_digest.0
    );
    println!("READY,1,{run}");
    io::stdout().flush()?;
    ack(&format!("GO,1,{run}"))?;
    let start = Instant::now();
    for _ in 0..iterations {
        work();
    }
    let wall = start.elapsed().as_nanos();
    println!(
        "END,1,{run},{iterations},{wall},0,0,0,0,0,0,{}",
        source_digest.0
    );
    io::stdout().flush()?;
    ack(&format!("PROOF,1,{run}"))?;
    let syntax = PulldownCmarkParser.parse(&snapshot, &dialect);
    let mut syntax_digest = Digest(0xcbf29ce484222325);
    write!(syntax_digest, "{syntax:?}")?;
    println!(
        "PROOF,1,{run},{},{},{}",
        source_digest.0,
        syntax_digest.0,
        source.len()
    );
    println!("DONE,1,{run}");
    Ok(())
}
