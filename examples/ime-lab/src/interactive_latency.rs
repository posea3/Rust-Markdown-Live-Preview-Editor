//! Bounded, text-free wall-clock measurements for the native IME lab.
//! Present means the surface was handed to wgpu, not that pixels reached a display.

use std::{
    fmt,
    io::{self, Write},
    time::{Duration, Instant},
};

#[cfg(test)]
#[path = "interactive_latency_tests.rs"]
mod tests;

pub(crate) const ROW_LIMIT: usize = 4096;

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(crate) enum Kind {
    Preedit,
    PreeditClear,
    Commit,
    Ascii,
    Navigation,
    Scroll,
}

impl Kind {
    const ALL: [Self; 6] = [
        Self::Preedit,
        Self::PreeditClear,
        Self::Commit,
        Self::Ascii,
        Self::Navigation,
        Self::Scroll,
    ];

    const fn label(self) -> &'static str {
        match self {
            Self::Preedit => "ime_preedit",
            Self::PreeditClear => "ime_preedit_clear",
            Self::Commit => "ime_commit",
            Self::Ascii => "ascii",
            Self::Navigation => "navigation",
            Self::Scroll => "scroll",
        }
    }
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
enum State {
    Pending,
    Unchanged,
    Coalesced,
    Submitted,
}

impl State {
    const fn label(self) -> &'static str {
        match self {
            Self::Pending => "unsubmitted",
            Self::Unchanged => "unchanged",
            Self::Coalesced => "coalesced",
            Self::Submitted => "submitted",
        }
    }
}

#[derive(Clone, Copy)]
pub(crate) struct Frame {
    id: u64,
    generation: u64,
    started_ns: u64,
}

struct Row {
    id: u64,
    kind: Kind,
    state: State,
    generation: u64,
    revision_before: u64,
    revision_after: u64,
    input_ns: u64,
    handled_ns: u64,
    redraw_ns: Option<u64>,
    present_ns: Option<u64>,
}

pub(crate) struct Capture {
    start: Instant,
    rows: Vec<Row>,
    limit: usize,
    event_id: u64,
    generation: u64,
    attempts: u64,
    submissions: u64,
    last_submission: u64,
    settled: usize,
    overflow: u64,
}

impl Capture {
    pub(crate) fn new(start: Instant, limit: usize) -> Self {
        Self {
            start,
            rows: Vec::with_capacity(limit),
            limit,
            event_id: 0,
            generation: 0,
            attempts: 0,
            submissions: 0,
            last_submission: 0,
            settled: 0,
            overflow: 0,
        }
    }

    pub(crate) fn record(
        &mut self,
        kind: Kind,
        received: Instant,
        handled: Instant,
        revision_before: u64,
        revision_after: u64,
        changed: bool,
    ) {
        self.event_id += 1;
        self.generation += u64::from(changed);
        if self.rows.len() == self.limit {
            self.overflow += 1;
            return;
        }
        self.rows.push(Row {
            id: self.event_id,
            kind,
            state: if changed {
                State::Pending
            } else {
                State::Unchanged
            },
            generation: self.generation,
            revision_before,
            revision_after,
            input_ns: nanos(received.saturating_duration_since(self.start)),
            handled_ns: nanos(handled.saturating_duration_since(self.start)),
            redraw_ns: None,
            present_ns: None,
        });
    }

    pub(crate) fn invalidate(&mut self) {
        self.generation += 1;
    }

    pub(crate) fn begin_frame(&mut self, started: Instant) -> Frame {
        self.attempts += 1;
        Frame {
            id: self.attempts,
            generation: self.generation,
            started_ns: nanos(started.saturating_duration_since(self.start)),
        }
    }

    pub(crate) fn submit(&mut self, frame: Frame, now: Instant) {
        if frame.id != self.attempts || frame.id <= self.last_submission {
            return;
        }
        self.last_submission = frame.id;
        self.submissions += 1;
        let present_ns = nanos(now.saturating_duration_since(self.start));
        for row in &mut self.rows[self.settled..] {
            if row.generation > frame.generation {
                break;
            }
            self.settled += 1;
            if row.state != State::Pending {
                continue;
            }
            if row.generation == frame.generation {
                row.state = State::Submitted;
                row.redraw_ns = Some(frame.started_ns);
                row.present_ns = Some(present_ns);
            } else {
                row.state = State::Coalesced;
            }
        }
    }

    fn submitted_ns(&self, kind: Kind) -> Vec<u64> {
        let mut values: Vec<_> = self
            .rows
            .iter()
            .filter(|row| row.kind == kind)
            .filter_map(|row| row.present_ns.map(|at| at.saturating_sub(row.input_ns)))
            .collect();
        values.sort_unstable();
        values
    }

    pub(crate) fn write_report(&self, mut writer: impl Write, fixture: &str) -> io::Result<()> {
        writeln!(writer, "# mdedit-interactive-v1 fixture={fixture}")?;
        writeln!(
            writer,
            "# recorded={},overflow={},redraw_attempts={},present_requests={},redraws_without_present={}",
            self.rows.len(),
            self.overflow,
            self.attempts,
            self.submissions,
            self.attempts - self.submissions,
        )?;
        for kind in Kind::ALL {
            let mut counts = [0_u64; 4];
            for row in self.rows.iter().filter(|row| row.kind == kind) {
                counts[row.state as usize] += 1;
            }
            let values = self.submitted_ns(kind);
            writeln!(
                writer,
                "# summary,{},{},{},{},{},{},{}",
                kind.label(),
                counts[State::Submitted as usize],
                counts[State::Coalesced as usize],
                counts[State::Unchanged as usize],
                counts[State::Pending as usize],
                csv_value(percentile(&values, 50)),
                csv_value(percentile(&values, 95).filter(|_| values.len() >= 100)),
            )?;
        }
        writeln!(
            writer,
            "event,kind,status,generation,revision_before,revision_after,input_ns,handled_ns,redraw_ns,present_request_ns"
        )?;
        for row in &self.rows {
            writeln!(
                writer,
                "{},{},{},{},{},{},{},{},{},{}",
                row.id,
                row.kind.label(),
                row.state.label(),
                row.generation,
                row.revision_before,
                row.revision_after,
                row.input_ns,
                row.handled_ns,
                csv_value(row.redraw_ns),
                csv_value(row.present_ns),
            )?;
        }
        writeln!(writer, "# complete rows={}", self.rows.len())?;
        writer.flush()
    }
}

fn nanos(duration: Duration) -> u64 {
    u64::try_from(duration.as_nanos()).unwrap_or(u64::MAX)
}

fn csv_value(value: Option<u64>) -> impl fmt::Display {
    struct Field(Option<u64>);
    impl fmt::Display for Field {
        fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
            if let Some(v) = self.0 {
                write!(f, "{v}")
            } else {
                Ok(())
            }
        }
    }
    Field(value)
}

fn percentile(sorted: &[u64], percentage: usize) -> Option<u64> {
    let rank = (sorted.len() * percentage).div_ceil(100);
    sorted.get(rank.checked_sub(1)?).copied()
}
