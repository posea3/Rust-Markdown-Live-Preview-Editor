//! Isolated operation contexts. Preparation/proofs never run in perform().
#![allow(dead_code)]
use mdedit_core::TextRange;
use mdedit_markdown::{
    ProfileMetadataInput, SyntaxCodeBlockKind, SyntaxKind, SyntaxMetadata, SyntaxNode,
    profile_metadata_heap_bytes,
};
use std::{fmt::Write as _, hint::black_box};
#[path = "secondpass_kernel.rs"]
pub mod wire;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Route {
    Assemble,
    Transfer,
    Clone,
    Drop,
}
impl Route {
    pub fn parse(value: &str) -> Result<Self, &'static str> {
        match value {
            "assemble" => Ok(Self::Assemble),
            "transfer" => Ok(Self::Transfer),
            "clone" => Ok(Self::Clone),
            "drop" => Ok(Self::Drop),
            _ => Err("metadata route differs"),
        }
    }
    pub fn name(self) -> &'static str {
        match self {
            Self::Assemble => "assemble",
            Self::Transfer => "transfer",
            Self::Clone => "clone",
            Self::Drop => "drop",
        }
    }
}
pub fn batch(fixture: &str, route: Route) -> Option<usize> {
    let base = match fixture {
        "mixed-1mb" | "metadata-scalars" => 64,
        "mixed-10mb" => 8,
        "metadata-dense" => 4,
        _ => return None,
    };
    Some(
        base * if matches!(route, Route::Transfer | Route::Drop) {
            2
        } else {
            1
        },
    )
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Shape {
    pub count: usize,
    pub fingerprint: u64,
    pub input_census: [u64; 4],
    pub boxed: usize,
    pub text_bytes: usize,
}
pub fn hash_value(
    d: &mut wire::Digest,
    kind: SyntaxKind,
    range: TextRange,
    metadata: &SyntaxMetadata,
) {
    write!(
        d,
        "{kind:?}@{}..{}:{metadata:?}\0",
        range.start().get(),
        range.end().get()
    )
    .unwrap();
}
pub fn node_fingerprint<'a>(nodes: impl IntoIterator<Item = &'a SyntaxNode>) -> u64 {
    let mut d = wire::Digest::new();
    for node in nodes {
        hash_value(&mut d, node.kind(), node.range(), node.metadata());
    }
    d.0
}
pub fn text_bytes(metadata: &SyntaxMetadata) -> usize {
    match metadata {
        SyntaxMetadata::Heading {
            id,
            classes,
            attributes,
        } => {
            id.as_ref().map_or(0, String::len)
                + classes.iter().map(String::len).sum::<usize>()
                + attributes
                    .iter()
                    .map(|v| v.name().len() + v.value().map_or(0, str::len))
                    .sum::<usize>()
        }
        SyntaxMetadata::CodeBlock {
            kind: SyntaxCodeBlockKind::Fenced { info },
        } => info.len(),
        SyntaxMetadata::FootnoteDefinition { label }
        | SyntaxMetadata::FootnoteReference { label } => label.len(),
        SyntaxMetadata::Link(v) | SyntaxMetadata::Image(v) => {
            v.destination().len() + v.title().len() + v.reference().len()
        }
        SyntaxMetadata::InlineCode { content }
        | SyntaxMetadata::InlineMath { content }
        | SyntaxMetadata::DisplayMath { content } => content.len(),
        _ => 0,
    }
}
pub fn shape(prototype: &[ProfileMetadataInput<'_>]) -> Shape {
    let nodes: Vec<_> = prototype
        .iter()
        .map(|v| v.duplicate_preserving_input().assemble())
        .collect();
    let mut input_census = [0; 4];
    for input in prototype {
        for (slot, n) in input_census.iter_mut().zip(input.input_census()) {
            *slot += n;
        }
    }
    Shape {
        count: nodes.len(),
        fingerprint: node_fingerprint(&nodes),
        input_census,
        boxed: nodes
            .iter()
            .filter(|n| profile_metadata_heap_bytes(n) != 0)
            .count(),
        text_bytes: nodes.iter().map(|n| text_bytes(n.metadata())).sum(),
    }
}
#[derive(Clone)]
struct Record {
    kind: SyntaxKind,
    range: TextRange,
    metadata: SyntaxMetadata,
}
impl Record {
    fn from_node(node: &SyntaxNode) -> Self {
        Self {
            kind: node.kind(),
            range: node.range(),
            metadata: node.metadata().clone(),
        }
    }
}
fn records_fingerprint(values: &[Record]) -> u64 {
    let mut d = wire::Digest::new();
    for value in values {
        hash_value(&mut d, value.kind, value.range, &value.metadata);
    }
    d.0
}
enum Data<'a> {
    Assembly {
        input: Vec<ProfileMetadataInput<'a>>,
        output: Vec<SyntaxNode>,
    },
    Records {
        input: Vec<Record>,
        output: Vec<Record>,
    },
    Destruction {
        input: Vec<SyntaxNode>,
    },
}
pub struct Work<'a> {
    route: Route,
    data: Data<'a>,
    count: usize,
    expected: u64,
    initial: [usize; 4],
    performed: bool,
}
impl<'a> Work<'a> {
    pub fn new(
        prototype: &[ProfileMetadataInput<'a>],
        repeat: usize,
        route: Route,
    ) -> Result<Self, &'static str> {
        if repeat == 0 {
            return Err("metadata batch must be positive");
        }
        let count = prototype
            .len()
            .checked_mul(repeat)
            .ok_or("metadata batch overflows")?;
        if count > 10_000_000 {
            return Err("metadata batch exceeds bounded operation count");
        }
        let base: Vec<_> = prototype
            .iter()
            .map(|v| v.duplicate_preserving_input().assemble())
            .collect();
        let mut digest = wire::Digest::new();
        for _ in 0..repeat {
            for n in &base {
                hash_value(&mut digest, n.kind(), n.range(), n.metadata());
            }
        }
        let data = match route {
            Route::Assemble => {
                let mut input = Vec::with_capacity(count);
                for _ in 0..repeat {
                    input.extend(prototype.iter().map(|v| v.duplicate_preserving_input()));
                }
                Data::Assembly {
                    input,
                    output: Vec::with_capacity(count),
                }
            }
            Route::Transfer | Route::Clone => {
                let mut input = Vec::with_capacity(count);
                for _ in 0..repeat {
                    input.extend(base.iter().map(Record::from_node));
                }
                Data::Records {
                    input,
                    output: Vec::with_capacity(count),
                }
            }
            Route::Drop => {
                let mut input = Vec::with_capacity(count);
                for _ in 0..repeat {
                    input.extend(base.iter().cloned());
                }
                Data::Destruction { input }
            }
        };
        let mut work = Self {
            route,
            data,
            count,
            expected: digest.0,
            initial: [0; 4],
            performed: false,
        };
        work.initial = work.state();
        Ok(work)
    }
    pub fn expected(&self) -> (usize, u64) {
        (self.count, self.expected)
    }
    pub fn state(&self) -> [usize; 4] {
        match &self.data {
            Data::Assembly { input, output } => [
                input.len(),
                output.len(),
                input.capacity(),
                output.capacity(),
            ],
            Data::Records { input, output } => [
                input.len(),
                output.len(),
                input.capacity(),
                output.capacity(),
            ],
            Data::Destruction { input } => [input.len(), 0, input.capacity(), 0],
        }
    }
    #[inline(never)]
    pub fn perform(&mut self) -> usize {
        assert!(!self.performed, "metadata work can run only once");
        self.performed = true;
        match &mut self.data {
            Data::Assembly { input, output } => {
                for value in input.drain(..) {
                    output.push(black_box(value).assemble());
                }
            }
            Data::Records { input, output } if self.route == Route::Transfer => {
                // The black-box barrier models individual owned records, not
                // Vec allocation adoption or a claimed physical memcpy count.
                for value in input.drain(..) {
                    output.push(black_box(value));
                }
            }
            Data::Records { input, output } => {
                for value in input {
                    output.push(black_box(&*value).clone());
                }
            }
            Data::Destruction { input } => {
                black_box(input).clear();
            }
        }
        black_box(self.count)
    }
    pub fn check(&self) -> Result<(), &'static str> {
        if !self.performed {
            return Err("metadata work did not run");
        }
        let state = self.state();
        if state[2..] != self.initial[2..] {
            return Err("metadata outer capacity changed");
        }
        let expected_input = if self.route == Route::Clone {
            self.count
        } else {
            0
        };
        let expected_output = if self.route == Route::Drop {
            0
        } else {
            self.count
        };
        if state[0] != expected_input || state[1] != expected_output {
            return Err("metadata input/output length differs");
        }
        let actual = match &self.data {
            Data::Assembly { output, .. } => node_fingerprint(output),
            Data::Records { input, output } => {
                if self.route == Route::Clone && records_fingerprint(input) != self.expected {
                    return Err("metadata clone modified its source");
                }
                records_fingerprint(output)
            }
            // Destruction is checked by empty retained input, and independently
            // by the serial allocator test/profile. Dead values cannot be read.
            Data::Destruction { .. } => self.expected,
        };
        if actual != self.expected {
            return Err("metadata output proof differs");
        }
        Ok(())
    }
}
pub fn selected_nodes(root: &SyntaxNode) -> Vec<&SyntaxNode> {
    let mut result = Vec::new();
    let mut pending = vec![root];
    while let Some(node) = pending.pop() {
        if !matches!(node.metadata(), SyntaxMetadata::None) {
            result.push(node);
        }
        pending.extend(node.children().iter().rev());
    }
    result
}
pub fn record_bytes() -> usize {
    std::mem::size_of::<Record>()
}

fn fixture_name(value: &str) -> Option<&'static str> {
    Some(match value {
        "mixed-10kb" => "mixed-10kb",
        "mixed-100kb" => "mixed-100kb",
        "mixed-1mb" => "mixed-1mb",
        "mixed-10mb" => "mixed-10mb",
        "single-line" => "single-line",
        "metadata-dense" => "metadata-dense",
        "metadata-scalars" => "metadata-scalars",
        "deep-single" => "deep-single",
        "deep-wide" => "deep-wide",
        _ => return None,
    })
}
pub fn cpu_arguments(args: &[String]) -> Result<(&'static str, Route, usize), &'static str> {
    if args.len() != 4 || args[2] != "optimized" {
        return Err("metadata CPU arguments differ");
    }
    let fixture = fixture_name(&args[0]).ok_or("metadata fixture differs")?;
    let route = Route::parse(&args[1])?;
    let repeat: usize = args[3]
        .parse()
        .map_err(|_| "metadata batch is not an integer")?;
    if repeat.to_string() != args[3] || batch(fixture, route) != Some(repeat) {
        return Err("metadata CPU fixed batch differs");
    }
    Ok((fixture, route, repeat))
}
pub fn request_arguments(args: &[String]) -> Result<&'static str, &'static str> {
    if args.len() != 3 || args[1] != "optimized" || args[2] != "1" {
        return Err("metadata requests arguments differ");
    }
    fixture_name(&args[0]).ok_or("metadata fixture differs")
}
pub struct SourceProof {
    pub bytes: usize,
    pub source: u64,
    pub events: wire::EventProof,
    pub tree: u64,
    pub shape: Shape,
}
impl SourceProof {
    pub fn new(
        source: &str,
        inputs: &[ProfileMetadataInput<'_>],
    ) -> Result<Self, Box<dyn std::error::Error>> {
        use mdedit_core::Document;
        use mdedit_markdown::{MarkdownDialect, MarkdownParser, PulldownCmarkParser};
        let doc = Document::new(source)?;
        let tree = PulldownCmarkParser.parse(&doc.snapshot(), &MarkdownDialect::obsidian());
        let shape = shape(inputs);
        let selected = selected_nodes(tree.root());
        if selected.len() != shape.count || node_fingerprint(selected) != shape.fingerprint {
            return Err("metadata default-tree proof differs".into());
        }
        let mut td = wire::Digest::new();
        write!(td, "{:?}", tree.root())?;
        let mut sd = wire::Digest::new();
        sd.write_str(source)?;
        Ok(Self {
            bytes: source.len(),
            source: sd.0,
            events: wire::event_proof(source),
            tree: td.0,
            shape,
        })
    }
    pub fn header(
        &self,
        kind: &str,
        run: &str,
        fixture: &str,
        route: &str,
        repeat: usize,
        expected: (usize, u64),
    ) -> String {
        let (count, fingerprint) = expected;
        format!(
            "{kind},1,{run},{},{fixture},{route},optimized,{repeat},{},{},{},{},{},{},{},{},{},{count},{fingerprint},{},{},{},{},{},{},{}",
            std::process::id(),
            self.bytes,
            self.source,
            self.events.options,
            self.events.events,
            self.events.ends,
            self.events.digest,
            self.tree,
            self.shape.count,
            self.shape.fingerprint,
            self.shape.input_census[0],
            self.shape.input_census[1],
            self.shape.input_census[2],
            self.shape.input_census[3],
            self.shape.boxed,
            self.shape.text_bytes,
            record_bytes()
        )
    }
}
