//! Explicit post-call consumption prevents diagnostic String tail calls.
use pulldown_cmark::CowStr;

pub fn profile_copy_leaf_string_input<'a>(value: &CowStr<'a>) -> CowStr<'a> {
    match value {
        CowStr::Borrowed(value) => CowStr::Borrowed(value),
        CowStr::Boxed(value) => CowStr::Boxed(value.clone()),
        CowStr::Inlined(value) => CowStr::Inlined(*value),
    }
}

#[cfg(any(test, feature = "leaf-string-stack-labels"))]
#[inline(always)]
pub(super) fn convert<'a>(value: CowStr<'a>, work: impl FnOnce(CowStr<'a>) -> String) -> String {
    match value {
        value @ CowStr::Borrowed(_) => leaf_string_borrowed(value, work),
        value @ CowStr::Inlined(_) => leaf_string_inlined(value, work),
        value @ CowStr::Boxed(_) => leaf_string_boxed(value, work),
    }
}

#[cfg(any(test, feature = "leaf-string-stack-labels"))]
macro_rules! boundary {
    ($name:ident, $marker:expr) => {
        #[inline(never)]
        fn $name<'a>(value: CowStr<'a>, work: impl FnOnce(CowStr<'a>) -> String) -> String {
            let result = work(value);
            // Diagnostic feature only: the call must return to this frame.
            #[cfg(feature = "leaf-string-stack-labels")]
            // Distinct markers also prevent identical-code folding from
            // assigning all three input kinds to one sampled symbol.
            std::hint::black_box(($marker, &result));
            result
        }
    };
}
#[cfg(any(test, feature = "leaf-string-stack-labels"))]
boundary!(leaf_string_borrowed, 0_u8);
#[cfg(any(test, feature = "leaf-string-stack-labels"))]
boundary!(leaf_string_inlined, 1_u8);
#[cfg(any(test, feature = "leaf-string-stack-labels"))]
boundary!(leaf_string_boxed, 2_u8);

#[cfg(test)]
mod tests {
    use pulldown_cmark::{CowStr, InlineStr};
    use std::cell::Cell;

    #[test]
    fn kind_boundaries_execute_production_conversion_once_without_cloning() {
        for value in [
            CowStr::Borrowed("한🙂"),
            CowStr::Inlined(InlineStr::try_from("한🙂").unwrap()),
            CowStr::Boxed("한🙂".to_owned().into_boxed_str()),
        ] {
            let pointer = if let CowStr::Boxed(value) = &value {
                Some(value.as_ptr())
            } else {
                None
            };
            let calls = Cell::new(0);
            let result = super::convert(value, |value| {
                calls.set(calls.get() + 1);
                value.into_string()
            });
            assert_eq!(calls.get(), 1);
            assert_eq!(result, "한🙂");
            if let Some(pointer) = pointer {
                assert_eq!(pointer, result.as_ptr());
            }
        }
    }
}
