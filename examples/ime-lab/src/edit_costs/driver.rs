use super::{Config, capture, digest_bytes, measure};
use crate::live_preview::{EditCostProof, LivePreviewState};
use mdedit_core::{Affinity, Anchor, SelectionSet, TextSize};
use mdedit_input::{EditorInput, EditorSession};
use std::{
    error::Error,
    io::{self, Write},
    time::{Duration, Instant},
};

use crate::phase8_fixture as fixture;

pub(crate) fn fixture_source(name: &str) -> Result<String, String> {
    if !matches!(name, "mixed-10kb" | "mixed-100kb" | "mixed-1mb") {
        return Err("Edit-cost fixture differs".into());
    }
    let fixture = fixture::Fixture::from_name(name).ok_or("Edit-cost fixture missing")?;
    if fixture.name() != name {
        return Err("Edit-cost fixture name differs".into());
    }
    Ok(fixture.source())
}

pub(crate) fn validate_ack(line: &str, run: &str, seq: u64, point: &str) -> Result<(), String> {
    let expected = format!("ACK,{run},{seq},{point}");
    if line == expected.clone() + "\n" || line == expected + "\r\n" {
        Ok(())
    } else {
        Err("Edit-cost acknowledgement identity/framing differs".into())
    }
}

fn emit_proof(
    config: &Config,
    session: &EditorSession,
    state: &LivePreviewState,
    expected: &str,
    caret: u32,
    location: (&str, u32, &str),
) -> Result<(), Box<dyn Error>> {
    let (kind, sample, point) = location;
    let EditCostProof {
        source_digest,
        display_digest,
        projection_digest,
        caret_digest,
        stops,
        widgets,
        affinity_checks,
        projected,
        projected_bytes,
        projection_capacity,
        stop_capacity,
        widget_heap_bytes,
        display_capacity,
        reveal_heap_bytes,
        extension_heap_bytes,
        extension_digest,
    } = state.edit_cost_proof(session, expected, caret)?;
    let status = if projected { "projected" } else { "raw" };
    println!(
        "PROOF,5,{},{kind},{sample},{point},{},{},{caret},{source_digest},{},{display_digest},{projection_digest},{caret_digest},{stops},{widgets},{affinity_checks},{projected_bytes},{projection_capacity},{stop_capacity},{status},{widget_heap_bytes},{display_capacity},{reveal_heap_bytes},{extension_heap_bytes},{extension_digest}",
        config.run_id,
        session.document().revision().get(),
        expected.len(),
        state
            .display_text()
            .ok_or("missing verified display")?
            .len()
    );
    io::stdout().flush()?;
    Ok(())
}

pub(crate) fn maybe_run() -> Result<bool, Box<dyn Error>> {
    let args: Vec<String> = std::env::args().skip(1).collect();
    if args.first().is_none_or(|arg| arg != "--profile-edit-costs") {
        return Ok(false);
    }
    let config = Config::parse(&args)?;
    mdedit_live::cost_profile::with_group_baseline(false, || {
        mdedit_markdown::cost_profile::with_parser_baseline(false, || {
            mdedit_markdown::cost_profile::with_text_baseline(config.policy == "baseline", || {
                run(config)
            })
        })
    })?;
    Ok(true)
}

fn run(config: Config) -> Result<(), Box<dyn Error>> {
    #[cfg(feature = "edit-cost-allocation-profiling")]
    super::allocator_calibration()?;
    mdedit_core::source_text_profile::reset();
    mdedit_live::cost_profile::reset_work();
    mdedit_markdown::cost_profile::reset();
    let original = fixture_source(&config.fixture)?;
    let edited = format!("x{original}");
    let mut session = EditorSession::new(&original)?;
    let mut state = LivePreviewState::new();
    state.refresh(&session)?;
    let source_digest = digest_bytes(original.as_bytes());
    let role = if config.stages { "stages" } else { "total" };
    println!(
        "HELLO,5,{},{},{},{role},{},{},{},{source_digest},{},{}",
        config.run_id,
        std::process::id(),
        config.fixture,
        config.policy,
        config.measurement.name(),
        original.len(),
        config.samples,
        config.warmups
    );
    io::stdout().flush()?;
    capture::install(&config);
    let previous_observer = mdedit_live::cost_profile::set_observer(if config.stages {
        Some(super::projection_observer)
    } else {
        None
    });
    let previous_detail = mdedit_live::cost_profile::set_detail_observer(if config.stages {
        Some(super::projection_observer)
    } else {
        None
    });
    let previous_markdown = mdedit_markdown::cost_profile::set_observer(if config.stages {
        Some(super::projection_observer)
    } else {
        None
    });
    capture::context("control", 0);
    measure("control_empty", || std::hint::black_box(()));
    capture::finish_root();
    println!("CONTROL,5,{},empty,0", config.run_id);
    capture::context("control", 1);
    let busy = measure("control_busy", || {
        let start = Instant::now();
        let mut value = 1_u64;
        // Give the fixed62.5ms CPU calibration floor enough excitation even
        // when the observer shares a busy machine. Work intervals are separate.
        while start.elapsed() < Duration::from_millis(500) {
            value = std::hint::black_box(value.wrapping_mul(6364136223846793005).wrapping_add(1));
        }
        value
    });
    capture::finish_root();
    println!("CONTROL,5,{},busy,{busy}", config.run_id);
    capture::context("control", 2);
    let heap = measure("control_heap", || {
        let bytes = std::hint::black_box(vec![0x5a_u8; 4096]);
        digest_bytes(&bytes)
    });
    capture::finish_root();
    println!("CONTROL,5,{},heap,{heap}", config.run_id);
    let snapshot = session.document().snapshot();
    capture::context("control", 3);
    let flattened = measure("flatten", || std::hint::black_box(snapshot.text()));
    capture::finish_root();
    if flattened != original {
        return Err("Edit-cost isolated source copy differs".into());
    }
    println!(
        "CONTROL,5,{},flatten,{}",
        config.run_id,
        digest_bytes(flattened.as_bytes())
    );
    drop(flattened);
    emit_proof(
        &config,
        &session,
        &state,
        &original,
        0,
        ("startup", 0, "before"),
    )?;
    for ordinal in 0..config.warmups + config.samples {
        let (kind, sample) = if ordinal < config.warmups {
            ("warmup", ordinal)
        } else {
            ("sample", ordinal - config.warmups)
        };
        capture::context(kind, sample);
        let changed = measure("edit_total", || -> Result<bool, String> {
            session
                .insert_text("x")
                .map_err(|error| error.to_string())?;
            let result = state.refresh(&session)?;
            Ok(result.changed())
        })?;
        capture::finish_root();
        if !changed {
            return Err("Edit-cost source edit did not refresh".into());
        }
        emit_proof(
            &config,
            &session,
            &state,
            &edited,
            1,
            (kind, sample, "edit"),
        )?;
        if !session.undo()? {
            return Err("Edit-cost reset Undo was unavailable".into());
        }
        session.handle(EditorInput::SetSelection(SelectionSet::caret(Anchor::new(
            TextSize::ZERO,
            Affinity::After,
        ))))?;
        state.refresh(&session)?;
        emit_proof(
            &config,
            &session,
            &state,
            &original,
            0,
            (kind, sample, "reset"),
        )?;
    }
    mdedit_live::cost_profile::set_observer(previous_observer);
    mdedit_live::cost_profile::set_detail_observer(previous_detail);
    mdedit_markdown::cost_profile::set_observer(previous_markdown);
    capture::uninstall();
    println!(
        "DONE,5,{},{},{}",
        config.run_id, config.samples, config.warmups
    );
    io::stdout().flush()?;
    Ok(())
}
