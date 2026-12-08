//! Symbol-only tagged native samples; ordinary latency uses owned_payload_profile.
use mdedit_core::{Document, DocumentSnapshot};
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
    fn write_str(&mut self, value: &str) -> fmt::Result {
        for byte in value.bytes() {
            self.0 = (self.0 ^ u64::from(byte)).wrapping_mul(0x100000001b3);
        }
        Ok(())
    }
}
fn ack(expected: &str) -> Result<(), Box<dyn Error>> {
    let mut line = String::new();
    io::stdin().read_line(&mut line)?;
    if line.trim_end_matches(['\r', '\n']) != expected {
        return Err("stack ACK differs".into());
    }
    Ok(())
}
#[inline(never)]
fn mdedit_stack_parse_work(snapshot: &DocumentSnapshot, dialect: MarkdownDialect, n: u32) {
    for _ in 0..n {
        drop(black_box(PulldownCmarkParser.parse(snapshot, &dialect)));
    }
}
#[inline(never)]
fn mdedit_stack_constructor_work(
    source: &str,
    dialect: MarkdownDialect,
    n: u32,
) -> Result<(), Box<dyn Error>> {
    #[cfg(feature = "constructor-profiling")]
    {
        for _ in 0..n {
            mdedit_markdown::copy_profile::constructor(black_box(source), dialect);
        }
        Ok(())
    }
    #[cfg(not(feature = "constructor-profiling"))]
    {
        let _ = (source, dialect, n);
        Err("constructor feature absent".into())
    }
}
fn main() -> Result<(), Box<dyn Error>> {
    let args: Vec<_> = std::env::args().skip(1).collect();
    if args.len() != 4 {
        return Err("fixture route policy iterations required".into());
    }
    let fixture = phase8_fixture::Fixture::from_name(&args[0]).ok_or("unknown fixture")?;
    let (route, policy) = (&args[1], &args[2]);
    let n: u32 = args[3].parse()?;
    if !matches!(route.as_str(), "parse" | "constructor")
        || !matches!(policy.as_str(), "baseline" | "optimized")
        || !(1..=64).contains(&n)
        || (route == "constructor" && !cfg!(feature = "constructor-profiling"))
    {
        return Err("stack batch differs".into());
    }
    let run = std::env::var("MDEDIT_COPY_RUN_ID")?;
    if run.len() != 32
        || !run
            .bytes()
            .all(|b| b.is_ascii_digit() || (b'a'..=b'f').contains(&b))
    {
        return Err("stack run differs".into());
    }
    let source = fixture.source();
    let document = Document::new(&source)?;
    let snapshot = document.snapshot();
    let dialect = MarkdownDialect::obsidian();
    if route == "parse" {
        mdedit_stack_parse_work(&snapshot, dialect, 1);
    } else {
        mdedit_stack_constructor_work(&source, dialect, 1)?;
    }
    let mut sd = Digest(0xcbf29ce484222325);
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
    ack(&format!("GO,1,{run}"))?;
    let start = Instant::now();
    if route == "parse" {
        mdedit_stack_parse_work(&snapshot, dialect, n);
    } else {
        mdedit_stack_constructor_work(&source, dialect, n)?;
    }
    let wall = start.elapsed().as_nanos();
    println!("END,1,{run},{n},{wall},0,0,0,0,0,0,{}", sd.0);
    io::stdout().flush()?;
    ack(&format!("PROOF,1,{run}"))?;
    let syntax = PulldownCmarkParser.parse(&snapshot, &dialect);
    let mut digest = Digest(0xcbf29ce484222325);
    write!(digest, "{:?}", syntax.root())?;
    println!("PROOF,1,{run},{},{},{}", sd.0, digest.0, source.len());
    println!("DONE,1,{run}");
    Ok(())
}
