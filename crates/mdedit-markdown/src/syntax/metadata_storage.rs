use crate::SyntaxMetadata;

static EMPTY_HEADING: SyntaxMetadata = SyntaxMetadata::Heading {
    id: None,
    classes: Vec::new(),
    attributes: Vec::new(),
};
static PLAIN_QUOTE: SyntaxMetadata = SyntaxMetadata::BlockQuote { kind: None };
static UNORDERED_LIST: SyntaxMetadata = SyntaxMetadata::List { start: None };

// A tag fits in SyntaxNode's existing alignment padding. Keep nonempty and
// uncommon metadata independently owned, and classify values rather than kinds.
#[derive(Clone, Copy, PartialEq, Eq)]
pub(super) enum CommonMetadata {
    None,
    Heading,
    BlockQuote,
    List,
}

impl CommonMetadata {
    pub(super) fn classify(metadata: &SyntaxMetadata) -> Self {
        match metadata {
            SyntaxMetadata::Heading {
                id: None,
                classes,
                attributes,
            } if classes.is_empty() && attributes.is_empty() => Self::Heading,
            SyntaxMetadata::BlockQuote { kind: None } => Self::BlockQuote,
            SyntaxMetadata::List { start: None } => Self::List,
            _ => Self::None,
        }
    }

    pub(super) const fn value(self) -> &'static SyntaxMetadata {
        match self {
            Self::None => &SyntaxMetadata::None,
            Self::Heading => &EMPTY_HEADING,
            Self::BlockQuote => &PLAIN_QUOTE,
            Self::List => &UNORDERED_LIST,
        }
    }
}
