//! Owned private link text, with no shared storage or public type change.
use pulldown_cmark::CowStr;
use std::fmt;

#[derive(Clone)]
pub(crate) enum MetadataText {
    Inline { bytes: [u8; 15], len: u8 },
    Heap(Box<str>),
}
impl MetadataText {
    pub(crate) fn from_cow(value: CowStr<'_>, inline: bool) -> Self {
        if inline && value.len() <= 15 {
            let mut bytes = [0; 15];
            let len = value.len();
            bytes[..len].copy_from_slice(value.as_bytes());
            Self::Inline {
                bytes,
                len: len as u8,
            }
        } else {
            // The baseline retains the original CowStr→String conversion;
            // conversion to boxed text is a shared representation adapter.
            Self::Heap(value.into_string().into_boxed_str())
        }
    }
    pub(crate) fn as_str(&self) -> &str {
        match self {
            Self::Inline { bytes, len } => {
                std::str::from_utf8(&bytes[..usize::from(*len)]).expect("copied valid UTF8")
            }
            Self::Heap(value) => value,
        }
    }
    #[cfg(feature = "parse-allocation-profiling")]
    pub(crate) fn storage_capacity(&self) -> usize {
        match self {
            Self::Inline { .. } => 15,
            Self::Heap(value) => value.len(),
        }
    }
    #[cfg(any(
        feature = "parse-allocation-profiling",
        feature = "payload-diagnostics"
    ))]
    pub(crate) fn census(&self) -> [usize; 4] {
        match self {
            Self::Inline { len, .. } => [usize::from(*len != 0), 0, usize::from(*len), 0],
            Self::Heap(value) => [0, usize::from(!value.is_empty()), 0, value.len()],
        }
    }
}
impl From<String> for MetadataText {
    fn from(value: String) -> Self {
        Self::Heap(value.into_boxed_str())
    }
}
impl PartialEq for MetadataText {
    fn eq(&self, other: &Self) -> bool {
        self.as_str() == other.as_str()
    }
}
impl Eq for MetadataText {}
impl fmt::Debug for MetadataText {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        fmt::Debug::fmt(self.as_str(), f)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use pulldown_cmark::CowStr;

    #[test]
    fn utf8_boundaries_nul_ownership_clone_and_debug_are_value_based() {
        for input in [
            "",
            "a",
            "\0",
            "123456789012345",
            "1234567890123456",
            "한글🙂abcde",
            "한글🙂abcdex",
            "a\r\n&b",
        ] {
            let (inline, heap) = {
                let source = input.to_owned();
                (
                    MetadataText::from_cow(CowStr::Borrowed(&source), true),
                    MetadataText::from_cow(CowStr::Borrowed(&source), false),
                )
            };
            assert_eq!(inline.as_str(), input);
            assert_eq!(heap.as_str(), input);
            assert_eq!(inline, heap);
            assert_eq!(inline.clone(), heap.clone());
            assert_eq!(format!("{inline:?}"), format!("{input:?}"));
            assert_eq!(format!("{inline:?}"), format!("{heap:?}"));
            assert_eq!(
                matches!(inline, MetadataText::Inline { .. }),
                input.len() <= 15
            );
        }
        #[cfg(target_pointer_width = "64")]
        {
            assert_eq!(size_of::<MetadataText>(), 24);
            assert_eq!(size_of::<crate::SyntaxLinkMetadata>(), 80);
            assert_eq!(size_of::<crate::SyntaxMetadata>(), 88);
            assert_eq!(size_of::<crate::SyntaxNode>(), 48);
        }
    }

    #[test]
    fn boxed_and_upstream_inline_inputs_remain_owned() {
        for value in [
            CowStr::from('한'),
            CowStr::Boxed("short".into()),
            CowStr::Boxed("long boxed value beyond fifteen bytes".into()),
        ] {
            let expected = value.to_string();
            let actual = MetadataText::from_cow(value, true);
            assert_eq!(actual.as_str(), expected);
            assert_eq!(actual.clone().as_str(), expected);
        }
    }

    #[test]
    fn upstream_inline_links_borrow_destinations_but_already_own_titles() {
        use pulldown_cmark::{Event, Options, Parser, Tag};
        let mut links = 0;
        for event in Parser::new_ext(
            "[a](note \"title\") ![b](image \"caption\")",
            Options::empty(),
        ) {
            if let Event::Start(
                Tag::Link {
                    dest_url, title, ..
                }
                | Tag::Image {
                    dest_url, title, ..
                },
            ) = event
            {
                assert!(matches!(dest_url, CowStr::Borrowed(_)));
                assert!(matches!(title, CowStr::Boxed(_)));
                links += 1;
            }
        }
        assert_eq!(links, 2);
    }
}
