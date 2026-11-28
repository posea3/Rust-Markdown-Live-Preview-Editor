//! Counterbalanced, unfeatured original/vendor kernels on the same edited text.
use pulldown_cmark::{Options, Parser};
use pulldown_cmark_reference as upstream;
use std::{
    env,
    error::Error,
    fmt::{self, Write as _},
    hint::black_box,
    thread,
    time::{Duration, Instant},
};
#[path = "support/phase8_fixture.rs"]
mod phase8_fixture;
use phase8_fixture::Fixture;

fn options() -> Options {
    Options::ENABLE_TABLES
        | Options::ENABLE_FOOTNOTES
        | Options::ENABLE_STRIKETHROUGH
        | Options::ENABLE_TASKLISTS
        | Options::ENABLE_GFM
        | Options::ENABLE_MATH
        | Options::ENABLE_WIKILINKS
        | Options::ENABLE_YAML_STYLE_METADATA_BLOCKS
        | Options::ENABLE_PLUSES_DELIMITED_METADATA_BLOCKS
}
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
enum Variant {
    Reference,
    Vendor,
}
fn order(index: usize) -> [Variant; 2] {
    if index.is_multiple_of(2) {
        [Variant::Reference, Variant::Vendor]
    } else {
        [Variant::Vendor, Variant::Reference]
    }
}
struct Digest(u64);
impl fmt::Write for Digest {
    fn write_str(&mut self, text: &str) -> fmt::Result {
        for byte in text.bytes() {
            self.0 = (self.0 ^ u64::from(byte)).wrapping_mul(0x100000001b3);
        }
        Ok(())
    }
}
fn digest(value: &impl fmt::Debug) -> u64 {
    let mut hash = Digest(0xcbf29ce484222325);
    write!(&mut hash, "{value:?}").expect("infallible diagnostic digest");
    hash.0
}
struct Clock {
    fixture: &'static str,
    kind: &'static str,
    sample: usize,
    variant: &'static str,
}
impl Clock {
    fn measure<T>(&self, stage: &str, work: impl FnOnce() -> T) -> T {
        eprintln!(
            "begin,{},{},{},{},{}",
            self.fixture, self.kind, self.sample, self.variant, stage
        );
        let start = Instant::now();
        let result = black_box(work());
        let ns = start.elapsed().as_nanos();
        println!(
            "{},{},{},{},{},{},0",
            self.fixture, self.kind, self.sample, self.variant, stage, ns
        );
        result
    }
    fn meta(&self, stage: &str, value: u64) {
        println!(
            "{},meta-{},{},{},{},0,{}",
            self.fixture, self.kind, self.sample, self.variant, stage, value
        );
    }
}
fn run(source: &str, clock: &Clock, variant: Variant) -> (usize, u64) {
    match variant {
        Variant::Reference => {
            let parser = clock.measure("parser_init", || {
                upstream::Parser::new_ext(
                    source,
                    upstream::Options::from_bits_retain(options().bits()),
                )
            });
            let events = clock.measure("decode_events", || {
                parser.into_offset_iter().collect::<Vec<_>>()
            });
            (events.len(), digest(&events))
        }
        Variant::Vendor => {
            let parser = clock.measure("parser_init", || Parser::new_ext(source, options()));
            let events = clock.measure("decode_events", || {
                parser.into_offset_iter().collect::<Vec<_>>()
            });
            (events.len(), digest(&events))
        }
    }
}
fn main() -> Result<(), Box<dyn Error>> {
    if cfg!(feature = "parser-internals-profiling") {
        return Err("kernel comparison must be built without profiling features".into());
    }
    let mut args = env::args().skip(1);
    let fixture =
        Fixture::from_name(&args.next().ok_or("fixture required")?).ok_or("unknown fixture")?;
    let (mut samples, mut warmups, mut settle_ms, mut no_layout) = (10, 2, 0, false);
    while let Some(arg) = args.next() {
        match arg.as_str() {
            "--samples" => {
                samples = args
                    .next()
                    .ok_or("sample count required")?
                    .parse::<usize>()?
            }
            "--warmups" => {
                warmups = args
                    .next()
                    .ok_or("warmup count required")?
                    .parse::<usize>()?
            }
            "--settle-ms" => settle_ms = args.next().ok_or("settle required")?.parse::<u64>()?,
            "--no-layout" => no_layout = true,
            _ => return Err(format!("unsupported kernel argument: {arg}").into()),
        }
    }
    if !no_layout
        || !(2..=50).contains(&samples)
        || !samples.is_multiple_of(2)
        || warmups > 10
        || settle_ms > 5000
    {
        return Err(
            "require --no-layout, even 2..50 samples, <=10 warmups and <=5000ms settle".into(),
        );
    }
    let mut source = fixture.source();
    source.insert(0, 'x');
    println!("fixture,kind,sample,phase,stage,ns,items");
    for (stage, value) in [
        ("schema_version", 2),
        ("source_bytes", source.len() as u64),
        ("source_chars", source.chars().count() as u64),
        ("options_bits", u64::from(options().bits())),
        ("edited", 1),
        (
            "vector_feature",
            u64::from(cfg!(feature = "parser-vector-scans")),
        ),
    ] {
        println!(
            "{},meta-setup,0,setup,{},0,{}",
            fixture.name(),
            stage,
            value
        );
    }
    for (kind, count) in [("warmup", warmups), ("sample", samples)] {
        for sample in 0..count {
            let mut results = Vec::new();
            for (position, variant) in order(sample).into_iter().enumerate() {
                let clock = Clock {
                    fixture: fixture.name(),
                    kind,
                    sample,
                    variant: if variant == Variant::Reference {
                        "reference"
                    } else {
                        "vendor"
                    },
                };
                let (count, hash) = run(&source, &clock, variant);
                clock.meta("order_index", position as u64);
                clock.meta("event_count", count as u64);
                clock.meta("event_digest_hi", hash >> 32);
                clock.meta("event_digest_lo", hash & u64::from(u32::MAX));
                results.push((count, hash));
            }
            if results[0] != results[1] {
                return Err("original/vendor complete event diagnostics differ".into());
            }
        }
    }
    thread::sleep(Duration::from_millis(settle_ms));
    Ok(())
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn counterbalance_runs_each_variant_first_equally_in_even_cohort() {
        let orders = (0..10).map(order).collect::<Vec<_>>();
        assert_eq!(
            orders.iter().filter(|o| o[0] == Variant::Reference).count(),
            5
        );
        assert_eq!(orders.iter().filter(|o| o[0] == Variant::Vendor).count(), 5);
        assert!(orders.iter().all(|o| o[0] != o[1]));
    }
    #[test]
    fn shared_fixture_retains_decimal_bytes_crlf_unicode_and_scalar_line() {
        let mixed = Fixture::from_name("mixed-10kb").unwrap().source();
        assert_eq!(mixed.len(), 10_000);
        assert!(mixed.starts_with("# Profiling heading\r\n\r\n"));
        assert!(mixed.contains("한글🙂"));
        assert_eq!(Fixture::SingleLine.source().chars().count(), 1_000_000);
        // 0.13.6 Obsidian bits: 1,2,3,4,7,8,10,11,15.
        assert_eq!(options().bits(), 0x0000_8d9e);
    }
}
