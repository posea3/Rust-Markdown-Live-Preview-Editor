//! Opt-in aggregate diagnostics; absent from the normal parser.
use std::sync::{
    atomic::{AtomicU64, Ordering},
    Arc, Mutex,
};
use std::time::Instant;

#[derive(Clone, Copy)]
pub(crate) enum Stage {
    InitTotal,
    InitSetup,
    BlockScan,
    LineScan,
    EventNext,
    InlinePass1,
    Emphasis,
    EmitEvent,
}
const NAMES: [&str; 8] = [
    "init_total",
    "init_setup",
    "block_scan",
    "line_scan",
    "event_next",
    "inline_pass1",
    "emphasis",
    "emit_event",
];
#[derive(Clone, Copy, Default)]
struct Metric {
    ns: u128,
    calls: u64,
}
struct State {
    metrics: [Metric; 8],
    start: Instant,
    decode_started: bool,
    exhausted: bool,
}
struct Inner {
    call: u64,
    state: Mutex<State>,
}

fn emit(
    call: u64,
    segment: &str,
    metrics: &[Metric; 8],
    indices: std::ops::Range<usize>,
    status: &str,
) {
    for index in indices {
        eprintln!(
            "parser-metric,{},{},{},{}",
            call, NAMES[index], metrics[index].ns, metrics[index].calls
        );
    }
    eprintln!("parser-end,{},{},{}", call, segment, status);
}
impl Drop for Inner {
    fn drop(&mut self) {
        let state = self
            .state
            .get_mut()
            .expect("diagnostic mutex was not poisoned");
        if state.decode_started {
            emit(
                self.call,
                "decode",
                &state.metrics,
                4..8,
                if state.exhausted {
                    "complete"
                } else {
                    "dropped"
                },
            );
        }
    }
}
#[derive(Clone)]
pub(crate) struct Profile(Arc<Inner>);
impl Profile {
    pub(crate) fn new() -> Self {
        static NEXT: AtomicU64 = AtomicU64::new(1);
        let call = NEXT.fetch_add(1, Ordering::Relaxed);
        eprintln!("parser-begin,{},init", call);
        Self(Arc::new(Inner {
            call,
            state: Mutex::new(State {
                metrics: [Metric::default(); 8],
                start: Instant::now(),
                decode_started: false,
                exhausted: false,
            }),
        }))
    }
    pub(crate) fn timer(&self, stage: Stage) -> Timer {
        Timer {
            profile: self.clone(),
            stage,
            start: Instant::now(),
        }
    }
    pub(crate) fn scan_mode(&self, vector_preferred: bool) {
        eprintln!(
            "parser-mode,{},{}",
            self.0.call,
            if vector_preferred {
                "vector_preferred"
            } else {
                "scalar"
            }
        );
    }
    pub(crate) fn finish_init(&self) {
        let metrics = {
            let mut state = self
                .0
                .state
                .lock()
                .expect("diagnostic mutex was not poisoned");
            state.metrics[Stage::InitTotal as usize] = Metric {
                ns: state.start.elapsed().as_nanos(),
                calls: 1,
            };
            state.metrics
        };
        emit(self.0.call, "init", &metrics, 0..4, "complete");
    }
    pub(crate) fn begin_decode(&self) {
        let first = {
            let mut state = self
                .0
                .state
                .lock()
                .expect("diagnostic mutex was not poisoned");
            let first = !state.decode_started;
            state.decode_started = true;
            first
        };
        if first {
            eprintln!("parser-begin,{},decode", self.0.call);
        }
    }
    pub(crate) fn exhausted(&self) {
        self.0
            .state
            .lock()
            .expect("diagnostic mutex was not poisoned")
            .exhausted = true;
    }
}
pub(crate) struct Timer {
    profile: Profile,
    stage: Stage,
    start: Instant,
}
impl Drop for Timer {
    fn drop(&mut self) {
        let ns = self.start.elapsed().as_nanos();
        let mut state = self
            .profile
            .0
            .state
            .lock()
            .expect("diagnostic mutex was not poisoned");
        let metric = &mut state.metrics[self.stage as usize];
        metric.ns += ns;
        metric.calls = metric.calls.saturating_add(1);
    }
}
