//! Bounded coarse batch handshake; no per-node/event CPU observations.
use mdedit_core::Document;
use mdedit_markdown::{MarkdownDialect, MarkdownParser, PulldownCmarkParser, cost_profile};
use std::{
    error::Error,
    fmt::{self, Write as _},
    hint::black_box,
    io::{self, Write},
    time::Instant,
};
#[path = "../../../crates/mdedit-markdown/examples/support/phase8_fixture.rs"]
mod phase8_fixture;
use phase8_fixture::Fixture;

#[cfg(feature = "allocation-profiling")]
#[global_allocator]
static ALLOCATOR: &stats_alloc::StatsAlloc<std::alloc::System> = &stats_alloc::INSTRUMENTED_SYSTEM;

struct Options {
    fixture: Fixture,
    route: String,
    policy: String,
    iterations: u32,
}
impl Options {
    fn parse_from(mut args: impl Iterator<Item = String>) -> Result<Self, Box<dyn Error>> {
        let fixture = args
            .next()
            .and_then(|s| Fixture::from_name(&s))
            .ok_or("unknown fixture")?;
        let route = args.next().ok_or("missing route")?;
        let policy = args.next().ok_or("missing policy")?;
        let iterations: u32 = args.next().ok_or("missing iterations")?.parse()?;
        if args.next().is_some()
            || !matches!(route.as_str(), "parse" | "constructor" | "growth")
            || !matches!(policy.as_str(), "pr39" | "baseline" | "optimized")
            || (route == "parse" && policy == "pr39")
            || !(1..=64).contains(&iterations)
            || (route == "growth"
                && (iterations != 1 || !cfg!(feature = "parser-copy-diagnostics")))
        {
            return Err("invalid parser copy batch identity".into());
        }
        Ok(Self {
            fixture,
            route,
            policy,
            iterations,
        })
    }
}
struct Digest(u64);
impl fmt::Write for Digest {
    fn write_str(&mut self, value: &str) -> fmt::Result {
        for b in value.bytes() {
            self.0 = (self.0 ^ u64::from(b)).wrapping_mul(0x100000001b3);
        }
        Ok(())
    }
}
fn digest(value: &impl fmt::Debug) -> u64 {
    let mut d = Digest(0xcbf29ce484222325);
    write!(&mut d, "{value:?}").expect("infallible digest");
    d.0
}
fn ack(expected: &str) -> Result<(), Box<dyn Error>> {
    let mut line = String::new();
    io::stdin().read_line(&mut line)?;
    if line != format!("{expected}\n") && line != format!("{expected}\r\n") {
        return Err("parser copy ACK differs".into());
    }
    Ok(())
}
fn main() -> Result<(), Box<dyn Error>> {
    let o = Options::parse_from(std::env::args().skip(1))?;
    let run = std::env::var("MDEDIT_COPY_RUN_ID")?;
    if run.len() != 32
        || !run
            .bytes()
            .all(|b| b.is_ascii_digit() || (b'a'..=b'f').contains(&b))
    {
        return Err("invalid copy run ID".into());
    }
    let source = o.fixture.source();
    let document = Document::new(&source)?;
    let snapshot = document.snapshot();
    let dialect = MarkdownDialect::obsidian();
    cost_profile::with_parser_baseline(o.policy == "pr39", || {
        cost_profile::with_text_baseline(
            o.policy == "baseline",
            || -> Result<(), Box<dyn Error>> {
                let work = || {
                    if o.route == "parse" {
                        drop(black_box(PulldownCmarkParser.parse(&snapshot, &dialect)));
                    } else {
                        mdedit_markdown::copy_profile::constructor(black_box(&source), dialect);
                    }
                };
                let warmups = u32::from(o.route != "growth");
                for _ in 0..warmups {
                    work();
                }
                let mut source_digest = Digest(0xcbf29ce484222325);
                source_digest.write_str(&source)?;
                println!(
                    "COPY,1,{run},{},{},{},{},{},{},{},{},{},{}",
                    std::process::id(),
                    o.fixture.name(),
                    o.route,
                    o.policy,
                    o.iterations,
                    warmups,
                    source.len(),
                    source_digest.0,
                    u8::from(cfg!(feature = "allocation-profiling")),
                    u8::from(cfg!(feature = "parser-copy-diagnostics"))
                );
                println!("READY,1,{run}");
                io::stdout().flush()?;
                ack(&format!("GO,1,{run}"))?;
                #[cfg(feature = "allocation-profiling")]
                let before = stats_alloc::INSTRUMENTED_SYSTEM.stats();
                let start = Instant::now();
                #[cfg(feature = "parser-copy-diagnostics")]
                let mut growth = None;
                for _ in 0..o.iterations {
                    #[cfg(feature = "parser-copy-diagnostics")]
                    if o.route == "growth" {
                        growth = Some(mdedit_markdown::copy_profile::growth(&source, dialect));
                        continue;
                    }
                    work();
                }
                let elapsed = start.elapsed().as_nanos();
                #[cfg(feature = "allocation-profiling")]
                let counts = stats_alloc::INSTRUMENTED_SYSTEM.stats() - before;
                #[cfg(feature = "allocation-profiling")]
                println!(
                    "END,1,{run},{},{},{},{},{},{},{},{},{}",
                    o.iterations,
                    elapsed,
                    counts.allocations,
                    counts.deallocations,
                    counts.reallocations,
                    counts.bytes_allocated,
                    counts.bytes_deallocated,
                    counts.bytes_reallocated,
                    source_digest.0
                );
                #[cfg(not(feature = "allocation-profiling"))]
                println!(
                    "END,1,{run},{},{},0,0,0,0,0,0,{}",
                    o.iterations, elapsed, source_digest.0
                );
                io::stdout().flush()?;
                ack(&format!("PROOF,1,{run}"))?;
                #[cfg(feature = "parser-copy-diagnostics")]
                if let Some(g) = growth {
                    println!(
                        "GROWTH,1,{run},{},{},{},{},{},{},{},{},{},{},{},{}",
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
                        u8::from(g.overflowed)
                    );
                }
                let syntax = PulldownCmarkParser.parse(&snapshot, &dialect);
                println!(
                    "PROOF,1,{run},{},{},{}",
                    source_digest.0,
                    digest(syntax.root()),
                    syntax.source_len().get()
                );
                println!("DONE,1,{run}");
                io::stdout().flush()?;
                Ok(())
            },
        )
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn options_reject_unknown_routes_policies_and_unbounded_batches() {
        for args in [
            vec!["mixed-1mb", "parse", "baseline", "8"],
            vec!["single-line", "constructor", "pr39", "1"],
        ] {
            assert!(Options::parse_from(args.into_iter().map(String::from)).is_ok());
        }
        for args in [
            vec!["unknown", "parse", "baseline", "8"],
            vec!["mixed-1mb", "unknown", "baseline", "8"],
            vec!["mixed-1mb", "parse", "unknown", "8"],
            vec!["mixed-1mb", "parse", "pr39", "8"],
            vec!["mixed-1mb", "parse", "baseline", "0"],
            vec!["mixed-1mb", "parse", "baseline", "65"],
            vec!["mixed-1mb", "parse", "baseline", "8", "extra"],
        ] {
            assert!(Options::parse_from(args.into_iter().map(String::from)).is_err());
        }
    }
}
