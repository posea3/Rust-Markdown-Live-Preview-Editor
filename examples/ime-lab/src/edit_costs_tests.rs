use crate::edit_costs::{Config, MeasurementKind, ScopeStack};

fn args() -> Vec<String> {
    [
        "--profile-edit-costs",
        "--run-id",
        "0123456789abcdef0123456789abcdef",
        "--fixture",
        "mixed-10kb",
        "--role",
        "total",
        "--policy",
        "baseline",
        "--samples",
        "1",
        "--warmups",
        "0",
    ]
    .map(str::to_owned)
    .to_vec()
}

#[test]
fn edit_cost_identity_is_observed_and_configuration_is_strict() {
    let config = Config::parse(&args()).unwrap();
    assert_eq!(config.run_id, "0123456789abcdef0123456789abcdef");
    assert_eq!(config.fixture, "mixed-10kb");
    assert!(!config.stages);
    assert_eq!(config.samples, 1);
    assert_eq!(config.warmups, 0);
    assert_eq!(config.measurement, MeasurementKind::compiled());
    let mut optimized = args();
    optimized[8] = "optimized".into();
    assert_eq!(Config::parse(&optimized).unwrap().policy, "optimized");
    for (index, bad) in [
        (2, "BAD"),
        (4, "unknown"),
        (6, "other"),
        (8, "unknown"),
        (10, "0"),
        (10, "11"),
        (12, "4"),
    ] {
        let mut invalid = args();
        invalid[index] = bad.into();
        assert!(Config::parse(&invalid).is_err(), "accepted {index}={bad}");
    }
    let mut duplicate = args();
    duplicate.extend(["--samples".into(), "1".into()]);
    assert!(Config::parse(&duplicate).is_err());
    let mut unknown = args();
    unknown[1] = "--other".into();
    assert!(Config::parse(&unknown).is_err());
    assert!(Config::parse(&args()[..12]).is_err());
}

#[test]
fn edit_cost_scopes_are_ordered_bounded_and_cannot_close_a_parent_first() {
    let mut stack = ScopeStack::default();
    assert_eq!(stack.begin(1).unwrap(), 0);
    assert_eq!(stack.begin(2).unwrap(), 1);
    assert!(stack.end(1).is_err());
    assert!(stack.begin(2).is_err());
    stack.end(2).unwrap();
    stack.end(1).unwrap();
    assert!(stack.end(1).is_err());
    for id in 3..19 {
        stack.begin(id).unwrap();
    }
    assert!(stack.begin(19).is_err());
}

#[test]
fn ordinary_and_allocation_build_kinds_do_not_follow_caller_labels() {
    assert_eq!(
        MeasurementKind::compiled().name(),
        if cfg!(feature = "edit-cost-allocation-profiling") {
            "allocation"
        } else {
            "cpu"
        }
    );
    let mut attempted = args();
    attempted.extend(["--measurement".into(), "allocation".into()]);
    assert!(Config::parse(&attempted).is_err());
}

#[test]
fn edit_cost_hooks_are_inert_without_a_capture() {
    let mut calls = 0;
    let value = crate::edit_costs::measure("projection", || {
        calls += 1;
        17
    });
    assert_eq!(value, 17);
    assert_eq!(calls, 1);
}

#[cfg(feature = "edit-cost-allocation-profiling")]
#[test]
fn edit_cost_allocator_is_installed_for_retained_buffer_requests() {
    crate::edit_costs::allocator_calibration().unwrap();
}

#[test]
fn edit_cost_proof_checks_known_source_selection_and_a_fresh_frame() {
    use crate::live_preview::LivePreviewState;
    use mdedit_input::EditorSession;
    let mut session = EditorSession::new("**한e\u{301}**\r\ntail").unwrap();
    let mut state = LivePreviewState::new();
    state.refresh(&session).unwrap();
    let before = state
        .edit_cost_proof(&session, "**한e\u{301}**\r\ntail", 0)
        .unwrap();
    assert!(before.stops > 1);
    assert!(before.affinity_checks >= 2);
    assert!(before.projected);
    assert!(before.projection_capacity >= before.projected_bytes);
    assert!(before.stop_capacity >= before.stops);
    assert!(state.edit_cost_proof(&session, "wrong", 0).is_err());
    assert!(
        state
            .edit_cost_proof(&session, "**한e\u{301}**\r\ntail", 1)
            .is_err()
    );
    session.insert_text("x").unwrap();
    assert!(
        state
            .edit_cost_proof(&session, "x**한e\u{301}**\r\ntail", 1)
            .is_err()
    );
    state.refresh(&session).unwrap();
    let after = state
        .edit_cost_proof(&session, "x**한e\u{301}**\r\ntail", 1)
        .unwrap();
    assert_ne!(before.source_digest, after.source_digest);
    assert!(session.undo().unwrap());
    state.refresh(&session).unwrap();
    let reset = state
        .edit_cost_proof(&session, "**한e\u{301}**\r\ntail", 0)
        .unwrap();
    assert_eq!(before.display_digest, reset.display_digest);
    assert_eq!(before.projection_digest, reset.projection_digest);
    assert_eq!(before.caret_digest, reset.caret_digest);
}

#[test]
fn edit_cost_capture_records_real_source_work_without_double_execution() {
    for stages in [false, true] {
        let mut calls = 0;
        let (result, rows) = crate::edit_costs::test_capture(stages, || {
            crate::edit_costs::measure("edit_total", || {
                crate::edit_costs::measure("projection", || {
                    calls += 1;
                    mdedit_core::Document::new("한").unwrap().snapshot().text()
                })
            })
        });
        assert_eq!(result, "한");
        assert_eq!(calls, 1);
        assert_eq!(rows.len(), if stages { 2 } else { 1 });
        assert_eq!(rows[0].stage, "edit_total");
        assert_eq!(rows[0].parent, 0);
        assert_eq!(rows[0].source.calls, 1);
        assert_eq!(rows[0].source.input_bytes, 3);
        if stages {
            assert_eq!(rows[1].stage, "projection");
            assert_eq!(rows[1].parent, rows[0].seq);
            assert_eq!(rows[1].source.calls, 1);
            assert!(rows[1].wall_ns <= rows[0].wall_ns);
        }
    }
}

#[test]
fn edit_cost_fixture_and_acknowledgements_have_literal_identities() {
    let source = crate::edit_costs::fixture_source("mixed-10kb").unwrap();
    assert_eq!(source.len(), 10_000);
    assert_eq!(
        crate::edit_costs::digest_bytes(source.as_bytes()),
        13_394_546_266_712_931_192
    );
    let run = "0123456789abcdef0123456789abcdef";
    for line in [
        format!("ACK,{run},1,BEGIN\n"),
        format!("ACK,{run},1,BEGIN\r\n"),
    ] {
        assert!(crate::edit_costs::validate_ack(&line, run, 1, "BEGIN").is_ok());
    }
    for line in [
        String::new(),
        format!("ACK,{run},1,BEGIN"),
        format!("ACK,{run},2,BEGIN\n"),
        format!("ACK,{run},1,END\n"),
        format!("ACK,{run},1,BEGIN\n\n"),
        format!(" ACK,{run},1,BEGIN\n"),
    ] {
        assert!(crate::edit_costs::validate_ack(&line, run, 1, "BEGIN").is_err());
    }
}

#[test]
fn edit_cost_raii_keeps_question_mark_control_flow_and_closes_errors() {
    fn failing_work() -> Result<(), String> {
        host_phase!("projection", {
            Err::<(), String>("expected error".into())?;
        });
        Ok(())
    }
    let (result, rows) = crate::edit_costs::test_capture(true, || {
        crate::edit_costs::measure("edit_total", failing_work)
    });
    assert_eq!(result, Err("expected error".into()));
    assert_eq!(rows.len(), 2);
    assert_eq!(rows[1].stage, "projection");
}

#[test]
fn edit_cost_projection_details_nest_under_the_real_parent() {
    use mdedit_live::{Projection, RevealContext, RevealPolicy};
    use mdedit_markdown::{
        BlockCache, DelimiterResolver, MarkdownDialect, MarkdownParser, PulldownCmarkParser,
        obsidian_extension_set,
    };
    let document = mdedit_core::Document::new("**bold** tail")
        .unwrap()
        .snapshot();
    let syntax = PulldownCmarkParser.parse(&document, &MarkdownDialect::obsidian());
    let blocks = BlockCache::new().reconcile(&document, &syntax).unwrap();
    let delimiters = DelimiterResolver.resolve(&document, &syntax).unwrap();
    let scanners = obsidian_extension_set();
    let extensions = scanners.scan(&document, &syntax).unwrap();
    let previous =
        mdedit_live::cost_profile::set_observer(Some(crate::edit_costs::projection_observer));
    let (projection, rows) = crate::edit_costs::test_capture(true, || {
        crate::edit_costs::measure("edit_total", || {
            crate::edit_costs::measure("projection", || {
                Projection::build_with_current_extensions(
                    &document,
                    &syntax,
                    &blocks,
                    &delimiters,
                    &extensions,
                    &scanners,
                    RevealPolicy::ConcealInactive,
                    &RevealContext::new(),
                )
                .unwrap()
            })
        })
    });
    mdedit_live::cost_profile::set_observer(previous);
    assert_eq!(projection.text(), "bold tail");
    assert_eq!(rows.len(), 19);
    let parent = rows.iter().find(|row| row.stage == "projection").unwrap();
    let source = rows
        .iter()
        .find(|row| row.stage == "projection.source_text")
        .unwrap();
    assert_eq!(source.parent, parent.seq);
    assert_eq!(source.source.calls, 1);
    assert_eq!(rows[0].source.calls, 1);
}

#[test]
fn both_edit_policies_match_fresh_frames_through_unicode_undo_redo() {
    use crate::live_preview::LivePreviewState;
    use mdedit_core::{Affinity, Anchor, SelectionSet, TextSize};
    use mdedit_input::{EditorInput, EditorSession};
    let cases = [
        String::new(),
        "한e\u{301}🙂\r\n**bold** [[note]]".into(),
        "a\u{301}".repeat(8000),
        "# h\r\n\r\n- [ ] task\r\n> [!note] Title\r\n> 한글🙂\r\n".repeat(400),
        "[malformed](\r\n$$unclosed\r\n```rust\r\n".into(),
    ];
    for source in cases {
        let mut semantics = None;
        for baseline in [true, false] {
            mdedit_live::cost_profile::with_group_baseline(false, || {
                mdedit_markdown::cost_profile::with_parser_baseline(baseline, || {
                    let mut session = EditorSession::new(&source).unwrap();
                    let mut state = LivePreviewState::new();
                    state.refresh(&session).unwrap();
                    state.edit_cost_proof(&session, &source, 0).unwrap();
                    session.insert_text("x").unwrap();
                    state.refresh(&session).unwrap();
                    let edited = format!("x{source}");
                    let proof = state.edit_cost_proof(&session, &edited, 1).unwrap();
                    let actual = (
                        proof.source_digest,
                        proof.display_digest,
                        proof.projection_digest,
                        proof.caret_digest,
                        proof.stops,
                        proof.widgets,
                    );
                    if let Some(expected) = semantics {
                        assert_eq!(actual, expected);
                    } else {
                        semantics = Some(actual);
                    }
                    assert!(session.undo().unwrap());
                    session
                        .handle(EditorInput::SetSelection(SelectionSet::caret(Anchor::new(
                            TextSize::ZERO,
                            Affinity::After,
                        ))))
                        .unwrap();
                    state.refresh(&session).unwrap();
                    state.edit_cost_proof(&session, &source, 0).unwrap();
                    assert!(session.redo().unwrap());
                    state.refresh(&session).unwrap();
                    state.edit_cost_proof(&session, &edited, 1).unwrap();
                })
            });
        }
    }
}
#[test]
#[ignore = "manual logical fixture census, excluded from CPU/allocator verdicts"]
fn group_storage_census() {
    use mdedit_core::Document;
    use mdedit_live::{Projection, RevealContext, RevealPolicy};
    use mdedit_markdown::{
        BlockCache, DelimiterResolver, MarkdownDialect, MarkdownParser, PulldownCmarkParser,
    };
    for fixture in ["mixed-10kb", "mixed-1mb"] {
        let source = format!("x{}", crate::edit_costs::fixture_source(fixture).unwrap());
        let document = Document::new(&source).unwrap().snapshot();
        let syntax = PulldownCmarkParser.parse(&document, &MarkdownDialect::obsidian());
        let blocks = BlockCache::new().reconcile(&document, &syntax).unwrap();
        let delimiters = DelimiterResolver.resolve(&document, &syntax).unwrap();
        let projection = mdedit_live::cost_profile::with_group_baseline(true, || {
            Projection::build(
                &document,
                &syntax,
                &blocks,
                &delimiters,
                RevealPolicy::ConcealInactive,
                &RevealContext::new(),
            )
        })
        .unwrap();
        let groups = projection.reveal_groups();
        let singles = groups.iter().filter(|g| g.delimiters().len() == 1).count();
        let spans = groups.iter().map(|g| g.delimiters().len()).sum::<usize>();
        println!(
            "group-census,{fixture},{},{},{},{singles},{spans}",
            crate::edit_costs::digest_bytes(source.as_bytes()),
            source.len(),
            groups.len()
        );
        if fixture == "mixed-1mb" {
            assert_eq!((groups.len(), spans), (30169, 47409));
        }
    }
}
