//! Optional thread-local actual-streaming work and coarse scope observation.
use std::cell::Cell;
pub type Observer = fn(&'static str, bool);
thread_local! {static OBSERVER:Cell<Option<Observer>>=const{Cell::new(None)};static BASELINE:Cell<bool>=const{Cell::new(false)};}
pub fn set_observer(observer: Option<Observer>) -> Option<Observer> {
    OBSERVER.replace(observer)
}
#[must_use]
pub fn is_baseline() -> bool {
    BASELINE.get()
}
pub fn with_baseline<T>(baseline: bool, work: impl FnOnce() -> T) -> T {
    struct Restore(bool);
    impl Drop for Restore {
        fn drop(&mut self) {
            BASELINE.set(self.0);
        }
    }
    let _restore = Restore(BASELINE.replace(baseline));
    work()
}
#[must_use]
pub fn is_parser_baseline() -> bool {
    pulldown_cmark::mdedit_storage::is_baseline()
}
pub fn with_parser_baseline<T>(baseline: bool, work: impl FnOnce() -> T) -> T {
    pulldown_cmark::mdedit_storage::with_baseline(baseline, work)
}
thread_local! { static TEXT_BASELINE: Cell<bool> = const { Cell::new(false) }; }
#[must_use]
pub fn is_text_baseline() -> bool {
    TEXT_BASELINE.get()
}
pub fn with_text_baseline<T>(baseline: bool, work: impl FnOnce() -> T) -> T {
    struct Restore(bool);
    impl Drop for Restore {
        fn drop(&mut self) {
            TEXT_BASELINE.set(self.0);
        }
    }
    let _restore = Restore(TEXT_BASELINE.replace(baseline));
    work()
}
pub(crate) struct Scope {
    observer: Option<Observer>,
    stage: &'static str,
}
impl Scope {
    pub(crate) fn new(stage: &'static str) -> Self {
        let observer = OBSERVER.get();
        if let Some(f) = observer {
            f(stage, true)
        }
        Self { observer, stage }
    }
}
impl Drop for Scope {
    fn drop(&mut self) {
        if let Some(f) = self.observer {
            f(self.stage, false)
        }
    }
}
pub(crate) fn measure<T>(stage: &'static str, work: impl FnOnce() -> T) -> T {
    let _scope = Scope::new(stage);
    work()
}
#[derive(Clone, Copy, Default, Debug, PartialEq, Eq)]
pub struct WorkStats {
    pub generation: u64,
    pub parse_events: u64,
    pub parse_nodes: u64,
    pub scan_candidates: u64,
    pub scan_accepted: u64,
    pub scan_match_slots: u64,
    pub overflowed: bool,
}
thread_local! {static WORK:Cell<WorkStats>=const{Cell::new(WorkStats{generation:0,parse_events:0,parse_nodes:0,scan_candidates:0,scan_accepted:0,scan_match_slots:0,overflowed:false})};}
#[must_use]
pub fn snapshot() -> WorkStats {
    WORK.get()
}
pub fn reset() {
    let generation = WORK.get().generation.checked_add(1);
    WORK.set(WorkStats {
        generation: generation.unwrap_or(u64::MAX),
        overflowed: generation.is_none(),
        ..WorkStats::default()
    });
}
impl WorkStats {
    #[must_use]
    pub fn checked_delta_since(self, before: Self) -> Option<Self> {
        if self.overflowed || before.overflowed || self.generation != before.generation {
            return None;
        }
        Some(Self {
            generation: self.generation,
            parse_events: self.parse_events.checked_sub(before.parse_events)?,
            parse_nodes: self.parse_nodes.checked_sub(before.parse_nodes)?,
            scan_candidates: self.scan_candidates.checked_sub(before.scan_candidates)?,
            scan_accepted: self.scan_accepted.checked_sub(before.scan_accepted)?,
            scan_match_slots: self.scan_match_slots.checked_sub(before.scan_match_slots)?,
            overflowed: false,
        })
    }
}
fn add(target: &mut u64, value: usize, overflowed: &mut bool) {
    if let Ok(value) = u64::try_from(value)
        && let Some(sum) = target.checked_add(value)
    {
        *target = sum
    } else {
        *overflowed = true
    }
}
pub(crate) fn candidates(count: usize) {
    let mut s = WORK.get();
    add(&mut s.scan_candidates, count, &mut s.overflowed);
    WORK.set(s);
}
pub(crate) fn accepted(count: usize, slots: usize) {
    let mut s = WORK.get();
    add(&mut s.scan_accepted, count, &mut s.overflowed);
    add(&mut s.scan_match_slots, slots, &mut s.overflowed);
    WORK.set(s);
}
/// Nodes constructed by the builder before any fallback, including its root.
pub(crate) struct ParseWork {
    pub(crate) events: usize,
    pub(crate) nodes: usize,
}
impl Drop for ParseWork {
    fn drop(&mut self) {
        let mut s = WORK.get();
        add(&mut s.parse_events, self.events, &mut s.overflowed);
        add(&mut s.parse_nodes, self.nodes, &mut s.overflowed);
        WORK.set(s);
    }
}
