use crate::{
    SyntaxBlockQuoteKind as Quote, SyntaxCodeBlockKind as Code, SyntaxMetadata,
    SyntaxMetadataBlockKind as Block,
};

// Only finite scalar/empty values are shared. Nonempty public Strings and
// vectors retain independent ownership. Reserved empty capacity is disposable,
// just as it is for the original empty heading representation.
static VALUES: [SyntaxMetadata; 20] = [
    SyntaxMetadata::None,
    SyntaxMetadata::Heading {
        id: None,
        classes: Vec::new(),
        attributes: Vec::new(),
    },
    SyntaxMetadata::BlockQuote { kind: None },
    SyntaxMetadata::List { start: None },
    SyntaxMetadata::List { start: Some(1) },
    SyntaxMetadata::BlockQuote {
        kind: Some(Quote::Note),
    },
    SyntaxMetadata::BlockQuote {
        kind: Some(Quote::Tip),
    },
    SyntaxMetadata::BlockQuote {
        kind: Some(Quote::Important),
    },
    SyntaxMetadata::BlockQuote {
        kind: Some(Quote::Warning),
    },
    SyntaxMetadata::BlockQuote {
        kind: Some(Quote::Caution),
    },
    SyntaxMetadata::CodeBlock {
        kind: Code::Indented,
    },
    SyntaxMetadata::CodeBlock {
        kind: Code::Fenced {
            info: String::new(),
        },
    },
    SyntaxMetadata::MetadataBlock { kind: Block::Yaml },
    SyntaxMetadata::MetadataBlock {
        kind: Block::Pluses,
    },
    SyntaxMetadata::InlineCode {
        content: String::new(),
    },
    SyntaxMetadata::InlineMath {
        content: String::new(),
    },
    SyntaxMetadata::DisplayMath {
        content: String::new(),
    },
    SyntaxMetadata::FootnoteDefinition {
        label: String::new(),
    },
    SyntaxMetadata::FootnoteReference {
        label: String::new(),
    },
    SyntaxMetadata::Table {
        alignments: Vec::new(),
    },
];

// The tag still fits in SyntaxNode's original alignment padding.
#[derive(Clone, Copy, PartialEq, Eq)]
pub(crate) enum CommonMetadata {
    None,
    Heading,
    BlockQuote,
    List,
    OrderedOne,
    Note,
    Tip,
    Important,
    Warning,
    Caution,
    Indented,
    FencedEmpty,
    Yaml,
    Pluses,
    InlineCodeEmpty,
    InlineMathEmpty,
    DisplayMathEmpty,
    FootnoteDefinitionEmpty,
    FootnoteReferenceEmpty,
    TableEmpty,
}
impl CommonMetadata {
    pub(crate) const fn from_quote(kind: Option<Quote>) -> Self {
        match kind {
            None => Self::BlockQuote,
            Some(Quote::Note) => Self::Note,
            Some(Quote::Tip) => Self::Tip,
            Some(Quote::Important) => Self::Important,
            Some(Quote::Warning) => Self::Warning,
            Some(Quote::Caution) => Self::Caution,
        }
    }

    pub(super) fn classify(metadata: &SyntaxMetadata) -> Self {
        match metadata {
            SyntaxMetadata::Heading {
                id: None,
                classes,
                attributes,
            } if classes.is_empty() && attributes.is_empty() => Self::Heading,
            SyntaxMetadata::BlockQuote { kind } => Self::from_quote(*kind),
            SyntaxMetadata::List { start: None } => Self::List,
            SyntaxMetadata::List { start: Some(1) } => Self::OrderedOne,
            SyntaxMetadata::CodeBlock {
                kind: Code::Indented,
            } => Self::Indented,
            SyntaxMetadata::CodeBlock {
                kind: Code::Fenced { info },
            } if info.is_empty() => Self::FencedEmpty,
            SyntaxMetadata::MetadataBlock { kind: Block::Yaml } => Self::Yaml,
            SyntaxMetadata::MetadataBlock {
                kind: Block::Pluses,
            } => Self::Pluses,
            SyntaxMetadata::InlineCode { content } if content.is_empty() => Self::InlineCodeEmpty,
            SyntaxMetadata::InlineMath { content } if content.is_empty() => Self::InlineMathEmpty,
            SyntaxMetadata::DisplayMath { content } if content.is_empty() => Self::DisplayMathEmpty,
            SyntaxMetadata::FootnoteDefinition { label } if label.is_empty() => {
                Self::FootnoteDefinitionEmpty
            }
            SyntaxMetadata::FootnoteReference { label } if label.is_empty() => {
                Self::FootnoteReferenceEmpty
            }
            SyntaxMetadata::Table { alignments } if alignments.is_empty() => Self::TableEmpty,
            _ => Self::None,
        }
    }
    pub(super) const fn value(self) -> &'static SyntaxMetadata {
        &VALUES[self as usize]
    }
}
