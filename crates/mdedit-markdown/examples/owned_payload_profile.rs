//! Coarse CPU/request kernels; feature identity is verified from Cargo artifacts.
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
#[cfg(feature = "request-profiling")]
#[global_allocator]
static ALLOCATOR: &stats_alloc::StatsAlloc<std::alloc::System> = &stats_alloc::INSTRUMENTED_SYSTEM;
struct Digest(u64);
impl fmt::Write for Digest {
    fn write_str(&mut self, text: &str) -> fmt::Result {
        for b in text.bytes() {
            self.0 = (self.0 ^ u64::from(b)).wrapping_mul(0x100000001b3);
        }
        Ok(())
    }
}
fn ack(expected: &str) -> Result<(), Box<dyn Error>> {
    let mut line = String::new();
    io::stdin().read_line(&mut line)?;
    if line != format!("{expected}\n") && line != format!("{expected}\r\n") {
        return Err("payload ACK differs".into());
    }
    Ok(())
}
fn constructor(source: &str, dialect: MarkdownDialect) -> Result<(), Box<dyn Error>> {
    #[cfg(any(feature = "constructor-profiling", feature = "copy-diagnostics"))]
    {
        mdedit_markdown::copy_profile::constructor(black_box(source), dialect);
        Ok(())
    }
    #[cfg(not(any(feature = "constructor-profiling", feature = "copy-diagnostics")))]
    {
        let _ = (source, dialect);
        Err("constructor feature absent".into())
    }
}
#[cfg(feature = "request-profiling")]
fn calibrate_allocator() -> Result<(), Box<dyn Error>> {
    let before = stats_alloc::INSTRUMENTED_SYSTEM.stats();
    let probe = black_box(vec![7_u8; 4096]);
    black_box(&probe);
    drop(probe);
    let delta = stats_alloc::INSTRUMENTED_SYSTEM.stats() - before;
    if delta.allocations < 1 || delta.deallocations < 1 || delta.bytes_allocated < 4096 {
        return Err("payload allocator calibration failed".into());
    }
    Ok(())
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
    if !matches!(route.as_str(), "parse" | "constructor" | "growth")
        || !matches!(policy.as_str(), "baseline" | "optimized")
        || !(1..=64).contains(&n)
        || (route == "growth" && (n != 1 || !cfg!(feature = "copy-diagnostics")))
        || (route == "constructor" && !cfg!(feature = "constructor-profiling"))
    {
        return Err("payload batch identity differs".into());
    }
    let run = std::env::var("MDEDIT_COPY_RUN_ID")?;
    if run.len() != 32
        || !run
            .bytes()
            .all(|b| b.is_ascii_digit() || (b'a'..=b'f').contains(&b))
    {
        return Err("payload run differs".into());
    }
    #[cfg(feature = "request-profiling")]
    calibrate_allocator()?;
    let source = fixture.source();
    let document = Document::new(&source)?;
    let snapshot = document.snapshot();
    let dialect = MarkdownDialect::obsidian();
    let warmups = u32::from(route != "growth");
    let work = || -> Result<(), Box<dyn Error>> {
        if route == "parse" {
            drop(black_box(PulldownCmarkParser.parse(&snapshot, &dialect)));
            Ok(())
        } else {
            constructor(&source, dialect)
        }
    };
    for _ in 0..warmups {
        work()?;
    }
    let mut sd = Digest(0xcbf29ce484222325);
    sd.write_str(&source)?;
    println!(
        "PAYLOAD,1,{run},{},{},{route},{policy},{n},{warmups},{},{},{},{}",
        std::process::id(),
        fixture.name(),
        source.len(),
        sd.0,
        u8::from(cfg!(feature = "request-profiling")),
        u8::from(route == "growth")
    );
    println!("READY,1,{run}");
    io::stdout().flush()?;
    ack(&format!("GO,1,{run}"))?;
    #[cfg(feature = "request-profiling")]
    let before = stats_alloc::INSTRUMENTED_SYSTEM.stats();
    let start = Instant::now();
    #[cfg(feature = "copy-diagnostics")]
    let mut growth = None;
    for _ in 0..n {
        #[cfg(feature = "copy-diagnostics")]
        if route == "growth" {
            growth = Some(black_box(mdedit_markdown::copy_profile::growth(
                &source, dialect,
            )));
            continue;
        }
        work()?;
    }
    let wall = start.elapsed().as_nanos();
    #[cfg(feature = "request-profiling")]
    let counts = {
        let s = stats_alloc::INSTRUMENTED_SYSTEM.stats() - before;
        format!(
            "{},{},{},{},{},{}",
            s.allocations,
            s.deallocations,
            s.reallocations,
            s.bytes_allocated,
            s.bytes_deallocated,
            s.bytes_reallocated
        )
    };
    #[cfg(not(feature = "request-profiling"))]
    let counts = "0,0,0,0,0,0";
    println!("END,1,{run},{n},{wall},{counts},{}", sd.0);
    io::stdout().flush()?;
    ack(&format!("PROOF,1,{run}"))?;
    #[cfg(feature = "copy-diagnostics")]
    if let Some(g) = growth {
        println!(
            "GROWTH,1,{run},{},{},{},{},{},{},{},{},{},{},{},{},{},{}",
            g.node_bytes,
            g.initial_capacity,
            g.final_capacity,
            g.nodes,
            g.growth_calls,
            g.address_changes,
            g.live_nodes_at_growth,
            g.relocated_live_bytes,
            g.requested_capacity_bytes,
            g.initial_wall_ns,
            g.growth_wall_ns,
            u8::from(g.overflowed),
            g.reserve_call_wall_ns,
            g.push_call_wall_ns
        );
    }
    let syntax = PulldownCmarkParser.parse(&snapshot, &dialect);
    #[cfg(feature = "payload-diagnostics")]
    {
        let c = mdedit_markdown::payload_profile::inspect(&syntax);
        println!(
            "CENSUS,1,{run},{},{},{},{},{},{},{},{},{},{},{}",
            c.nodes,
            c.metadata_boxes,
            c.metadata_bytes,
            size_of::<mdedit_markdown::SyntaxNode>(),
            size_of::<mdedit_markdown::SyntaxMetadata>(),
            c.max_depth,
            c.metadata_vector_bytes,
            c.private_text[0],
            c.private_text[1],
            c.private_text[2],
            c.private_text[3]
        );
        for (i, s) in c.strings.iter().enumerate() {
            println!(
                "STRING,1,{run},{i},{},{},{},{}",
                s.fields, s.nonempty, s.bytes, s.capacity
            )
        }
        for (i, s) in c.children.iter().enumerate() {
            println!(
                "CHILD,1,{run},{i},{},{},{},{},{}",
                s.nodes, s.elements, s.slots, s.single, s.wide
            )
        }
    }
    let mut digest = Digest(0xcbf29ce484222325);
    write!(digest, "{:?}", syntax.root())?;
    println!("PROOF,1,{run},{},{},{}", sd.0, digest.0, source.len());
    println!("DONE,1,{run}");
    Ok(())
}

#[cfg(test)]
mod payload_tests {
    use super::phase8_fixture::Fixture;
    #[test]
    fn owned_payload_families_are_fixed_megabyte_sources() {
        for (name, digest) in [
            ("metadata-scalars", 13_093_739_464_081_912_405_u64),
            ("deep-single", 17_458_143_016_544_949_631),
            ("deep-wide", 6_096_538_394_494_865_189),
        ] {
            let fixture = Fixture::from_name(name).expect("payload fixture missing");
            assert_eq!(fixture.name(), name);
            assert_eq!(fixture.source().len(), 1_000_000);
            assert_eq!(
                fixture
                    .source()
                    .bytes()
                    .fold(0xcbf29ce484222325_u64, |hash, byte| (hash
                        ^ u64::from(byte))
                    .wrapping_mul(0x100000001b3)),
                digest
            );
        }
    }
}
