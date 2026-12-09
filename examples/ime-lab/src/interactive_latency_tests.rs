use super::*;
use std::time::{Duration, Instant};

#[test]
fn skipped_redraw_is_not_a_submission_and_preedit_can_share_the_source_revision() {
    let start = Instant::now();
    let mut trace = Capture::new(start, 8);
    trace.record(
        Kind::Preedit,
        start,
        start + Duration::from_millis(1),
        4,
        4,
        true,
    );
    let _skipped = trace.begin_frame(start + Duration::from_millis(3));
    assert_eq!(trace.rows[0].state, State::Pending);
    trace.record(
        Kind::Preedit,
        start + Duration::from_millis(5),
        start + Duration::from_millis(6),
        4,
        4,
        true,
    );
    let frame = trace.begin_frame(start + Duration::from_millis(7));
    trace.submit(frame, start + Duration::from_millis(9));
    assert_eq!(trace.rows[0].state, State::Coalesced);
    assert_eq!(trace.rows[1].state, State::Submitted);
    assert_eq!(trace.rows[1].present_ns, Some(9_000_000));
    assert_eq!(trace.attempts - trace.submissions, 1);
}

#[test]
fn stale_frame_does_not_credit_new_input_or_submit_twice() {
    let start = Instant::now();
    let mut trace = Capture::new(start, 8);
    trace.record(Kind::Navigation, start, start, 0, 0, true);
    let frame = trace.begin_frame(start);
    trace.record(Kind::Commit, start, start, 0, 1, true);
    trace.submit(frame, start);
    trace.submit(frame, start);
    assert_eq!(trace.rows[0].state, State::Submitted);
    assert_eq!(trace.rows[1].state, State::Pending);
    assert_eq!(trace.submissions, 1);
}

#[test]
fn unchanged_and_overflow_are_not_counted_as_successful_latency_samples() {
    let start = Instant::now();
    let mut trace = Capture::new(start, 2);
    trace.record(Kind::Scroll, start, start, 0, 0, false);
    trace.record(Kind::Ascii, start, start, 0, 1, true);
    trace.record(Kind::Ascii, start, start, 1, 2, true);
    let frame = trace.begin_frame(start);
    trace.submit(frame, start);
    assert_eq!(trace.rows[0].state, State::Unchanged);
    assert_eq!(trace.rows[1].state, State::Coalesced);
    assert_eq!(trace.overflow, 1);
    assert_eq!(trace.submitted_ns(Kind::Ascii), Vec::<u64>::new());
}

#[test]
fn nearest_rank_has_no_interpolation_and_empty_samples_have_no_percentile() {
    assert_eq!(percentile(&[], 95), None);
    let values: Vec<u64> = (1..=100).collect();
    assert_eq!(percentile(&values, 95), Some(95));
    assert_eq!(percentile(&values, 50), Some(50));
}

#[test]
fn export_distinguishes_empty_timing_cells_from_zero_latency() {
    let start = Instant::now();
    let mut trace = Capture::new(start, 8);
    trace.record(Kind::Ascii, start, start, 0, 1, true);
    let frame = trace.begin_frame(start);
    trace.submit(frame, start);
    trace.record(Kind::PreeditClear, start, start, 1, 1, false);
    let mut bytes = Vec::new();
    trace.write_report(&mut bytes, "mixed-100kb").unwrap();
    let report = String::from_utf8(bytes).unwrap();
    assert!(report.contains("# summary,ascii,1,0,0,0,0,"));
    assert!(report.contains("1,ascii,submitted,1,0,1,0,0,0,0"));
    assert!(report.contains("2,ime_preedit_clear,unchanged,1,1,1,0,0,,"));
}

#[test]
fn an_unmeasured_state_change_invalidates_the_previous_visible_generation() {
    let start = Instant::now();
    let mut trace = Capture::new(start, 8);
    trace.record(Kind::Preedit, start, start, 0, 0, true);
    trace.invalidate();
    let frame = trace.begin_frame(start);
    trace.submit(frame, start);
    assert_eq!(trace.rows[0].state, State::Coalesced);
}
