//! Optional per-parse string conversion attribution; never a global observer.
use pulldown_cmark::CowStr;
use stats_alloc::{INSTRUMENTED_SYSTEM, Stats};
use std::cell::Cell;

#[derive(Clone, Copy)]
pub(super) enum Field {
    Heading,
    FencedInfo,
    FootnoteDefinition,
    InlineCode,
    InlineMath,
    DisplayMath,
    FootnoteReference,
    LinkDestination,
    LinkTitle,
    LinkReference,
    ImageDestination,
    ImageTitle,
    ImageReference,
}
const FIELDS: [&str; 13] = [
    "heading",
    "fenced_info",
    "footnote_definition",
    "inline_code",
    "inline_math",
    "display_math",
    "footnote_reference",
    "link_destination",
    "link_title",
    "link_reference",
    "image_destination",
    "image_title",
    "image_reference",
];
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(super) enum Representation {
    Borrowed,
    Inlined,
    Boxed,
}
const REPRESENTATIONS: [&str; 3] = ["borrowed", "inlined", "boxed"];
pub(super) struct Description {
    pub representation: Representation,
    bytes: usize,
}
pub(super) fn describe(value: &CowStr<'_>) -> Description {
    Description {
        representation: match value {
            CowStr::Borrowed(_) => Representation::Borrowed,
            CowStr::Inlined(_) => Representation::Inlined,
            CowStr::Boxed(_) => Representation::Boxed,
        },
        bytes: value.len(),
    }
}
#[derive(Clone, Copy, Default)]
pub(super) struct Metric {
    pub calls: usize,
    pub input_bytes: usize,
    pub output_capacity: usize,
    pub requests: Stats,
}
pub(super) struct Counters {
    cells: [Cell<Metric>; 39],
}
impl Default for Counters {
    fn default() -> Self {
        Self {
            cells: std::array::from_fn(|_| Cell::new(Metric::default())),
        }
    }
}
impl Counters {
    pub fn requests(&self) -> Stats {
        self.cells.iter().fold(Stats::default(), |sum, cell| {
            super::allocation::add_counts(sum, cell.get().requests)
        })
    }
    #[cfg(test)]
    pub fn get(&self, field: Field, representation: Representation) -> Metric {
        self.cells[field as usize * 3 + representation as usize].get()
    }
    pub fn nonzero_cells(&self) -> usize {
        self.cells
            .iter()
            .filter(|cell| cell.get().calls != 0)
            .count()
    }
    pub fn emit(&self, call: u64) {
        eprintln!("ownership-begin,{call},{}", self.nonzero_cells());
        for (index, cell) in self.cells.iter().enumerate() {
            let metric = cell.get();
            if metric.calls == 0 {
                continue;
            }
            let r = metric.requests;
            eprintln!(
                "ownership-metric,{call},{},{},{},{},{},{},{},{},{},{},{}",
                FIELDS[index / 3],
                REPRESENTATIONS[index % 3],
                metric.calls,
                metric.input_bytes,
                metric.output_capacity,
                r.allocations,
                r.deallocations,
                r.reallocations,
                r.bytes_allocated,
                r.bytes_deallocated,
                r.bytes_reallocated
            );
        }
        eprintln!("ownership-end,{call},complete");
    }
}
pub(super) trait OutputCapacity {
    fn output_capacity(&self) -> usize;
}
impl OutputCapacity for String {
    fn output_capacity(&self) -> usize {
        self.capacity()
    }
}
impl OutputCapacity for crate::metadata_text::MetadataText {
    fn output_capacity(&self) -> usize {
        self.storage_capacity()
    }
}
pub(super) fn measure<T: OutputCapacity>(
    profile: Option<&Counters>,
    field: Field,
    input: Description,
    work: impl FnOnce() -> T,
) -> T {
    let Some(profile) = profile else {
        return work();
    };
    let before = INSTRUMENTED_SYSTEM.stats();
    let result = work();
    let requests = INSTRUMENTED_SYSTEM.stats() - before;
    let cell = &profile.cells[field as usize * 3 + input.representation as usize];
    let mut metric = cell.get();
    metric.calls += 1;
    metric.input_bytes += input.bytes;
    // Capacity includes the fixed15-byte inline storage for private link text;
    // it is not a heap-byte metric. The separate storage census distinguishes it.
    metric.output_capacity += result.output_capacity();
    metric.requests = super::allocation::add_counts(metric.requests, requests);
    cell.set(metric);
    result
}
