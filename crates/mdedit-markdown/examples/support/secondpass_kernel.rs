//! Frozen diagnostic support; event proofs are computed outside measured work.
use pulldown_cmark::{Event, Options, Parser};
use std::fmt::{self, Write as _};

pub fn options() -> Options {
    Options::ENABLE_TABLES
        | Options::ENABLE_FOOTNOTES
        | Options::ENABLE_STRIKETHROUGH
        | Options::ENABLE_TASKLISTS
        | Options::ENABLE_GFM
        | Options::ENABLE_MATH
        | Options::ENABLE_WIKILINKS
        | Options::ENABLE_YAML_STYLE_METADATA_BLOCKS
        | Options::ENABLE_PLUSES_DELIMITED_METADATA_BLOCKS
}

pub struct Digest(pub u64);
impl Digest {
    pub fn new() -> Self {
        Self(0xcbf29ce484222325)
    }
}
impl fmt::Write for Digest {
    fn write_str(&mut self, value: &str) -> fmt::Result {
        for byte in value.bytes() {
            self.0 = (self.0 ^ u64::from(byte)).wrapping_mul(0x100000001b3);
        }
        Ok(())
    }
}
pub struct EventProof {
    pub options: u32,
    pub events: u64,
    pub ends: u64,
    pub digest: u64,
}
pub fn event_proof(source: &str) -> EventProof {
    let mut result = EventProof {
        options: options().bits(),
        events: 0,
        ends: 0,
        digest: 0,
    };
    let mut digest = Digest::new();
    for (event, range) in Parser::new_ext(source, options()).into_offset_iter() {
        result.events += 1;
        result.ends += u64::from(matches!(event, Event::End(_)));
        write!(digest, "{event:?}@{range:?}").expect("FNV writer is infallible");
    }
    result.digest = digest.0;
    result
}
pub fn run_id() -> Result<String, Box<dyn std::error::Error>> {
    let run = std::env::var("MDEDIT_COPY_RUN_ID")?;
    if run.len() != 32
        || !run
            .bytes()
            .all(|b| b.is_ascii_digit() || (b'a'..=b'f').contains(&b))
    {
        return Err("second-pass run identity differs".into());
    }
    Ok(run)
}
pub fn ack(expected: &str) -> Result<(), Box<dyn std::error::Error>> {
    let mut line = String::new();
    std::io::stdin().read_line(&mut line)?;
    if line != format!("{expected}\n") && line != format!("{expected}\r\n") {
        return Err("second-pass ACK differs".into());
    }
    Ok(())
}
