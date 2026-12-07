use super::{Config, ScopeStack};
use mdedit_core::source_text_profile::{self, SourceTextStats};
use mdedit_live::cost_profile::{self, WorkStats};
use std::{
    cell::RefCell,
    io::{self, Write},
    time::Instant,
};

#[derive(Clone, Copy, Debug, Default)]
pub(crate) struct AllocationCounts {
    pub(crate) allocations: u64,
    pub(crate) deallocations: u64,
    pub(crate) reallocations: u64,
    pub(crate) bytes_allocated: u64,
    pub(crate) bytes_deallocated: u64,
    pub(crate) bytes_reallocated: i64,
}
impl AllocationCounts {
    fn snapshot() -> Self {
        #[cfg(feature = "edit-cost-allocation-profiling")]
        {
            let counts = stats_alloc::INSTRUMENTED_SYSTEM.stats();
            Self {
                allocations: counts.allocations as u64,
                deallocations: counts.deallocations as u64,
                reallocations: counts.reallocations as u64,
                bytes_allocated: counts.bytes_allocated as u64,
                bytes_deallocated: counts.bytes_deallocated as u64,
                bytes_reallocated: counts.bytes_reallocated as i64,
            }
        }
        #[cfg(not(feature = "edit-cost-allocation-profiling"))]
        {
            Self::default()
        }
    }
    fn delta(self, before: Self) -> Self {
        Self {
            allocations: self
                .allocations
                .checked_sub(before.allocations)
                .expect("allocation counter reset"),
            deallocations: self
                .deallocations
                .checked_sub(before.deallocations)
                .expect("deallocation counter reset"),
            reallocations: self
                .reallocations
                .checked_sub(before.reallocations)
                .expect("reallocation counter reset"),
            bytes_allocated: self
                .bytes_allocated
                .checked_sub(before.bytes_allocated)
                .expect("allocated bytes reset"),
            bytes_deallocated: self
                .bytes_deallocated
                .checked_sub(before.bytes_deallocated)
                .expect("deallocated bytes reset"),
            bytes_reallocated: self
                .bytes_reallocated
                .checked_sub(before.bytes_reallocated)
                .expect("reallocation byte counter overflow"),
        }
    }
}

#[derive(Clone, Copy, Debug, Default)]
pub(crate) struct Record {
    pub(crate) seq: u64,
    pub(crate) parent: u64,
    pub(crate) stage: &'static str,
    pub(crate) wall_ns: u64,
    pub(crate) source: SourceTextStats,
    pub(crate) work: WorkStats,
    pub(crate) markdown: mdedit_markdown::cost_profile::WorkStats,
    pub(crate) allocation: AllocationCounts,
}

struct State {
    run_id: String,
    stages: bool,
    pipe: bool,
    enabled: bool,
    kind: &'static str,
    sample: u32,
    stack: ScopeStack,
    records: [Record; 128],
    count: usize,
}
impl State {
    fn new(run_id: String, stages: bool, pipe: bool) -> Self {
        Self {
            run_id,
            stages,
            pipe,
            enabled: false,
            kind: "control",
            sample: 0,
            stack: ScopeStack::default(),
            records: [Record::default(); 128],
            count: 0,
        }
    }
    fn boundary(&self, point: &str, seq: u64, parent: u64, stage: &str) {
        if !self.pipe {
            return;
        }
        writeln!(
            io::stdout().lock(),
            "{point},3,{},{seq},{parent},{stage},{},{}",
            self.run_id,
            self.kind,
            self.sample
        )
        .expect("write owned boundary");
        io::stdout().flush().expect("flush owned boundary");
        let mut ack = String::new();
        io::stdin()
            .read_line(&mut ack)
            .expect("read owned acknowledgement");
        super::validate_ack(&ack, &self.run_id, seq, point)
            .expect("edit-cost acknowledgement differs");
    }
}
thread_local! { static ACTIVE:RefCell<Option<State>>=const {RefCell::new(None)}; }

struct ObserverStack {
    scopes: [Option<Scope>; 16],
    depth: usize,
}
thread_local! { static PROJECTION_SCOPES:RefCell<ObserverStack>=const {RefCell::new(ObserverStack {scopes:[const {None};16],depth:0})}; }
pub(crate) fn projection_observer(stage: &'static str, begin: bool) {
    let stage = match stage {
        "validation" => "projection.validation",
        "source_text" => "projection.source_text",
        "owner_index" => "projection.owner_index",
        "reveal_grouping" => "projection.reveal_grouping",
        "reveal_materialize" => "projection.reveal_materialize",
        "conceal_spans" => "projection.conceal_spans",
        "structural_padding" => "projection.structural_padding",
        "builtin_candidates" => "projection.builtin_candidates",
        "extension_candidates" => "projection.extension_candidates",
        "normalize_ownership" => "projection.normalize_ownership",
        "shadow_filter" => "projection.shadow_filter",
        "overlap_check" => "projection.overlap_check",
        "map" => "projection.map",
        "materialize" => "projection.materialize",
        "project_blocks" => "projection.project_blocks",
        "project_styles" => "projection.project_styles",
        "project_widgets" => "projection.project_widgets",
        "caret.prepare" | "caret.materialize" | "caret.compact" | "reveal.btree"
        | "reveal.assign" | "reveal.sort" | "reveal.collect" => stage,
        "parse.source_text"
        | "parse.parser_init"
        | "parse.stream_build"
        | "parse.source_drop"
        | "scan.validation"
        | "scan.source_text"
        | "scan.protected_ranges"
        | "scan.scanner.0"
        | "scan.comments"
        | "scan.wikilinks"
        | "scan.highlights"
        | "scan.callouts"
        | "scan.block_ids"
        | "scan.candidate_filter.0"
        | "scan.pending_sort"
        | "scan.conflict_merge"
        | "scan.final_sort" => stage,
        _ => panic!("unknown projection diagnostic stage"),
    };
    if begin {
        let scope = Scope::new(stage);
        PROJECTION_SCOPES.with_borrow_mut(|stack| {
            assert!(
                stack.depth < stack.scopes.len(),
                "projection observer depth exceeded"
            );
            let depth = stack.depth;
            stack.scopes[depth] = Some(scope);
            stack.depth += 1;
        });
    } else {
        let scope = PROJECTION_SCOPES.with_borrow_mut(|stack| {
            assert!(stack.depth > 0, "projection observer end without begin");
            stack.depth -= 1;
            stack.scopes[stack.depth]
                .take()
                .expect("open observer scope")
        });
        if let Some(ticket) = &scope.0 {
            assert_eq!(ticket.stage, stage, "projection observer scope order");
        }
        drop(scope);
    }
}

pub(super) fn install(config: &Config) {
    ACTIVE.with_borrow_mut(|active| {
        assert!(active.is_none(), "capture already installed");
        *active = Some(State::new(config.run_id.clone(), config.stages, true));
    });
}
pub(super) fn context(kind: &'static str, sample: u32) {
    ACTIVE.with_borrow_mut(|active| {
        let state = active.as_mut().expect("installed capture");
        assert_eq!(state.stack.depth, 0, "unfinished measured root");
        assert_eq!(state.count, 0, "undrained measured records");
        state.kind = kind;
        state.sample = sample;
        state.enabled = true;
    });
}

struct Ticket {
    seq: u64,
    parent: u64,
    stage: &'static str,
    start: Instant,
    source: SourceTextStats,
    work: WorkStats,
    markdown: mdedit_markdown::cost_profile::WorkStats,
    allocation: AllocationCounts,
}

pub(crate) struct Scope(Option<Ticket>);

impl Scope {
    pub(crate) fn new(stage: &'static str) -> Self {
        let ticket = ACTIVE.with_borrow_mut(|active| {
            let state = active.as_mut()?;
            let root = matches!(
                stage,
                "control_empty" | "control_busy" | "control_heap" | "flatten" | "edit_total"
            );
            if !state.enabled || (!state.stages && !root) {
                return None;
            }
            let seq = state.stack.last.checked_add(1).expect("scope id overflow");
            let parent = state.stack.begin(seq).expect("bounded scope begin");
            state.boundary("BEGIN", seq, parent, stage);
            let source = source_text_profile::snapshot();
            let work = cost_profile::work_snapshot();
            let markdown = mdedit_markdown::cost_profile::snapshot();
            let allocation = AllocationCounts::snapshot();
            Some(Ticket {
                seq,
                parent,
                stage,
                start: Instant::now(),
                source,
                work,
                markdown,
                allocation,
            })
        });
        Self(ticket)
    }
}

impl Drop for Scope {
    fn drop(&mut self) {
        if let Some(ticket) = self.0.take() {
            let wall_ns =
                u64::try_from(ticket.start.elapsed().as_nanos()).expect("elapsed counter overflow");
            let allocation = AllocationCounts::snapshot().delta(ticket.allocation);
            let source = source_text_profile::snapshot()
                .checked_delta_since(ticket.source)
                .expect("source counter epoch/reset/overflow");
            let work = cost_profile::work_snapshot()
                .checked_delta_since(ticket.work)
                .expect("work counter epoch/reset/overflow");
            let markdown = mdedit_markdown::cost_profile::snapshot()
                .checked_delta_since(ticket.markdown)
                .expect("markdown counter epoch/reset/overflow");
            ACTIVE.with_borrow_mut(|active| {
                let state = active.as_mut().expect("active measured scope");
                state.stack.end(ticket.seq).expect("ordered scope end");
                assert!(
                    state.count < state.records.len(),
                    "record capacity exceeded"
                );
                state.records[state.count] = Record {
                    seq: ticket.seq,
                    parent: ticket.parent,
                    stage: ticket.stage,
                    wall_ns,
                    source,
                    work,
                    markdown,
                    allocation,
                };
                state.count += 1;
                state.boundary("END", ticket.seq, ticket.parent, ticket.stage);
            });
        }
    }
}

pub(crate) fn measure<T>(stage: &'static str, work: impl FnOnce() -> T) -> T {
    let _scope = Scope::new(stage);
    work()
}

pub(super) fn finish_root() {
    ACTIVE.with_borrow_mut(|active| {
        let state = active.as_mut().expect("installed capture");
        assert_eq!(state.stack.depth, 0, "unfinished measured scopes");
        state.enabled = false;
        state.records[..state.count].sort_unstable_by_key(|record| record.seq);
        let mut output = io::stdout().lock();
        for record in &state.records[..state.count] {
            let a = record.allocation;
            let s = record.source;
            write!(
                output,
                "ROW,3,{},{},{},{},{},{},{}",
                state.run_id,
                record.seq,
                record.parent,
                state.kind,
                state.sample,
                record.stage,
                record.wall_ns
            )
            .expect("write record identity");
            write!(
                output,
                ",{},{},{},{},{},{}",
                a.allocations,
                a.deallocations,
                a.reallocations,
                a.bytes_allocated,
                a.bytes_deallocated,
                a.bytes_reallocated
            )
            .expect("write allocation counters");
            write!(
                output,
                ",{},{},{},{},{},{}",
                s.calls,
                s.input_bytes,
                s.chunks,
                s.wall_ns,
                s.generation,
                u8::from(s.overflowed)
            )
            .expect("write source counters");
            let w = record.work;
            write!(
                output,
                ",{},{},{},{},{},{},{},{}",
                w.generation,
                w.grapheme_passes,
                w.grapheme_bytes,
                w.boundary_emits,
                w.owner_queries,
                w.reveal_groups,
                w.reveal_slots,
                u8::from(w.overflowed)
            )
            .expect("write traversal counters");
            let m = record.markdown;
            writeln!(
                output,
                ",{},{},{},{},{},{},{},{}",
                w.inline_groups,
                m.generation,
                m.parse_events,
                m.parse_nodes,
                m.scan_candidates,
                m.scan_accepted,
                m.scan_match_slots,
                u8::from(m.overflowed)
            )
            .expect("write markdown counters");
        }
        output.flush().expect("flush deferred records");
        state.count = 0;
    });
}

pub(super) fn uninstall() {
    ACTIVE.with_borrow_mut(|active| {
        let state = active.take().expect("installed capture");
        assert_eq!(state.stack.depth, 0);
        assert_eq!(state.count, 0);
    });
}

#[cfg(test)]
pub(crate) fn test_capture<T>(stages: bool, work: impl FnOnce() -> T) -> (T, Vec<Record>) {
    source_text_profile::reset();
    ACTIVE.with_borrow_mut(|active| {
        assert!(active.is_none());
        let mut state = State::new("0123456789abcdef0123456789abcdef".into(), stages, false);
        state.enabled = true;
        *active = Some(state);
    });
    let result = work();
    let mut records = ACTIVE.with_borrow_mut(|active| {
        let state = active.take().unwrap();
        assert_eq!(state.stack.depth, 0);
        state.records[..state.count].to_vec()
    });
    records.sort_unstable_by_key(|record| record.seq);
    (result, records)
}
