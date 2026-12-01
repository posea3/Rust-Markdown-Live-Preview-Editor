use super::*;
use std::{hint::black_box, time::Instant};

#[test]
#[ignore = "manual release-only constructor wall-time diagnostic"]
fn tag_payload_latency_kernel() {
    assert!(
        !cfg!(debug_assertions),
        "run this diagnostic with --release"
    );
    assert!(
        !cfg!(feature = "parse-allocation-profiling"),
        "counter-free kernel required"
    );
    const N: usize = 200_000;
    for round in 0..10 {
        for position in 0..4 {
            let case = (round + position) % 4;
            let range = TextRange::empty(TextSize::ZERO);
            let start = Instant::now();
            for _ in 0..N {
                let tag = match black_box(case) {
                    0 => Tag::Heading {
                        level: HeadingLevel::H2,
                        id: None,
                        classes: vec![],
                        attrs: vec![],
                    },
                    1 => Tag::BlockQuote(None),
                    2 => Tag::List(None),
                    _ => Tag::BlockQuote(Some(BlockQuoteKind::Note)),
                };
                drop(black_box(node_from_tag(
                    tag,
                    range,
                    #[cfg(feature = "parse-allocation-profiling")]
                    None,
                )));
            }
            let ns = start.elapsed().as_nanos();
            println!("ctor,{round},{position},{case},{N},{ns}");
        }
    }
}
