//! Independent scalar/dispatch traces, including callback skip and break rules.
use super::*;

#[test]
fn dispatch_matches_scalar_for_all_bytes_options_offsets_skips_and_breaks() {
    let bytes = (0..=255_u8).cycle().take(512).collect::<Vec<_>>();
    for bits in 0..16 {
        let mut options = Options::empty();
        for (index, flag) in [
            Options::ENABLE_MATH,
            Options::ENABLE_TABLES,
            Options::ENABLE_STRIKETHROUGH,
            Options::ENABLE_SMART_PUNCTUATION,
        ]
        .into_iter()
        .enumerate()
        {
            if bits & (1 << index) != 0 {
                options.insert(flag);
            }
        }
        let lut = create_lut(&options);
        #[cfg(all(target_arch = "x86_64", feature = "simd"))]
        let scalar = &lut.scalar;
        #[cfg(not(all(target_arch = "x86_64", feature = "simd")))]
        let scalar = &lut;
        for offset in 0..32 {
            for skip in [0, 1, 15, 31] {
                for stop in [1, 3, usize::MAX] {
                    let mut actual = Vec::new();
                    let result = iterate_special_bytes(&lut, &bytes, offset, |ix, byte| {
                        actual.push((ix, byte));
                        if actual.len() == stop {
                            LoopInstruction::BreakAtWith(ix, Some(byte))
                        } else {
                            LoopInstruction::ContinueAndSkip(skip)
                        }
                    });
                    let mut expected = Vec::new();
                    let expected_result =
                        scalar_iterate_special_bytes(scalar, &bytes, offset, |ix, byte| {
                            expected.push((ix, byte));
                            if expected.len() == stop {
                                LoopInstruction::BreakAtWith(ix, Some(byte))
                            } else {
                                LoopInstruction::ContinueAndSkip(skip)
                            }
                        });
                    assert_eq!(
                        result, expected_result,
                        "options={bits}, offset={offset}, skip={skip}, stop={stop}"
                    );
                    assert_eq!(actual, expected);
                    assert!(actual.windows(2).all(|pair| pair[1].0 > pair[0].0 + skip));
                }
            }
        }
    }
}
