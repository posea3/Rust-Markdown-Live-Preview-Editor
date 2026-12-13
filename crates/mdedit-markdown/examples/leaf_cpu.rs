//! Dedicated operation CPU windows: conversion and metadata construction.
use mdedit_core::{Document, TextRange, TextSize};
use mdedit_markdown::{
    MarkdownDialect, MarkdownParser, PulldownCmarkParser, SyntaxKind, SyntaxMetadata, SyntaxNode,
    profile_copy_leaf_string_input, profile_leaf_metadata_node, profile_leaf_string_convert,
};
use pulldown_cmark::{CowStr, Event, Parser};
use std::{
    error::Error,
    fmt::Write as _,
    hint::black_box,
    io::{self, Write},
    time::Instant,
};
#[path = "support/phase8_fixture.rs"]
mod fixture;
#[path = "support/secondpass_kernel.rs"]
mod kernel;

struct Leaf<'a> {
    kind: SyntaxKind,
    range: TextRange,
    value: CowStr<'a>,
}
struct OwnedLeaf {
    kind: SyntaxKind,
    range: TextRange,
    value: String,
}
enum Input<'a> {
    Strings(Vec<Leaf<'a>>),
    Metadata(Vec<OwnedLeaf>),
}
enum Output {
    Strings(Vec<OwnedLeaf>),
    Metadata(Vec<SyntaxNode>),
}
impl Input<'_> {
    fn is_empty(&self) -> bool {
        match self {
            Self::Strings(v) => v.is_empty(),
            Self::Metadata(v) => v.is_empty(),
        }
    }
}
impl Output {
    fn capacity(&self) -> usize {
        match self {
            Self::Strings(v) => v.capacity(),
            Self::Metadata(v) => v.capacity(),
        }
    }
}
fn leaves(source: &str) -> Vec<Leaf<'_>> {
    Parser::new_ext(source, kernel::options())
        .into_offset_iter()
        .filter_map(|(event, range)| {
            let (kind, value) = match event {
                Event::Code(v) => (SyntaxKind::InlineCode, v),
                Event::InlineMath(v) => (SyntaxKind::InlineMath, v),
                Event::DisplayMath(v) => (SyntaxKind::DisplayMath, v),
                Event::FootnoteReference(v) => (SyntaxKind::FootnoteReference, v),
                _ => return None,
            };
            Some(Leaf {
                kind,
                range: TextRange::new(
                    TextSize::try_from_usize(range.start).unwrap(),
                    TextSize::try_from_usize(range.end).unwrap(),
                )
                .unwrap(),
                value,
            })
        })
        .collect()
}
fn hash_leaf(d: &mut kernel::Digest, kind: SyntaxKind, range: TextRange, value: &str) {
    let code = match kind {
        SyntaxKind::InlineCode => 0,
        SyntaxKind::InlineMath => 1,
        SyntaxKind::DisplayMath => 2,
        SyntaxKind::FootnoteReference => 3,
        _ => panic!("leaf kind"),
    };
    for byte in std::iter::once(code)
        .chain(range.start().get().to_le_bytes())
        .chain(range.end().get().to_le_bytes())
        .chain((value.len() as u64).to_le_bytes())
        .chain(value.bytes())
    {
        d.0 = (d.0 ^ u64::from(byte)).wrapping_mul(0x100000001b3);
    }
}
fn metadata_value(metadata: &SyntaxMetadata) -> Option<&str> {
    match metadata {
        SyntaxMetadata::InlineCode { content }
        | SyntaxMetadata::InlineMath { content }
        | SyntaxMetadata::DisplayMath { content }
        | SyntaxMetadata::FootnoteReference { label: content } => Some(content),
        _ => None,
    }
}
fn expected_tree_leaves(source: &str) -> u64 {
    let doc = Document::new(source).unwrap();
    let tree = PulldownCmarkParser.parse(&doc.snapshot(), &MarkdownDialect::obsidian());
    let mut pending = vec![tree.root()];
    let mut d = kernel::Digest::new();
    while let Some(node) = pending.pop() {
        if let Some(value) = metadata_value(node.metadata()) {
            hash_leaf(&mut d, node.kind(), node.range(), value);
        }
        pending.extend(node.children().iter().rev());
    }
    d.0
}
fn digest_inputs(input: &[Leaf<'_>], repeat: usize) -> u64 {
    let mut d = kernel::Digest::new();
    for _ in 0..repeat {
        for value in input {
            hash_leaf(&mut d, value.kind, value.range, value.value.as_ref());
        }
    }
    d.0
}
fn digest_output(output: &Output) -> u64 {
    let mut d = kernel::Digest::new();
    match output {
        Output::Strings(values) => {
            for value in values {
                hash_leaf(&mut d, value.kind, value.range, &value.value);
            }
        }
        Output::Metadata(values) => {
            for node in values {
                hash_leaf(
                    &mut d,
                    node.kind(),
                    node.range(),
                    metadata_value(node.metadata()).expect("leaf metadata"),
                );
            }
        }
    }
    d.0
}
// Source representation counts, including for metadata's pre-owned inputs.
fn census(input: &[Leaf<'_>]) -> [u64; 4] {
    let mut counts = [0; 4];
    for value in input {
        counts[match value.value {
            CowStr::Borrowed(_) => 0,
            CowStr::Inlined(_) => 1,
            CowStr::Boxed(_) => 2,
        }] += 1;
        counts[3] += value.value.len() as u64;
    }
    counts
}
fn prepare<'a>(prototype: &[Leaf<'a>], repeat: usize, route: &str) -> (Input<'a>, Output) {
    let count = prototype
        .len()
        .checked_mul(repeat)
        .expect("bounded leaf batch");
    match route {
        "string" => {
            let mut input = Vec::with_capacity(count);
            for _ in 0..repeat {
                input.extend(prototype.iter().map(|v| Leaf {
                    kind: v.kind,
                    range: v.range,
                    value: profile_copy_leaf_string_input(&v.value),
                }));
            }
            (
                Input::Strings(input),
                Output::Strings(Vec::with_capacity(count)),
            )
        }
        "metadata" => {
            let mut input = Vec::with_capacity(count);
            for _ in 0..repeat {
                input.extend(prototype.iter().map(|v| OwnedLeaf {
                    kind: v.kind,
                    range: v.range,
                    value: profile_copy_leaf_string_input(&v.value).into_string(),
                }));
            }
            (
                Input::Metadata(input),
                Output::Metadata(Vec::with_capacity(count)),
            )
        }
        _ => panic!("string/metadata route"),
    }
}
#[inline(never)]
fn perform(input: &mut Input<'_>, output: &mut Output) -> usize {
    match (input, output) {
        (Input::Strings(input), Output::Strings(output)) => {
            let count = input.len();
            for value in input.drain(..) {
                output.push(OwnedLeaf {
                    kind: value.kind,
                    range: value.range,
                    value: profile_leaf_string_convert(black_box(value.value)),
                });
            }
            count
        }
        (Input::Metadata(input), Output::Metadata(output)) => {
            let count = input.len();
            for value in input.drain(..) {
                output.push(profile_leaf_metadata_node(
                    value.kind,
                    value.range,
                    black_box(value.value),
                ));
            }
            count
        }
        _ => panic!("prepared route mismatch"),
    }
}
fn batch(fixture: &str, route: &str) -> Option<usize> {
    let value = match fixture {
        "mixed-1mb" => 1024,
        "mixed-10mb" => 128,
        "metadata-dense" => 16,
        _ => return None,
    };
    match route {
        "string" => Some(value),
        "metadata" => Some(value / 2),
        _ => None,
    }
}
fn main() -> Result<(), Box<dyn Error>> {
    let args: Vec<_> = std::env::args().skip(1).collect();
    if args.len() != 4
        || !matches!(args[1].as_str(), "string" | "metadata")
        || args[2] != "optimized"
    {
        return Err("fixture string|metadata optimized batch required".into());
    }
    let repeat: usize = args[3].parse()?;
    if batch(&args[0], &args[1]) != Some(repeat) {
        return Err("direct leaf CPU batch differs".into());
    }
    let f = fixture::Fixture::from_name(&args[0]).ok_or("fixture differs")?;
    let source = f.source();
    let route = &args[1];
    let run = kernel::run_id()?;
    let doc = Document::new(&source)?;
    let mut syntax = kernel::Digest::new();
    write!(
        syntax,
        "{:?}",
        PulldownCmarkParser
            .parse(&doc.snapshot(), &MarkdownDialect::obsidian())
            .root()
    )?;
    let proof = kernel::event_proof(&source);
    let mut sd = kernel::Digest::new();
    sd.write_str(&source)?;
    let prototype = leaves(&source);
    if prototype.is_empty() || digest_inputs(&prototype, 1) != expected_tree_leaves(&source) {
        return Err("default tree leaf proof differs".into());
    }
    let counts = census(&prototype).map(|v| v * repeat as u64);
    let count = prototype.len() * repeat;
    let expected = digest_inputs(&prototype, repeat);
    let (mut warm, mut warm_output) = prepare(&prototype, 1, route);
    black_box(perform(&mut warm, &mut warm_output));
    drop(warm);
    drop(warm_output);
    let (mut input, mut output) = prepare(&prototype, repeat, route);
    if let Input::Strings(values) = &input
        && census(values) != counts
    {
        return Err("prepared CowStr representation differs".into());
    }
    let capacity = output.capacity();
    println!(
        "LEAFCPU,1,{run},{},{},{route},{repeat},{},{},{},{},{},{},{},{count},{expected},{},{},{},{}",
        std::process::id(),
        f.name(),
        source.len(),
        sd.0,
        proof.options,
        proof.events,
        proof.ends,
        proof.digest,
        syntax.0,
        counts[0],
        counts[1],
        counts[2],
        counts[3]
    );
    println!("READY,1,{run}");
    io::stdout().flush()?;
    kernel::ack(&format!("GO,1,{run}"))?;
    let start = Instant::now();
    let actual_count = black_box(perform(&mut input, &mut output));
    let wall = start.elapsed().as_nanos();
    println!("END,1,{run},{repeat},{wall},{expected}");
    io::stdout().flush()?;
    kernel::ack(&format!("PROOF,1,{run}"))?;
    if actual_count != count
        || !input.is_empty()
        || capacity != output.capacity()
        || digest_output(&output) != expected
    {
        return Err("leaf CPU result/retained output proof differs".into());
    }
    println!(
        "PROOF,1,{run},{},{},{expected},{count},{}",
        sd.0,
        syntax.0,
        source.len()
    );
    println!("DONE,1,{run}");
    drop(output);
    drop(input);
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn isolated_routes_bind_full_tree_leaf_values_ranges_and_fixed_capacity() {
        for source in [
            "`한🙂` $a$\n\n$$\n한🙂\n$$\n\n[^a] [^b]\n\n[^a]: x\n[^b]: y\n".to_owned(),
            "[^a]".repeat(50) + "\n\n[^a]: x\n",
        ] {
            let prototype = leaves(&source);
            assert!(!prototype.is_empty());
            let expected = expected_tree_leaves(&source);
            assert_eq!(digest_inputs(&prototype, 1), expected);
            for route in ["string", "metadata"] {
                let (mut input, mut output) = prepare(&prototype, 2, route);
                let capacity = output.capacity();
                let produced = perform(&mut input, &mut output);
                assert_eq!(produced, prototype.len() * 2);
                assert!(input.is_empty());
                assert_eq!(output.capacity(), capacity);
                assert_eq!(digest_output(&output), digest_inputs(&prototype, 2));
            }
        }
    }

    #[test]
    fn prepared_input_preserves_each_source_representation() {
        use pulldown_cmark::{CowStr, InlineStr};
        let range = mdedit_core::TextRange::new(
            mdedit_core::TextSize::new(0),
            mdedit_core::TextSize::new(1),
        )
        .unwrap();
        let prototype = vec![
            Leaf {
                kind: mdedit_markdown::SyntaxKind::InlineCode,
                range,
                value: CowStr::Borrowed("a"),
            },
            Leaf {
                kind: mdedit_markdown::SyntaxKind::InlineCode,
                range,
                value: CowStr::Inlined(InlineStr::try_from("a").unwrap()),
            },
            Leaf {
                kind: mdedit_markdown::SyntaxKind::InlineCode,
                range,
                value: CowStr::Boxed("a".to_owned().into_boxed_str()),
            },
        ];
        let (input, output) = prepare(&prototype, 2, "string");
        assert_eq!(output.capacity(), 6);
        let Input::Strings(input) = input else {
            panic!("wrong prepared route")
        };
        assert_eq!(census(&input), [2, 2, 2, 6]);
    }

    #[test]
    fn independent_parser_leaf_authority_matches_all_nine_fixtures() {
        // Independent raw-event walker and byte encoding: never call the
        // production kernel's leaf filter/copy/hash while deriving authority.
        let mut rows = vec![
            "fixture,leaves,borrowed,inlined,boxed,bytes,digest,batch,batch_digest,metadata_batch,metadata_digest".to_owned(),
        ];
        for name in [
            "mixed-10kb",
            "mixed-100kb",
            "mixed-1mb",
            "mixed-10mb",
            "single-line",
            "metadata-dense",
            "metadata-scalars",
            "deep-single",
            "deep-wide",
        ] {
            let source = fixture::Fixture::from_name(name).unwrap().source();
            let mut values = Vec::new();
            let mut counts = [0_u64; 4];
            for (event, range) in Parser::new_ext(&source, kernel::options()).into_offset_iter() {
                let (tag, value) = match event {
                    Event::Code(value) => (0_u8, value),
                    Event::InlineMath(value) => (1, value),
                    Event::DisplayMath(value) => (2, value),
                    Event::FootnoteReference(value) => (3, value),
                    _ => continue,
                };
                counts[match value {
                    CowStr::Borrowed(_) => 0,
                    CowStr::Inlined(_) => 1,
                    CowStr::Boxed(_) => 2,
                }] += 1;
                counts[3] += value.len() as u64;
                let mut bytes = vec![tag];
                bytes.extend(u32::try_from(range.start).unwrap().to_le_bytes());
                bytes.extend(u32::try_from(range.end).unwrap().to_le_bytes());
                bytes.extend(u64::try_from(value.len()).unwrap().to_le_bytes());
                bytes.extend(value.as_bytes());
                values.push(bytes);
            }
            let independent = |repeat: usize| {
                let mut hash = 0xcbf29ce484222325_u64;
                for _ in 0..repeat {
                    for value in &values {
                        for byte in value {
                            hash ^= u64::from(*byte);
                            hash = hash.wrapping_mul(0x100000001b3);
                        }
                    }
                }
                hash
            };
            let direct_batch = batch(name, "string").unwrap_or(1);
            let metadata_batch = batch(name, "metadata").unwrap_or(1);
            let once = independent(1);
            let repeated = independent(direct_batch);
            let metadata_repeated = independent(metadata_batch);
            let prototype = leaves(&source);
            assert_eq!(prototype.len(), values.len());
            assert_eq!(census(&prototype), counts);
            assert_eq!(digest_inputs(&prototype, 1), once);
            assert_eq!(digest_inputs(&prototype, direct_batch), repeated);
            assert_eq!(expected_tree_leaves(&source), once);
            rows.push(format!(
                "{name},{},{},{},{},{},{},{},{},{},{}",
                values.len(),
                counts[0],
                counts[1],
                counts[2],
                counts[3],
                once,
                direct_batch,
                repeated,
                metadata_batch,
                metadata_repeated
            ));
        }
        for row in &rows {
            println!("LEAFAUTH,{row}");
        }
        let expected = std::fs::read_to_string(concat!(
            env!("CARGO_MANIFEST_DIR"),
            "/../../scripts/phase8-leaf-string-shapes.csv"
        ))
        .expect("independent leaf authority missing");
        assert_eq!(expected.lines().collect::<Vec<_>>(), rows);
    }
}
