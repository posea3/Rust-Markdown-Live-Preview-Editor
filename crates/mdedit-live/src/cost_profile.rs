//! Optional synchronous, thread-local projection stage observer.
//! Callbacks run inside diagnostic work; total-mode hosts should install none.
//! This does not provide CPU or allocation counters by itself.
use std::cell::Cell;
pub type Observer = fn(&'static str, bool);
thread_local! {static OBSERVER:Cell<Option<Observer>>=const {Cell::new(None)};}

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
