//! Feature-only counter-free constructor kernel and separate growth census.
use crate::{MarkdownDialect, pulldown::options_for};

pub fn constructor(source: &str, dialect: MarkdownDialect) {
    drop(std::hint::black_box(pulldown_cmark::Parser::new_ext(
        source,
        options_for(dialect),
    )));
}

#[cfg(feature = "copy-diagnostics")]
pub fn growth(source: &str, dialect: MarkdownDialect) -> pulldown_cmark::GrowthProfile {
    pulldown_cmark::Parser::new_ext(source, options_for(dialect)).mdedit_growth_profile()
}
