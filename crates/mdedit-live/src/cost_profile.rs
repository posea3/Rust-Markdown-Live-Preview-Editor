//! Optional synchronous, thread-local projection stage observer.
//! Callbacks run inside diagnostic work; total-mode hosts should install none.
//! This does not provide CPU or allocation counters by itself.
use std::cell::Cell;
pub type Observer = fn(&'static str, bool);
thread_local! {static OBSERVER:Cell<Option<Observer>>=const {Cell::new(None)};}
thread_local! {static BASELINE:Cell<bool>=const {Cell::new(false)};}
thread_local! {static TRAVERSAL_BASELINE:Cell<bool>=const {Cell::new(false)};}
thread_local! {static DETAIL:Cell<Option<Observer>>=const {Cell::new(None)};}
thread_local! {static GROUP_BASELINE:Cell<bool>=const {Cell::new(false)};}

/// PR38 heap-per-group policy; independent of earlier traversal references.
pub fn with_group_baseline<T>(baseline: bool, work: impl FnOnce() -> T) -> T {
    struct Restore(bool);
    impl Drop for Restore {
        fn drop(&mut self) {
            GROUP_BASELINE.set(self.0);
        }
    }
    let _restore = Restore(GROUP_BASELINE.replace(baseline));
    work()
}
#[must_use]
pub fn is_group_baseline() -> bool {
    is_traversal_baseline() || GROUP_BASELINE.get()
}

/// PR37 traversal reference, independent of the older whole-path reference.
pub fn with_traversal_baseline<T>(baseline: bool, work: impl FnOnce() -> T) -> T {
    struct Restore(bool);
    impl Drop for Restore {
        fn drop(&mut self) {
            TRAVERSAL_BASELINE.set(self.0);
        }
    }
    let _restore = Restore(TRAVERSAL_BASELINE.replace(baseline));
    work()
}
#[must_use]
pub fn is_traversal_baseline() -> bool {
    BASELINE.get() || TRAVERSAL_BASELINE.get()
}

pub fn set_detail_observer(observer: Option<Observer>) -> Option<Observer> {
    DETAIL.replace(observer)
}
pub(crate) struct DetailScope {
    _scope: StageScope,
}
impl DetailScope {
    pub(crate) fn new(stage: &'static str) -> Self {
        let observer = DETAIL.get();
        if let Some(observer) = observer {
            observer(stage, true);
        }
        Self {
            _scope: StageScope { observer, stage },
        }
    }
}

/// Logical visits and requested delimiter slots, not physical heap usage.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct WorkStats {
    pub generation: u64,
    pub grapheme_passes: u64,
    pub grapheme_bytes: u64,
    pub boundary_emits: u64,
    pub owner_queries: u64,
    pub reveal_groups: u64,
    pub reveal_slots: u64,
    pub inline_groups: u64,
    pub overflowed: bool,
}
thread_local! {static WORK:Cell<WorkStats>=const {Cell::new(WorkStats {
    generation:0,grapheme_passes:0,grapheme_bytes:0,boundary_emits:0,
    owner_queries:0,reveal_groups:0,reveal_slots:0,inline_groups:0,overflowed:false,
})};}
impl WorkStats {
    #[must_use]
    pub fn checked_delta_since(self, before: Self) -> Option<Self> {
        if self.overflowed || before.overflowed || self.generation != before.generation {
            return None;
        }
        Some(Self {
            generation: self.generation,
            grapheme_passes: self.grapheme_passes.checked_sub(before.grapheme_passes)?,
            grapheme_bytes: self.grapheme_bytes.checked_sub(before.grapheme_bytes)?,
            boundary_emits: self.boundary_emits.checked_sub(before.boundary_emits)?,
            owner_queries: self.owner_queries.checked_sub(before.owner_queries)?,
            reveal_groups: self.reveal_groups.checked_sub(before.reveal_groups)?,
            reveal_slots: self.reveal_slots.checked_sub(before.reveal_slots)?,
            inline_groups: self.inline_groups.checked_sub(before.inline_groups)?,
            overflowed: false,
        })
    }
}
#[must_use]
pub fn work_snapshot() -> WorkStats {
    WORK.get()
}
pub fn reset_work() {
    let generation = WORK.get().generation.checked_add(1);
    WORK.set(WorkStats {
        generation: generation.unwrap_or(u64::MAX),
        overflowed: generation.is_none(),
        ..WorkStats::default()
    });
}
fn add(target: &mut u64, value: usize, overflowed: &mut bool) {
    if let Ok(value) = u64::try_from(value)
        && let Some(sum) = target.checked_add(value)
    {
        *target = sum;
    } else {
        *overflowed = true;
    }
}
pub(crate) fn record_grapheme(bytes: usize, emits: usize) {
    let mut s = WORK.get();
    add(&mut s.grapheme_passes, 1, &mut s.overflowed);
    add(&mut s.grapheme_bytes, bytes, &mut s.overflowed);
    add(&mut s.boundary_emits, emits, &mut s.overflowed);
    WORK.set(s);
}
pub(crate) fn record_grouping(queries: usize, groups: usize, slots: usize) {
    let mut s = WORK.get();
    add(&mut s.owner_queries, queries, &mut s.overflowed);
    add(&mut s.reveal_groups, groups, &mut s.overflowed);
    add(&mut s.reveal_slots, slots, &mut s.overflowed);
    WORK.set(s);
}

pub(crate) fn record_inline_groups(count: usize) {
    let mut s = WORK.get();
    add(&mut s.inline_groups, count, &mut s.overflowed);
    WORK.set(s);
}

/// Diagnostic reference policy on this thread only. Normal builds have no
/// policy lookup. Nested calls and unwinding restore their caller's policy.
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
pub fn is_baseline() -> bool {
    BASELINE.get()
}

/// Replace on the current thread, outside any measured build. Return the old
/// observer so a caller can restore it. The callback must not recurse into a
/// projection build or replace the observer while a stage is open.
pub fn set_observer(observer: Option<Observer>) -> Option<Observer> {
    OBSERVER.replace(observer)
}

pub(crate) struct StageScope {
    observer: Option<Observer>,
    stage: &'static str,
}
impl StageScope {
    pub(crate) fn new(stage: &'static str) -> Self {
        let observer = OBSERVER.get();
        if let Some(observer) = observer {
            observer(stage, true);
        }
        Self { observer, stage }
    }
}
impl Drop for StageScope {
    fn drop(&mut self) {
        if let Some(observer) = self.observer {
            observer(self.stage, false);
        }
    }
}
