//! Owned reference text with link kind carried by the existing storage tag.
use crate::{SyntaxLinkType, metadata_text::MetadataText};
use std::fmt;

#[derive(Clone)]
pub(crate) enum MetadataReference {
    Inline {
        bytes: [u8; 15],
        len: u8,
        kind: SyntaxLinkType,
    },
    InlineLink(Box<str>),
    Reference(Box<str>),
    ReferenceUnknown(Box<str>),
    Collapsed(Box<str>),
    CollapsedUnknown(Box<str>),
    Shortcut(Box<str>),
    ShortcutUnknown(Box<str>),
    Autolink(Box<str>),
    Email(Box<str>),
    WikiLink(Box<str>),
    WikiAlias(Box<str>),
}
impl MetadataReference {
    #[cfg(feature = "payload-diagnostics")]
    pub(crate) const fn empty(kind: SyntaxLinkType) -> Self {
        Self::Inline {
            bytes: [0; 15],
            len: 0,
            kind,
        }
    }
    pub(crate) fn new(kind: SyntaxLinkType, value: MetadataText) -> Self {
        match value {
            MetadataText::Inline { bytes, len } => Self::Inline { bytes, len, kind },
            MetadataText::Heap(value) => match kind {
                SyntaxLinkType::Inline => Self::InlineLink(value),
                SyntaxLinkType::Reference => Self::Reference(value),
                SyntaxLinkType::ReferenceUnknown => Self::ReferenceUnknown(value),
                SyntaxLinkType::Collapsed => Self::Collapsed(value),
                SyntaxLinkType::CollapsedUnknown => Self::CollapsedUnknown(value),
                SyntaxLinkType::Shortcut => Self::Shortcut(value),
                SyntaxLinkType::ShortcutUnknown => Self::ShortcutUnknown(value),
                SyntaxLinkType::Autolink => Self::Autolink(value),
                SyntaxLinkType::Email => Self::Email(value),
                SyntaxLinkType::WikiLink { has_alias: false } => Self::WikiLink(value),
                SyntaxLinkType::WikiLink { has_alias: true } => Self::WikiAlias(value),
            },
        }
    }
    pub(crate) const fn kind(&self) -> SyntaxLinkType {
        match self {
            Self::Inline { kind, .. } => *kind,
            Self::InlineLink(_) => SyntaxLinkType::Inline,
            Self::Reference(_) => SyntaxLinkType::Reference,
            Self::ReferenceUnknown(_) => SyntaxLinkType::ReferenceUnknown,
            Self::Collapsed(_) => SyntaxLinkType::Collapsed,
            Self::CollapsedUnknown(_) => SyntaxLinkType::CollapsedUnknown,
            Self::Shortcut(_) => SyntaxLinkType::Shortcut,
            Self::ShortcutUnknown(_) => SyntaxLinkType::ShortcutUnknown,
            Self::Autolink(_) => SyntaxLinkType::Autolink,
            Self::Email(_) => SyntaxLinkType::Email,
            Self::WikiLink(_) => SyntaxLinkType::WikiLink { has_alias: false },
            Self::WikiAlias(_) => SyntaxLinkType::WikiLink { has_alias: true },
        }
    }
    pub(crate) fn as_str(&self) -> &str {
        match self {
            Self::Inline { bytes, len, .. } => {
                std::str::from_utf8(&bytes[..usize::from(*len)]).expect("copied valid UTF8")
            }
            Self::InlineLink(v)
            | Self::Reference(v)
            | Self::ReferenceUnknown(v)
            | Self::Collapsed(v)
            | Self::CollapsedUnknown(v)
            | Self::Shortcut(v)
            | Self::ShortcutUnknown(v)
            | Self::Autolink(v)
            | Self::Email(v)
            | Self::WikiLink(v)
            | Self::WikiAlias(v) => v,
        }
    }
    #[cfg(any(
        feature = "payload-diagnostics",
        feature = "parse-allocation-profiling"
    ))]
    pub(crate) fn census(&self) -> [usize; 4] {
        let len = self.as_str().len();
        if matches!(self, Self::Inline { .. }) {
            [usize::from(len != 0), 0, len, 0]
        } else {
            [0, usize::from(len != 0), 0, len]
        }
    }
}
impl PartialEq for MetadataReference {
    fn eq(&self, other: &Self) -> bool {
        self.kind() == other.kind() && self.as_str() == other.as_str()
    }
}
impl Eq for MetadataReference {}
impl fmt::Debug for MetadataReference {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        fmt::Debug::fmt(self.as_str(), f)
    }
}
