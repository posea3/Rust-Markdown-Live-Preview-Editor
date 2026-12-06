//! Shared, byte-identical Phase 8 corpus for pipeline and parser-kernel tools.
#[derive(Clone, Copy)]
pub(crate) enum Fixture {
    Mixed(&'static str, usize),
    SingleLine,
    MetadataDense,
    MetadataScalars,
    DeepSingle,
    DeepWide,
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
            "metadata-scalars" => Self::MetadataScalars,
            "deep-single" => Self::DeepSingle,
            "deep-wide" => Self::DeepWide,
            _ => return None,
        })
    }
    pub(crate) fn name(self) -> &'static str {
        match self {
            Self::Mixed(name, _) => name,
            Self::SingleLine => "single-line",
            Self::MetadataDense => "metadata-dense",
            Self::MetadataScalars => "metadata-scalars",
            Self::DeepSingle => "deep-single",
            Self::DeepWide => "deep-wide",
        }
    }
    pub(crate) fn source(self) -> String {
        match self {
            Self::SingleLine => "a한🙂".repeat(333_333) + "a",
            Self::MetadataDense => "[^a]".repeat(250_000) + "\n\n[^a]: x\n",
            Self::MetadataScalars => padded(
                "1. item\n\noutside\n\n```\nbody\n```\n\n    indented\n\noutside\n\n> [!NOTE]\n> alert\n\noutside\n\n",
            ),
            Self::DeepSingle => padded(&format!("{}text\n\noutside\n\n", "> ".repeat(12))),
            Self::DeepWide => padded(&format!(
                "{}a **b** c *d* e [f](note) g `h` i $j$\n\noutside\n\n",
                "> ".repeat(12)
            )),
            Self::Mixed(_, bytes) => {
                let stanza = "# Profiling heading\r\n\r\nPlain **bold** and *emphasis* with 한글🙂 [[note]].\r\n\r\n- [ ] task\r\n- item\r\n\r\n> [!note] Title\r\n> body **text**\r\n\r\n| A | B |\r\n| - | - |\r\n| 1 | 2 |\r\n\r\n$$\r\nx^2 + y^2\r\n$$\r\n\r\n```rust\r\nlet n = 42;\r\n```\r\n\r\n---\r\n\r\n";
                let mut source = stanza.repeat(bytes / stanza.len());
                source.extend(std::iter::repeat_n(' ', bytes - source.len()));
                source
            }
        }
    }
}
fn padded(stanza: &str) -> String {
    let mut source = stanza.repeat(1_000_000 / stanza.len());
    source.extend(std::iter::repeat_n(' ', 1_000_000 - source.len()));
    source
}

#[cfg(test)]
mod payload_tests {
    use super::*;
    #[test]
    fn owned_payload_families_are_fixed_megabyte_sources() {
        for (name, digest) in [
            ("metadata-scalars", 13_093_739_464_081_912_405_u64),
            ("deep-single", 17_458_143_016_544_949_631),
            ("deep-wide", 6_096_538_394_494_865_189),
        ] {
            let fixture = Fixture::from_name(name).expect("payload fixture missing");
            assert_eq!(fixture.name(), name);
            assert_eq!(fixture.source().len(), 1_000_000);
            assert_eq!(
                fixture
                    .source()
                    .bytes()
                    .fold(0xcbf29ce484222325_u64, |hash, byte| (hash
                        ^ u64::from(byte))
                    .wrapping_mul(0x100000001b3)),
                digest
            );
        }
    }
}
