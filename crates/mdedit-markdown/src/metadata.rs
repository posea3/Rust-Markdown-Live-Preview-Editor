use crate::metadata_reference::MetadataReference;
use crate::metadata_text::MetadataText;

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct SyntaxAttribute {
    name: String,
    value: Option<String>,
}

impl SyntaxAttribute {
    #[cfg(feature = "payload-diagnostics")]
    pub(crate) fn profile_strings(&self) -> (&String, Option<&String>) {
        (&self.name, self.value.as_ref())
    }
    #[must_use]
    pub fn name(&self) -> &str {
        &self.name
    }

    #[must_use]
    pub fn value(&self) -> Option<&str> {
        self.value.as_deref()
    }

    pub(crate) fn new(name: String, value: Option<String>) -> Self {
        Self { name, value }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum SyntaxBlockQuoteKind {
    Note,
    Tip,
    Important,
    Warning,
    Caution,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum SyntaxCodeBlockKind {
    Indented,
    Fenced { info: String },
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum SyntaxTableAlignment {
    None,
    Left,
    Center,
    Right,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum SyntaxLinkType {
    Inline,
    Reference,
    ReferenceUnknown,
    Collapsed,
    CollapsedUnknown,
    Shortcut,
    ShortcutUnknown,
    Autolink,
    Email,
    WikiLink { has_alias: bool },
}

#[derive(Clone, PartialEq, Eq)]
pub struct SyntaxLinkMetadata {
    destination: MetadataText,
    title: MetadataText,
    reference: MetadataReference,
}

impl SyntaxLinkMetadata {
    #[must_use]
    pub const fn kind(&self) -> SyntaxLinkType {
        self.reference.kind()
    }

    #[must_use]
    pub fn destination(&self) -> &str {
        self.destination.as_str()
    }

    #[must_use]
    pub fn title(&self) -> &str {
        self.title.as_str()
    }

    #[must_use]
    pub fn reference(&self) -> &str {
        self.reference.as_str()
    }

    pub(crate) fn new(
        kind: SyntaxLinkType,
        destination: impl Into<MetadataText>,
        title: impl Into<MetadataText>,
        reference: impl Into<MetadataText>,
    ) -> Self {
        Self {
            destination: destination.into(),
            title: title.into(),
            reference: MetadataReference::new(kind, reference.into()),
        }
    }

    #[cfg(any(
        feature = "parse-allocation-profiling",
        feature = "payload-diagnostics"
    ))]
    pub(crate) fn text_census(&self) -> [usize; 4] {
        let mut result = [0; 4];
        for counts in [
            self.destination.census(),
            self.title.census(),
            self.reference.census(),
        ] {
            for (slot, count) in result.iter_mut().zip(counts) {
                *slot += count;
            }
        }
        result
    }
}

impl std::fmt::Debug for SyntaxLinkMetadata {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.debug_struct("SyntaxLinkMetadata")
            .field("kind", &self.kind())
            .field("destination", &self.destination)
            .field("title", &self.title)
            .field("reference", &self.reference)
            .finish()
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum SyntaxMetadataBlockKind {
    Yaml,
    Pluses,
}

#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub enum SyntaxMetadata {
    #[default]
    None,
    Heading {
        id: Option<String>,
        classes: Vec<String>,
        attributes: Vec<SyntaxAttribute>,
    },
    BlockQuote {
        kind: Option<SyntaxBlockQuoteKind>,
    },
    CodeBlock {
        kind: SyntaxCodeBlockKind,
    },
    List {
        start: Option<u64>,
    },
    FootnoteDefinition {
        label: String,
    },
    Table {
        alignments: Vec<SyntaxTableAlignment>,
    },
    Link(SyntaxLinkMetadata),
    Image(SyntaxLinkMetadata),
    MetadataBlock {
        kind: SyntaxMetadataBlockKind,
    },
    InlineCode {
        content: String,
    },
    InlineMath {
        content: String,
    },
    DisplayMath {
        content: String,
    },
    FootnoteReference {
        label: String,
    },
}

#[cfg(test)]
mod packed_reference_tests {
    use super::*;
    use pulldown_cmark::CowStr;

    #[test]
    fn production_link_storage_keeps_values_and_const_kind_in_packed_layout() {
        if cfg!(target_pointer_width = "64") {
            assert_eq!(size_of::<SyntaxLinkMetadata>(), 72);
            assert_eq!(size_of::<SyntaxMetadata>(), 80);
        }
        const fn kind(value: &SyntaxLinkMetadata) -> SyntaxLinkType {
            value.kind()
        }
        for expected_kind in [
            SyntaxLinkType::Inline,
            SyntaxLinkType::Reference,
            SyntaxLinkType::ReferenceUnknown,
            SyntaxLinkType::Collapsed,
            SyntaxLinkType::CollapsedUnknown,
            SyntaxLinkType::Shortcut,
            SyntaxLinkType::ShortcutUnknown,
            SyntaxLinkType::Autolink,
            SyntaxLinkType::Email,
            SyntaxLinkType::WikiLink { has_alias: false },
            SyntaxLinkType::WikiLink { has_alias: true },
        ] {
            for text in [
                "",
                "\0",
                "한🙂",
                "123456789012345",
                "1234567890123456",
                "긴 한글🙂 reference beyond fifteen bytes",
            ] {
                let source = text.to_owned();
                let value = SyntaxLinkMetadata::new(
                    expected_kind,
                    MetadataText::from_cow(CowStr::Borrowed("destination"), true),
                    MetadataText::from_cow(CowStr::Borrowed("title"), true),
                    MetadataText::from_cow(CowStr::Borrowed(&source), true),
                );
                drop(source);
                assert_eq!(kind(&value), expected_kind);
                assert_eq!(value.reference(), text);
                assert_eq!(value.destination(), "destination");
                assert_eq!(value.title(), "title");
                assert_eq!(
                    format!("{value:?}"),
                    format!(
                        "SyntaxLinkMetadata {{ kind: {expected_kind:?}, destination: \"destination\", title: \"title\", reference: {text:?} }}"
                    )
                );
                let clone = value.clone();
                assert_eq!(clone, value);
                if !text.is_empty() {
                    assert_ne!(clone.reference().as_ptr(), value.reference().as_ptr());
                }
                drop(value);
                assert_eq!(clone.reference(), text);
            }
        }
    }
}
