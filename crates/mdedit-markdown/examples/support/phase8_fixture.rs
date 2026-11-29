//! Shared, byte-identical Phase 8 corpus for pipeline and parser-kernel tools.
#[derive(Clone, Copy)]
pub(crate) enum Fixture {
    Mixed(&'static str, usize),
    SingleLine,
    MetadataDense,
}
impl Fixture {
    pub(crate) fn from_name(name: &str) -> Option<Self> {
        Some(match name {
            "mixed-10kb" => Self::Mixed("mixed-10kb", 10_000),
            "mixed-100kb" => Self::Mixed("mixed-100kb", 100_000),
            "mixed-1mb" => Self::Mixed("mixed-1mb", 1_000_000),
            "mixed-10mb" => Self::Mixed("mixed-10mb", 10_000_000),
            "single-line" => Self::SingleLine,
            "metadata-dense" => Self::MetadataDense,
            _ => return None,
        })
    }
    pub(crate) fn name(self) -> &'static str {
        match self {
            Self::Mixed(name, _) => name,
            Self::SingleLine => "single-line",
            Self::MetadataDense => "metadata-dense",
        }
    }
    pub(crate) fn source(self) -> String {
        match self {
            Self::SingleLine => "a한🙂".repeat(333_333) + "a",
            Self::MetadataDense => "[^a]".repeat(250_000) + "\n\n[^a]: x\n",
            Self::Mixed(_, bytes) => {
                let stanza = "# Profiling heading\r\n\r\nPlain **bold** and *emphasis* with 한글🙂 [[note]].\r\n\r\n- [ ] task\r\n- item\r\n\r\n> [!note] Title\r\n> body **text**\r\n\r\n| A | B |\r\n| - | - |\r\n| 1 | 2 |\r\n\r\n$$\r\nx^2 + y^2\r\n$$\r\n\r\n```rust\r\nlet n = 42;\r\n```\r\n\r\n---\r\n\r\n";
                let mut source = stanza.repeat(bytes / stanza.len());
                source.extend(std::iter::repeat_n(' ', bytes - source.len()));
                source
            }
        }
    }
}
