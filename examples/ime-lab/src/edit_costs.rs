//! Serial diagnostics of the actual host refresh; no window or renderer.
//! Ordinary-allocator CPU and request-counter builds are separate experiments.

mod capture;
mod driver;
pub(crate) use capture::projection_observer;
#[cfg(test)]
pub(crate) use capture::test_capture;
pub(crate) use capture::{Scope, measure};
#[cfg(test)]
pub(crate) use driver::fixture_source;
pub(crate) use driver::{maybe_run, validate_ack};

pub(crate) fn digest_debug<T: std::fmt::Debug + ?Sized>(value: &T) -> u64 {
    use std::fmt::Write;
    struct Digest(u64);
    impl std::fmt::Write for Digest {
        fn write_str(&mut self, text: &str) -> std::fmt::Result {
            for byte in text.bytes() {
                self.0 = (self.0 ^ u64::from(byte)).wrapping_mul(0x100_0000_01b3);
            }
            Ok(())
        }
    }
    let mut digest = Digest(0xcbf2_9ce4_8422_2325);
    write!(digest, "{value:?}").expect("infallible numeric digest");
    digest.0
}

pub(crate) fn digest_bytes(bytes: &[u8]) -> u64 {
    bytes.iter().fold(0xcbf2_9ce4_8422_2325, |hash, byte| {
        (hash ^ u64::from(*byte)).wrapping_mul(0x100_0000_01b3)
    })
}

#[cfg(feature = "edit-cost-allocation-profiling")]
pub(crate) fn allocator_calibration() -> Result<(), String> {
    let before = stats_alloc::INSTRUMENTED_SYSTEM.stats();
    let retained = std::hint::black_box(vec![0x5a_u8; 4096]);
    let live = stats_alloc::INSTRUMENTED_SYSTEM.stats() - before;
    drop(retained);
    let after = stats_alloc::INSTRUMENTED_SYSTEM.stats() - before;
    if live.allocations < 1
        || live.bytes_allocated < 4096
        || after.deallocations < 1
        || after.bytes_deallocated < 4096
    {
        return Err("Edit-cost allocator calibration failed".into());
    }
    Ok(())
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum MeasurementKind {
    Cpu,
    Allocation,
}

impl MeasurementKind {
    pub(crate) const fn compiled() -> Self {
        if cfg!(feature = "edit-cost-allocation-profiling") {
            Self::Allocation
        } else {
            Self::Cpu
        }
    }
    pub(crate) const fn name(self) -> &'static str {
        match self {
            Self::Cpu => "cpu",
            Self::Allocation => "allocation",
        }
    }
}

#[derive(Clone)]
pub(crate) struct Config {
    pub(crate) run_id: String,
    pub(crate) fixture: String,
    pub(crate) stages: bool,
    pub(crate) policy: &'static str,
    pub(crate) samples: u32,
    pub(crate) warmups: u32,
    pub(crate) measurement: MeasurementKind,
}

impl Config {
    pub(crate) fn parse(args: &[String]) -> Result<Self, String> {
        if args.len() != 13 || args[0] != "--profile-edit-costs" {
            return Err("Edit costs require exactly six named options".into());
        }
        let mut values = [None; 6];
        for pair in args[1..].chunks_exact(2) {
            let index = match pair[0].as_str() {
                "--run-id" => 0,
                "--fixture" => 1,
                "--role" => 2,
                "--policy" => 3,
                "--samples" => 4,
                "--warmups" => 5,
                _ => return Err("Unknown edit-cost option".into()),
            };
            if values[index].replace(pair[1].as_str()).is_some() {
                return Err("Duplicate edit-cost option".into());
            }
        }
        let [
            Some(run),
            Some(fixture),
            Some(role),
            Some(policy),
            Some(samples),
            Some(warmups),
        ] = values
        else {
            return Err("Missing edit-cost option".into());
        };
        if run.len() != 32
            || !run
                .bytes()
                .all(|b| b.is_ascii_digit() || (b'a'..=b'f').contains(&b))
        {
            return Err("Edit-cost run identity differs".into());
        }
        if !matches!(fixture, "mixed-10kb" | "mixed-100kb" | "mixed-1mb") {
            return Err("Edit-cost fixture differs".into());
        }
        let stages = match role {
            "total" => false,
            "stages" => true,
            _ => return Err("Edit-cost role differs".into()),
        };
        // Probe captures preserve the current algorithm. The candidate is added
        // only after these baseline diagnostics have identified its cost.
        if policy != "baseline" {
            return Err("Edit-cost candidate is not available in probes".into());
        }
        let number = |text: &str| -> Result<u32, String> {
            if text.is_empty() || !text.bytes().all(|b| b.is_ascii_digit()) {
                return Err("Edit-cost count differs".into());
            }
            text.parse().map_err(|_| "Edit-cost count overflows".into())
        };
        let samples = number(samples)?;
        let warmups = number(warmups)?;
        if !(1..=10).contains(&samples) || warmups > 3 {
            return Err("Edit-cost count outside bounds".into());
        }
        Ok(Self {
            run_id: run.into(),
            fixture: fixture.into(),
            stages,
            policy: "baseline",
            samples,
            warmups,
            measurement: MeasurementKind::compiled(),
        })
    }
}

#[derive(Default)]
pub(crate) struct ScopeStack {
    ids: [u64; 16],
    depth: usize,
    last: u64,
}

impl ScopeStack {
    pub(crate) fn begin(&mut self, id: u64) -> Result<u64, String> {
        if id <= self.last || self.depth == self.ids.len() {
            return Err("Edit-cost scope order/depth differs".into());
        }
        let parent = self.depth.checked_sub(1).map_or(0, |i| self.ids[i]);
        self.ids[self.depth] = id;
        self.depth += 1;
        self.last = id;
        Ok(parent)
    }
    pub(crate) fn end(&mut self, id: u64) -> Result<(), String> {
        if self.depth == 0 || self.ids[self.depth - 1] != id {
            return Err("Edit-cost scope closed out of order".into());
        }
        self.depth -= 1;
        Ok(())
    }
}
