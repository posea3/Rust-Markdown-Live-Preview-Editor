//! Opt-in logical TreeIndex request counts. These are not physical loads/stores.
use std::cell::Cell;

/// Logical requests through the private tree's shared/mutable index operators.
/// The counter itself can prevent compiler coalescing; timings from this feature
/// are diagnostic only. Default builds contain no counter fields or operations.
#[derive(Clone, Copy, Debug, Default, Eq, PartialEq)]
pub struct NodeAccessProfile {
    pub shared: u64,
    pub mutable: u64,
    pub overflowed: bool,
}

#[derive(Clone, Default)]
pub(crate) struct Counters {
    shared: Cell<u64>,
    mutable: Cell<u64>,
    overflowed: Cell<bool>,
}
impl Counters {
    fn increment(&self, value: &Cell<u64>) {
        if let Some(next) = value.get().checked_add(1) {
            value.set(next);
        } else {
            self.overflowed.set(true);
        }
    }
    pub(crate) fn record_shared(&self) {
        self.increment(&self.shared);
    }
    pub(crate) fn record_mutable(&self) {
        self.increment(&self.mutable);
    }
    pub(crate) fn snapshot(&self) -> NodeAccessProfile {
        NodeAccessProfile {
            shared: self.shared.get(),
            mutable: self.mutable.get(),
            overflowed: self.overflowed.get(),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn counters_saturate_report_overflow_and_clone_independently() {
        let first = Counters::default();
        first.record_shared();
        first.record_mutable();
        let cloned = first.clone();
        cloned.record_shared();
        assert_eq!(
            first.snapshot(),
            NodeAccessProfile {
                shared: 1,
                mutable: 1,
                overflowed: false
            }
        );
        assert_eq!(cloned.snapshot().shared, 2);
        first.shared.set(u64::MAX);
        first.record_shared();
        assert_eq!(first.snapshot().shared, u64::MAX);
        assert!(first.snapshot().overflowed);
        assert!(!cloned.snapshot().overflowed);
    }
}
