//! Prepared edited-snapshot parse/drop kernel. Normal and stage roles are separate builds.
use mdedit_core::{
    Change, ChangeSet, Document, DocumentSnapshot, TextRange, TextSize, Transaction,
    TransactionKind,
};
use mdedit_markdown::{
    MarkdownDialect, MarkdownParser, ParseStatus, PulldownCmarkParser, SyntaxNode,
};
use std::{
    error::Error,
    fmt::{self, Write as _},
    hint::black_box,
    time::Instant,
};
#[path = "support/phase8_fixture.rs"]
mod phase8_fixture;
use phase8_fixture::Fixture;

struct Options {
    fixture: Fixture,
    samples: usize,
    warmups: usize,
    between_sample_io: bool,
}
impl Options {
    fn from_args(args: impl IntoIterator<Item = impl AsRef<str>>) -> Result<Self, Box<dyn Error>> {
        let mut args = args.into_iter();
        let name = args.next().ok_or("fixture required")?;
        let fixture = Fixture::from_name(name.as_ref()).ok_or("unknown fixture")?;
        let (mut samples, mut warmups) = (20, 2);
        let (mut seen_samples, mut seen_warmups) = (false, false);
        let mut between_sample_io = false;
        while let Some(key) = args.next() {
            if key.as_ref() == "--between-sample-io" {
                if between_sample_io {
                    return Err("duplicate output option".into());
                }
                between_sample_io = true;
                continue;
            }
            let value = args.next().ok_or("option value required")?;
            match key.as_ref() {
                "--samples" if !seen_samples => {
                    samples = value.as_ref().parse()?;
                    seen_samples = true;
                }
                "--warmups" if !seen_warmups => {
                    warmups = value.as_ref().parse()?;
                    seen_warmups = true;
                }
                _ => return Err("unknown or duplicate option".into()),
            }
        }
        if !(1..=50).contains(&samples) || warmups > 10 {
            return Err("samples1..50/warmups0..10 required".into());
        }
        Ok(Self {
            fixture,
            samples,
            warmups,
            between_sample_io,
        })
    }
}
fn prepared_snapshot(fixture: Fixture) -> Result<DocumentSnapshot, Box<dyn Error>> {
    let mut doc = Document::new(&fixture.source())?;
    let at = TextSize::ZERO;
    doc.apply(Transaction::new(
        doc.revision(),
        ChangeSet::single(Change::new(TextRange::new(at, at)?, "x")),
        TransactionKind::Typing,
    ))?;
    Ok(doc.snapshot())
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
fn main() -> Result<(), Box<dyn Error>> {
    if cfg!(any(
        feature = "parse-profiling",
        feature = "parse-allocation-profiling",
        feature = "parser-vector-scans"
    )) {
        return Err("use normal or streaming-parse-profiling alone".into());
    }
    let options = Options::from_args(std::env::args().skip(1))?;
    let snapshot = prepared_snapshot(options.fixture)?;
    let dialect = MarkdownDialect::obsidian();
    let mode = if cfg!(feature = "streaming-parse-profiling") {
        "stage"
    } else {
        "normal"
    };
    eprintln!("begin,verify,0");
    let verified = PulldownCmarkParser.parse(&snapshot, &dialect);
    if verified.status() != ParseStatus::Parsed {
        return Err("unexpected verification fallback".into());
    }
    let mut digest = Digest(0xcbf29ce484222325);
    write!(&mut digest, "{verified:?}")?;
    let source = snapshot.text();
    let mut source_digest = Digest(0xcbf29ce484222325);
    source_digest.write_str(&source)?;
    println!(
        "meta,2,{},{mode},{},{},{},{},{},{}",
        options.fixture.name(),
        source.len(),
        source_digest.0,
        digest.0,
        options.samples,
        options.warmups,
        if options.between_sample_io {
            "between"
        } else {
            "batch"
        }
    );
    println!(
        "layout,{},{}",
        size_of::<SyntaxNode>(),
        verified.root().children().len()
    );
    drop(source);
    drop(verified);
    let mut timings = Vec::with_capacity(options.samples + options.warmups);
    for (kind, count) in [("warmup", options.warmups), ("sample", options.samples)] {
        for sample in 0..count {
            if options.between_sample_io || cfg!(feature = "streaming-parse-profiling") {
                eprintln!("begin,{kind},{sample}");
            }
            let start = Instant::now();
            let syntax = black_box(PulldownCmarkParser.parse(&snapshot, &dialect));
            let parse_ns = start.elapsed().as_nanos();
            if syntax.status() != ParseStatus::Parsed {
                return Err("unexpected measured fallback".into());
            }
            let start = Instant::now();
            drop(black_box(syntax));
            let drop_ns = start.elapsed().as_nanos();
            if options.between_sample_io {
                println!("timing,{kind},{sample},{parse_ns},{drop_ns}");
            } else {
                timings.push((kind, sample, parse_ns, drop_ns));
            }
        }
    }
    for (kind, sample, parse_ns, drop_ns) in timings {
        if !cfg!(feature = "streaming-parse-profiling") {
            eprintln!("begin,{kind},{sample}");
        }
        println!("timing,{kind},{sample},{parse_ns},{drop_ns}");
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn options_are_bounded_and_reject_unknown_or_duplicate_arguments() {
        let valid = Options::from_args(["mixed-1mb", "--samples", "10", "--warmups", "2"]).unwrap();
        assert_eq!((valid.samples, valid.warmups), (10, 2));
        assert!(!valid.between_sample_io);
        assert!(
            Options::from_args(["mixed-1mb", "--between-sample-io"])
                .unwrap()
                .between_sample_io
        );
        for args in [
            vec!["missing"],
            vec!["mixed-1mb", "--samples", "0"],
            vec!["mixed-1mb", "--warmups", "11"],
            vec!["mixed-1mb", "--samples", "3", "--samples", "4"],
        ] {
            assert!(Options::from_args(args).is_err());
        }
    }

    #[test]
    fn edited_snapshot_matches_existing_zero_insertion_and_source_is_owned() {
        let snapshot = prepared_snapshot(Fixture::from_name("mixed-10kb").unwrap()).unwrap();
        assert_eq!(snapshot.revision().get(), 1);
        assert_eq!(snapshot.text().len(), 10_001);
        assert!(snapshot.text().starts_with("x# Profiling"));
    }
}
