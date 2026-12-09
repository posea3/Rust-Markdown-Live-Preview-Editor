//! Native IME-lab adapter for the opt-in timing recorder. No input text is logged.

use crate::{
    WindowState,
    interactive_latency::{Capture, Kind, ROW_LIMIT},
    phase8_fixture::Fixture,
};
use cosmic_text::Scroll;
use mdedit_core::{SelectionRange, TextRange, TextSize};
use std::{
    env,
    fs::{File, OpenOptions},
    hash::{DefaultHasher, Hash, Hasher},
    io::{self, BufWriter, Write},
    time::Instant,
};
use winit::{
    event::{ElementState, Ime, WindowEvent},
    keyboard::{Key, NamedKey},
};

pub(crate) struct Run {
    fixture: Fixture,
    output: File,
    pub(crate) capture: Capture,
    setup: Option<Setup>,
}

struct Setup {
    width: u32,
    height: u32,
    scale: f64,
    mode: wgpu::PresentMode,
}

impl Run {
    pub(crate) fn from_env() -> io::Result<Option<Self>> {
        let Some(path) = env::var_os("MDEDIT_INTERACTIVE_TRACE") else {
            return Ok(None);
        };
        for flag in [
            "MDEDIT_NATIVE_PIPE",
            "MDEDIT_LATENCY_TRACE",
            "MDEDIT_IME_TRACE",
            "MDEDIT_LIVE_PREVIEW_TRACE",
            "MDEDIT_LIVE_PREVIEW_ACCEPTANCE",
            "MDEDIT_TRACE_FILE",
            "MDEDIT_IMAGE_READY_DELAY_MS",
        ] {
            if env::var_os(flag).is_some() {
                return Err(io::Error::new(
                    io::ErrorKind::InvalidInput,
                    format!("{flag} cannot be combined with MDEDIT_INTERACTIVE_TRACE"),
                ));
            }
        }
        if env::args_os().any(|arg| arg == "--profile-edit-costs") {
            return Err(io::Error::new(
                io::ErrorKind::InvalidInput,
                "--profile-edit-costs cannot be combined with MDEDIT_INTERACTIVE_TRACE",
            ));
        }
        let fixture_name =
            env::var("MDEDIT_INTERACTIVE_FIXTURE").unwrap_or_else(|_| "mixed-100kb".to_owned());
        let fixture = match fixture_name.as_str() {
            "mixed-100kb" | "mixed-1mb" => {
                Fixture::from_name(&fixture_name).expect("known fixture")
            }
            _ => {
                return Err(io::Error::new(
                    io::ErrorKind::InvalidInput,
                    "MDEDIT_INTERACTIVE_FIXTURE must be mixed-100kb or mixed-1mb",
                ));
            }
        };
        let output = OpenOptions::new().create_new(true).write(true).open(path)?;
        Ok(Some(Self {
            fixture,
            output,
            capture: Capture::new(Instant::now(), ROW_LIMIT),
            setup: None,
        }))
    }

    pub(crate) fn source(&self) -> String {
        self.fixture.source()
    }

    pub(crate) fn set_setup(
        &mut self,
        width: u32,
        height: u32,
        scale: f64,
        mode: wgpu::PresentMode,
    ) {
        self.setup = Some(Setup {
            width,
            height,
            scale,
            mode,
        });
    }

    pub(crate) fn finish(self) -> io::Result<()> {
        let mut writer = BufWriter::new(self.output);
        if let Some(setup) = self.setup {
            writeln!(
                writer,
                "# os={} initial_width={} initial_height={} initial_scale={} present_mode={:?}",
                env::consts::OS,
                setup.width,
                setup.height,
                setup.scale,
                setup.mode,
            )?;
        }
        self.capture.write_report(writer, self.fixture.name())
    }
}

pub(crate) struct ObservedInput {
    kind: Option<Kind>,
    force_changed: bool,
    received: Instant,
    before: VisibleInputs,
}

#[derive(PartialEq)]
struct VisibleInputs {
    revision: u64,
    primary: SelectionRange,
    composition: Option<(TextRange, u64, Option<std::ops::Range<usize>>)>,
    scroll: Scroll,
}

impl VisibleInputs {
    fn read(state: &WindowState) -> Self {
        let composition = state.session.composition().map(|current| {
            let mut h = DefaultHasher::new();
            current.preedit().hash(&mut h);
            (current.replace_range(), h.finish(), current.selection())
        });
        Self {
            revision: state.session.document().revision().get(),
            primary: state.session.selections().primary(),
            composition,
            scroll: state.text_buffer.scroll(),
        }
    }
}

impl ObservedInput {
    pub(crate) fn begin(state: &WindowState, event: &WindowEvent) -> Option<Self> {
        state.interactive_run.as_ref()?;
        let received = Instant::now();
        let force_changed = matches!(event, WindowEvent::Resized(_) | WindowEvent::Focused(_));
        let kind = match event {
            WindowEvent::Ime(Ime::Preedit(text, _)) if text.is_empty() => Some(Kind::PreeditClear),
            WindowEvent::Ime(Ime::Preedit(..)) => Some(Kind::Preedit),
            WindowEvent::Ime(Ime::Commit(_)) => Some(Kind::Commit),
            WindowEvent::MouseWheel { .. } => Some(Kind::Scroll),
            WindowEvent::KeyboardInput { event, .. } if event.state == ElementState::Pressed => {
                let shortcut = state.modifiers.control_key()
                    || state.modifiers.super_key()
                    || state.modifiers.alt_key();
                match event.logical_key {
                    Key::Named(
                        NamedKey::ArrowLeft
                        | NamedKey::ArrowRight
                        | NamedKey::ArrowUp
                        | NamedKey::ArrowDown
                        | NamedKey::Home
                        | NamedKey::End,
                    ) if !shortcut => Some(Kind::Navigation),
                    _ if !shortcut
                        && event.text.as_deref().is_some_and(|text| {
                            !text.is_empty()
                                && text.bytes().all(|byte| (0x20..=0x7e).contains(&byte))
                        }) =>
                    {
                        Some(Kind::Ascii)
                    }
                    _ => None,
                }
            }
            WindowEvent::Ime(_)
            | WindowEvent::Focused(_)
            | WindowEvent::Resized(_)
            | WindowEvent::MouseInput { .. } => None,
            WindowEvent::CursorMoved { .. } if state.dragging => None,
            _ => return None,
        };
        Some(Self {
            kind,
            force_changed,
            received,
            before: VisibleInputs::read(state),
        })
    }

    pub(crate) fn finish(self, state: &mut WindowState) {
        let handled = Instant::now();
        let after = VisibleInputs::read(state);
        if let Some(run) = &mut state.interactive_run {
            let changed = self.force_changed || self.before != after;
            if let Some(kind) = self.kind {
                run.capture.record(
                    kind,
                    self.received,
                    handled,
                    self.before.revision,
                    after.revision,
                    changed,
                );
            } else if changed {
                run.capture.invalidate();
            }
        }
    }
}

pub(crate) fn fixture_caret(source: &str) -> TextSize {
    source
        .find("Plain **")
        .and_then(|offset| TextSize::try_from_usize(offset + "Plain ".len()).ok())
        .unwrap_or(TextSize::ZERO)
}
