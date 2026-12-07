//! Optional scoped legacy-storage policy for matched allocation experiments.
use std::cell::Cell;

thread_local! { static BASELINE: Cell<bool> = const { Cell::new(false) }; }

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
