//! One inline delimiter fits the existing24-byte field; wider groups own slices.
use mdedit_markdown::DelimiterSpan;
use std::{
    fmt,
    ops::{Deref, DerefMut},
};

#[derive(Clone)]
#[repr(u8)]
pub(super) enum DelimiterStorage {
    One(DelimiterSpan),
    Many(Box<[DelimiterSpan]>),
}
impl DelimiterStorage {
    #[cfg(feature = "cost-profiling")]
    pub(super) fn capacity(&self) -> usize {
        match self {
            Self::One(_) => 0,
            Self::Many(values) => values.len(),
        }
    }
    #[cfg(feature = "cost-profiling")]
    pub(super) fn is_inline(&self) -> bool {
        matches!(self, Self::One(_))
    }
}
impl From<Vec<DelimiterSpan>> for DelimiterStorage {
    fn from(values: Vec<DelimiterSpan>) -> Self {
        Self::Many(values.into_boxed_slice())
    }
}
impl Deref for DelimiterStorage {
    type Target = [DelimiterSpan];
    fn deref(&self) -> &Self::Target {
        match self {
            Self::One(value) => std::slice::from_ref(value),
            Self::Many(values) => values,
        }
    }
}
impl DerefMut for DelimiterStorage {
    fn deref_mut(&mut self) -> &mut Self::Target {
        match self {
            Self::One(value) => std::slice::from_mut(value),
            Self::Many(values) => values,
        }
    }
}
impl<'a> IntoIterator for &'a DelimiterStorage {
    type Item = &'a DelimiterSpan;
    type IntoIter = std::slice::Iter<'a, DelimiterSpan>;
    fn into_iter(self) -> Self::IntoIter {
        self.iter()
    }
}
impl PartialEq for DelimiterStorage {
    fn eq(&self, other: &Self) -> bool {
        self.deref() == other.deref()
    }
}
impl Eq for DelimiterStorage {}
impl fmt::Debug for DelimiterStorage {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        fmt::Debug::fmt(self.deref(), f)
    }
}
