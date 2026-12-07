/// Profiling can select the full source preparation path. Normal hosts have no
/// runtime policy field or environment lookup.
#[derive(Clone, Copy)]
pub(crate) struct Policy {
    #[cfg(any(test, feature = "native-host-profiling"))]
    baseline: bool,
}
impl Policy {
    pub(crate) fn current() -> Self {
        #[cfg(feature = "native-host-profiling")]
        if crate::native_profile::baseline_first_refresh() {
            return Self::baseline();
        }
        Self::optimized()
    }
    pub(crate) const fn optimized() -> Self {
        Self {
            #[cfg(any(test, feature = "native-host-profiling"))]
            baseline: false,
        }
    }
    #[cfg(any(test, feature = "native-host-profiling"))]
    pub(crate) const fn baseline() -> Self {
        Self { baseline: true }
    }
    #[inline]
    pub(crate) const fn is_baseline(self) -> bool {
        #[cfg(any(test, feature = "native-host-profiling"))]
        {
            self.baseline
        }
        #[cfg(not(any(test, feature = "native-host-profiling")))]
        {
            false
        }
    }
}
