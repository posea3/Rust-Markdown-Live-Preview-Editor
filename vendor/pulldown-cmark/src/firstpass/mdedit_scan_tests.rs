//! Independent scalar/dispatch traces, including callback skip and break rules.
use super::*;

#[cfg(all(target_arch = "x86_64", feature = "simd"))]
#[test]
fn vector_preferred_short_scan_exits_before_backend_even_without_density_policy() {
    let lut = create_lut(&Options::ENABLE_TABLES);
    super::simd::MDEDIT_BACKEND_CALLS.with(|count| count.set(0));
    let mut seen = Vec::new();
    let result = iterate_special_bytes::<_, ()>(&lut, b"|a|b|\n", 0, |ix, byte| {
        seen.push(ix);
        if byte == b'\n' {
            LoopInstruction::BreakAtWith(ix, None)
        } else {
            LoopInstruction::ContinueAndSkip(0)
        }
    });
    assert_eq!(seen, [0, 2, 4, 5]);
    assert_eq!(result, (5, None));
    assert_eq!(
        super::simd::MDEDIT_BACKEND_CALLS.with(std::cell::Cell::get),
        0
    );
}

#[test]
fn dispatch_preserves_short_tails_empty_input_and_bounded_skips() {
    let lut = create_lut(&Options::all());
    #[cfg(all(target_arch = "x86_64", feature = "simd"))]
    let scalar = &lut.scalar;
    #[cfg(not(all(target_arch = "x86_64", feature = "simd")))]
    let scalar = &lut;
    let storage = b"a*b\nc|d\xff".repeat(8);
    for length in 0..=64 {
        let bytes = &storage[..length];
        for offset in 0..=length.min(16) {
            for requested_skip in [0, 1, 15, 31] {
                let mut actual = Vec::new();
                let result = iterate_special_bytes::<_, ()>(&lut, bytes, offset, |ix, byte| {
                    actual.push((ix, byte));
                    LoopInstruction::ContinueAndSkip(requested_skip.min(length - ix - 1))
                });
                let mut expected = Vec::new();
                let expected_result =
                    scalar_iterate_special_bytes::<_, ()>(scalar, bytes, offset, |ix, byte| {
                        expected.push((ix, byte));
                        LoopInstruction::ContinueAndSkip(requested_skip.min(length - ix - 1))
                    });
                assert_eq!(result, expected_result, "length={length}, offset={offset}");
                assert_eq!(actual, expected);
            }
        }
    }
}

#[cfg(all(target_arch = "x86_64", feature = "simd"))]
#[test]
fn short_table_lines_finish_without_entering_vector_backend() {
    super::simd::MDEDIT_BACKEND_CALLS.with(|count| count.set(0));
    let source = "|a|b|\n|-|-|\n|x|y|\n\n".repeat(128);
    let _parser = crate::Parser::new_ext(&source, Options::ENABLE_TABLES);
    let calls = super::simd::MDEDIT_BACKEND_CALLS.with(std::cell::Cell::get);
    assert_eq!(
        calls, 0,
        "short table corpus entered vector backend {calls} times"
    );
}

#[cfg(all(target_arch = "x86_64", feature = "simd"))]
#[test]
fn short_plain_lines_use_scalar_while_long_unicode_line_keeps_vector_dispatch() {
    super::simd::MDEDIT_BACKEND_CALLS.with(|count| count.set(0));
    let short = "ordinary text\r\n\r\n".repeat(128);
    let _parser = crate::Parser::new(&short);
    let short_calls = super::simd::MDEDIT_BACKEND_CALLS.with(std::cell::Cell::get);
    assert_eq!(
        short_calls, 0,
        "short-line corpus dispatched {short_calls} times"
    );
    super::simd::MDEDIT_BACKEND_CALLS.with(|count| count.set(0));
    let long = "한🙂 text ".repeat(4096);
    let _parser = crate::Parser::new(&long);
    assert!(super::simd::MDEDIT_BACKEND_CALLS.with(std::cell::Cell::get) > 0);
}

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
