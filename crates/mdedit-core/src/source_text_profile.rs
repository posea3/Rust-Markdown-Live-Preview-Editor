//! Numeric, thread-local diagnostics for actual source text copies.
//!
//! Input bytes and visited chunks are work units, not allocator requests or
//! retained capacity. Elapsed time includes scheduling; it is not CPU time.
//! This entire module and its document hooks require `source-text-profiling`.

use std::cell::Cell;

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct SourceTextStats {
    pub generation: u64,
    pub calls: u64,
    pub input_bytes: u64,
    pub chunks: u64,
    pub wall_ns: u64,
    pub overflowed: bool,
}

impl SourceTextStats {
    /// Reject overflow or a reset inside the measured interval.
    #[must_use]
    pub fn checked_delta_since(self, before: Self) -> Option<Self> {
        if self.overflowed || before.overflowed || self.generation != before.generation {
            return None;
        }
        Some(Self {
            generation: self.generation,
            calls: self.calls.checked_sub(before.calls)?,
            input_bytes: self.input_bytes.checked_sub(before.input_bytes)?,
            chunks: self.chunks.checked_sub(before.chunks)?,
            wall_ns: self.wall_ns.checked_sub(before.wall_ns)?,
            overflowed: false,
        })
    }
}

thread_local! {
    static COUNTS: Cell<SourceTextStats> = const { Cell::new(SourceTextStats {
        generation: 0, calls: 0, input_bytes: 0, chunks: 0, wall_ns: 0, overflowed: false,
    }) };
}

#[must_use]
pub fn snapshot() -> SourceTextStats {
    COUNTS.get()
}

/// Reset outside the measured interval, on the measuring thread only.
pub fn reset() {
    let generation = snapshot().generation.checked_add(1);
    COUNTS.set(SourceTextStats {
        generation: generation.unwrap_or(u64::MAX),
        overflowed: generation.is_none(),
        ..SourceTextStats::default()
    });
}

pub(crate) fn record(bytes: usize, chunks: u64, elapsed: u128) {
    let mut counts = snapshot();
    let add = |target: &mut u64, value: u128, overflowed: &mut bool| {
        if let Ok(value) = u64::try_from(value)
            && let Some(sum) = target.checked_add(value)
        {
            *target = sum;
        } else {
            *overflowed = true;
        }
    };
    add(&mut counts.calls, 1, &mut counts.overflowed);
    add(
        &mut counts.input_bytes,
        bytes as u128,
        &mut counts.overflowed,
    );
    add(
        &mut counts.chunks,
        u128::from(chunks),
        &mut counts.overflowed,
    );
    add(&mut counts.wall_ns, elapsed, &mut counts.overflowed);
    COUNTS.set(counts);
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn overflow_never_becomes_a_valid_delta() {
        reset();
        record(1, 1, u128::MAX);
        assert!(snapshot().overflowed);
        assert!(
            snapshot()
                .checked_delta_since(SourceTextStats::default())
                .is_none()
        );
        reset();
    }

    #[test]
    fn reset_and_larger_replacement_counts_do_not_form_a_delta() {
        reset();
        record(1, 1, 1);
        let before = snapshot();
        reset();
        record(2, 2, 2);
        assert!(snapshot().checked_delta_since(before).is_none());
    }
}
