use std::borrow::Cow;

#[derive(Clone, Copy)]
pub(crate) struct Policy {
    #[cfg(any(test, feature = "native-host-profiling"))]
    baseline: bool,
}
impl Policy {
    pub(crate) fn current() -> Self {
        #[cfg(feature = "native-host-profiling")]
        if crate::native_profile::baseline_anchor_layout() {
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

pub(crate) fn reservation_source<'a>(
    cached: &'a mut Option<String>,
    policy: Policy,
    load: impl FnOnce() -> String,
) -> Cow<'a, str> {
    if policy.is_baseline() {
        Cow::Owned(load())
    } else {
        Cow::Borrowed(cached.get_or_insert_with(load))
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::cell::Cell;

    #[test]
    fn reservation_source_is_lazy_and_ends_with_one_collection() {
        let calls = Cell::new(0);
        let mut cached = None;
        let load = || {
            calls.set(calls.get() + 1);
            "한🙂\r\n".to_owned()
        };
        assert_eq!(calls.get(), 0);
        assert_eq!(
            reservation_source(&mut cached, Policy::optimized(), load).as_ref(),
            "한🙂\r\n"
        );
        assert_eq!(
            reservation_source(&mut cached, Policy::optimized(), load).as_ref(),
            "한🙂\r\n"
        );
        assert_eq!(calls.get(), 1);
        let mut next_collection = None;
        assert_eq!(
            reservation_source(&mut next_collection, Policy::optimized(), || {
                calls.set(calls.get() + 1);
                "edited".into()
            })
            .as_ref(),
            "edited"
        );
        assert_eq!(calls.get(), 2);
        let mut uncached = None;
        for _ in 0..2 {
            let _ = reservation_source(&mut uncached, Policy::baseline(), load);
        }
        assert!(uncached.is_none());
        assert_eq!(calls.get(), 4);
    }
}
