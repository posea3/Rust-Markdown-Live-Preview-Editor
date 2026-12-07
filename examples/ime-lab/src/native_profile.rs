//! Opt-in, owned-window diagnostics. CPU counters are read by the external
//! observer; Rust records wall intervals without native API/unsafe dependencies.
#![cfg_attr(not(target_os = "windows"), allow(dead_code, unused_imports))]
use mdedit_core::{Affinity, Anchor, TextSize};
use mdedit_input::{EditorInput, EditorSession};
use std::{
    cell::RefCell,
    fs::{File, OpenOptions},
    io::{BufRead, BufReader, Write},
    time::{Duration, Instant},
};
use winit::{
    event_loop::{ActiveEventLoop, ControlFlow},
    window::Window,
};

#[path = "../../../crates/mdedit-markdown/examples/support/phase8_fixture.rs"]
mod fixture;

#[derive(Clone)]
struct Config {
    pipe: String,
    run_id: String,
    fixture: String,
    stages: bool,
    samples: u32,
    warmups: u32,
    preparation: &'static str,
    anchor_layout: &'static str,
    refresh_reuse: &'static str,
    first_refresh: &'static str,
    action: Action,
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Action {
    Edit,
    Selection,
}
impl Action {
    fn parse(value: &str) -> Result<Self, String> {
        match value {
            "edit" => Ok(Self::Edit),
            "selection" => Ok(Self::Selection),
            _ => Err("unsupported native action".into()),
        }
    }
    fn name(self) -> &'static str {
        match self {
            Self::Edit => "edit",
            Self::Selection => "selection",
        }
    }
    fn expected_source(self, original: &str, changed: bool) -> String {
        if self == Self::Edit && changed {
            format!("x{original}")
        } else {
            original.to_owned()
        }
    }
    fn restores_with_undo(self) -> bool {
        self == Self::Edit
    }
}
fn parse_first_refresh(value: &str) -> Result<&'static str, String> {
    match value {
        "baseline" => Ok("baseline"),
        "optimized" => Ok("optimized"),
        _ => Err("unsupported native first-refresh policy".into()),
    }
}
fn parse_refresh_reuse(value: &str) -> Result<&'static str, String> {
    match value {
        "baseline" => Ok("baseline"),
        "optimized" => Ok("optimized"),
        _ => Err("unsupported native refresh-reuse policy".into()),
    }
}
fn parse_anchor_layout(value: &str) -> Result<&'static str, String> {
    match value {
        "baseline" => Ok("baseline"),
        "optimized" => Ok("optimized"),
        _ => Err("unsupported native anchor-layout policy".into()),
    }
}
fn parse_preparation(value: &str) -> Result<&'static str, String> {
    match value {
        "legacy" => Ok("legacy"),
        "indexed" => Ok("indexed"),
        _ => Err("unsupported native preparation strategy".into()),
    }
}
impl Config {
    fn parse(
        pipe: &str,
        run: &str,
        fixture: &str,
        role: &str,
        samples: &str,
        warmups: &str,
    ) -> Result<Self, String> {
        if run.len() != 32
            || !run
                .bytes()
                .all(|b| b.is_ascii_digit() || (b'a'..=b'f').contains(&b))
            || pipe != format!("mdedit-native-{run}")
        {
            return Err("native pipe/run identity differs".into());
        }
        if !matches!(fixture, "mixed-10kb" | "mixed-100kb" | "mixed-1mb") {
            return Err("unsupported native fixture".into());
        }
        let samples: u32 = samples.parse().map_err(|_| "invalid native sample count")?;
        let warmups: u32 = warmups.parse().map_err(|_| "invalid native warmup count")?;
        if !(1..=10).contains(&samples) || warmups > 3 || !matches!(role, "total" | "stages") {
            return Err("native role/count outside protocol".into());
        }
        Ok(Self {
            pipe: pipe.into(),
            run_id: run.into(),
            fixture: fixture.into(),
            stages: role == "stages",
            samples,
            warmups,
            preparation: "indexed",
            anchor_layout: "optimized",
            refresh_reuse: "baseline",
            first_refresh: "baseline",
            action: Action::Edit,
        })
    }
    fn from_env() -> Result<Option<Self>, String> {
        let get = |name: &str| std::env::var(name).map_err(|_| format!("missing {name}"));
        let Ok(pipe) = std::env::var("MDEDIT_NATIVE_PIPE") else {
            return Ok(None);
        };
        let mut config = Self::parse(
            &pipe,
            &get("MDEDIT_NATIVE_RUN")?,
            &get("MDEDIT_NATIVE_FIXTURE")?,
            &get("MDEDIT_NATIVE_ROLE")?,
            &get("MDEDIT_NATIVE_SAMPLES")?,
            &get("MDEDIT_NATIVE_WARMUPS")?,
        )?;
        config.preparation = parse_preparation(&get("MDEDIT_NATIVE_PREPARATION")?)?;
        if config.preparation != "indexed" {
            return Err("protocol6 requires indexed display cursors".into());
        }
        config.anchor_layout = parse_anchor_layout(&get("MDEDIT_NATIVE_ANCHOR_LAYOUT")?)?;
        if config.anchor_layout != "optimized" {
            return Err("protocol6 requires optimized anchor layout".into());
        }
        config.refresh_reuse = parse_refresh_reuse(&get("MDEDIT_NATIVE_REFRESH_REUSE")?)?;
        if config.refresh_reuse != "optimized" {
            return Err("protocol6 requires optimized reservation refresh".into());
        }
        config.first_refresh = parse_first_refresh(&get("MDEDIT_NATIVE_FIRST_REFRESH")?)?;
        config.action = Action::parse(&get("MDEDIT_NATIVE_ACTION")?)?;
        Ok(Some(config))
    }
}

#[derive(Default)]
struct ScopeStack(Vec<u64>);
impl ScopeStack {
    fn begin(&mut self, id: u64) -> Result<u64, String> {
        if id == 0 || self.0.contains(&id) {
            return Err("duplicate native scope".into());
        }
        let parent = self.0.last().copied().unwrap_or(0);
        self.0.push(id);
        Ok(parent)
    }
    fn end(&mut self, id: u64) -> Result<(), String> {
        if self.0.last() != Some(&id) {
            return Err("native scopes closed out of order".into());
        }
        self.0.pop();
        Ok(())
    }
}
struct Schedule {
    samples: u32,
    warmups: u32,
    next: u32,
    pending: bool,
    resetting: bool,
    done: bool,
}
impl Schedule {
    fn new(samples: u32, warmups: u32) -> Self {
        Self {
            samples,
            warmups,
            next: 0,
            pending: false,
            resetting: false,
            done: false,
        }
    }
    fn begin(&mut self) -> Result<Option<(&'static str, u32)>, String> {
        if self.pending || self.resetting {
            return Err("native edit/reset still awaits present".into());
        }
        if self.next == self.samples + self.warmups {
            return Ok(None);
        }
        let key = if self.next < self.warmups {
            ("warmup", self.next)
        } else {
            ("sample", self.next - self.warmups)
        };
        self.pending = true;
        Ok(Some(key))
    }
    fn presented(&mut self) -> Result<(), String> {
        if !self.pending {
            return Err("unexpected native present".into());
        }
        self.pending = false;
        self.resetting = true;
        Ok(())
    }
    fn reset_presented(&mut self) -> Result<(), String> {
        if !self.resetting {
            return Err("unexpected native reset present".into());
        }
        self.resetting = false;
        self.next += 1;
        Ok(())
    }
    fn take_done(&mut self) -> bool {
        if self.pending || self.resetting || self.next != self.samples + self.warmups || self.done {
            return false;
        }
        self.done = true;
        true
    }
}
fn digest(text: &str) -> u64 {
    text.bytes().fold(0xcbf2_9ce4_8422_2325, |hash, byte| {
        (hash ^ u64::from(byte)).wrapping_mul(0x100_0000_01b3)
    })
}

struct Client {
    writer: File,
    reader: BufReader<File>,
}
impl Client {
    fn request(&mut self, line: &str, ack: &str) {
        writeln!(self.writer, "{line}").expect("native observer write");
        self.writer.flush().expect("native observer flush");
        let mut reply = String::new();
        self.reader
            .read_line(&mut reply)
            .expect("native observer read");
        assert_eq!(
            reply.trim_end_matches(['\r', '\n']),
            ack,
            "native observer acknowledgement"
        );
    }
}
struct Tick {
    id: u64,
    start: Instant,
}
struct Root {
    tick: Tick,
    kind: &'static str,
    sample: u32,
}
struct Trace {
    client: Client,
    stages: bool,
    seq: u64,
    stack: ScopeStack,
    root: Option<Root>,
    completed: Option<&'static str>,
    expected_reset: Option<(&'static str, u32)>,
    source: String,
    work: WorkStats,
    preparation: &'static str,
    mapping: Option<Vec<WidgetMappingSample>>,
    map_work_active: bool,
    live_work_active: bool,
    anchor_layout: &'static str,
    refresh_reuse: &'static str,
    first_refresh: &'static str,
    action: Action,
}
#[derive(Clone, Copy)]
pub(crate) struct WidgetMappingSample {
    pub(crate) range: mdedit_core::TextRange,
    pub(crate) cursor: Option<crate::CosmicCursor>,
    pub(crate) geometry: Option<(f32, f32, f32)>,
}

pub(crate) fn capture_mapping_enabled() -> bool {
    TRACE.with(|slot| slot.borrow().is_some())
}

pub(crate) fn save_mapping(mapping: Option<Vec<WidgetMappingSample>>) {
    TRACE.with(|slot| {
        if let Some(trace) = slot.borrow_mut().as_mut() {
            trace.mapping = mapping;
        }
    });
}

pub(crate) fn mapping_fingerprint(samples: &[WidgetMappingSample]) -> u64 {
    let mut hash = 0xcbf2_9ce4_8422_2325_u64;
    let mut word = |value: u64| {
        for byte in value.to_le_bytes() {
            hash = (hash ^ u64::from(byte)).wrapping_mul(0x100_0000_01b3);
        }
    };
    word(samples.len() as u64);
    for sample in samples {
        word(u64::from(sample.range.start().get()));
        word(u64::from(sample.range.end().get()));
        if let Some(cursor) = sample.cursor {
            word(1);
            word(cursor.line as u64);
            word(cursor.index as u64);
            if let Some((x, top, height)) = sample.geometry {
                word(1);
                word(u64::from(x.to_bits()));
                word(u64::from(top.to_bits()));
                word(u64::from(height.to_bits()));
            } else {
                word(0);
            }
        } else {
            word(0);
        }
    }
    hash
}
#[derive(Clone, Copy)]
pub(crate) enum WorkKind {
    Map,
    Cursor,
    Runs,
    MapCheck,
    MapEndpoint,
    MapReservation,
    MapComposition,
    ReservationSource,
    OverlayLookup,
    RefreshBuild,
    ReservationRebuild,
    ReservationReuse,
    CompositionReuse,
    RefreshUnchanged,
    SourcePrepare,
    SourceReuse,
    SourceRelease,
    SourceSnapshot,
    SourceCheck,
    RefreshProjection,
}
impl WorkKind {
    const ALL: [Self; 20] = [
        Self::Map,
        Self::Cursor,
        Self::Runs,
        Self::MapCheck,
        Self::MapEndpoint,
        Self::MapReservation,
        Self::MapComposition,
        Self::ReservationSource,
        Self::OverlayLookup,
        Self::RefreshBuild,
        Self::ReservationRebuild,
        Self::ReservationReuse,
        Self::CompositionReuse,
        Self::RefreshUnchanged,
        Self::SourcePrepare,
        Self::SourceReuse,
        Self::SourceRelease,
        Self::SourceSnapshot,
        Self::SourceCheck,
        Self::RefreshProjection,
    ];
    fn is_map_child(self) -> bool {
        matches!(
            self,
            Self::MapCheck | Self::MapEndpoint | Self::MapReservation | Self::MapComposition
        )
    }
    fn is_refresh(self) -> bool {
        matches!(
            self,
            Self::RefreshBuild
                | Self::ReservationRebuild
                | Self::ReservationReuse
                | Self::CompositionReuse
                | Self::RefreshUnchanged
                | Self::RefreshProjection
        )
    }
    fn is_source(self) -> bool {
        matches!(
            self,
            Self::SourcePrepare
                | Self::SourceReuse
                | Self::SourceRelease
                | Self::SourceSnapshot
                | Self::SourceCheck
        )
    }
    fn enabled_under(self, stages: bool, root: bool, map: bool, live: bool) -> bool {
        stages
            && root
            && (!self.is_map_child() || map)
            && (!(self.is_refresh() || self.is_source()) || live)
    }
    fn name(self) -> &'static str {
        match self {
            Self::Map => "anchor_map",
            Self::Cursor => "anchor_cursor",
            Self::Runs => "anchor_runs",
            Self::MapCheck => "map_check",
            Self::MapEndpoint => "map_endpoint",
            Self::MapReservation => "map_reservation",
            Self::MapComposition => "map_composition",
            Self::ReservationSource => "reservation_source",
            Self::OverlayLookup => "overlay_lookup",
            Self::RefreshBuild => "refresh_build",
            Self::ReservationRebuild => "reservation_rebuild",
            Self::ReservationReuse => "reservation_reuse",
            Self::CompositionReuse => "composition_reuse",
            Self::RefreshUnchanged => "refresh_unchanged",
            Self::SourcePrepare => "source_prepare",
            Self::SourceReuse => "source_reuse",
            Self::SourceRelease => "source_release",
            Self::SourceSnapshot => "source_snapshot",
            Self::SourceCheck => "source_check",
            Self::RefreshProjection => "refresh_projection",
        }
    }
}
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
struct WorkSummary {
    calls: u64,
    units: u64,
    ns: u64,
}
#[derive(Default)]
struct WorkStats([WorkSummary; 20]);
impl WorkStats {
    fn record(&mut self, kind: WorkKind, units: u64, ns: u64) {
        let row = &mut self.0[kind as usize];
        row.calls = row.calls.checked_add(1).expect("native work calls");
        row.units = row.units.checked_add(units).expect("native work units");
        row.ns = row.ns.checked_add(ns).expect("native work duration");
    }
    fn take(&mut self) -> [WorkSummary; 20] {
        std::mem::take(&mut self.0)
    }
}
pub(crate) struct WorkScope(Option<(u64, WorkKind, u64, Instant)>);
impl WorkScope {
    pub(crate) fn reclassify_refresh(&mut self, kind: WorkKind) {
        assert!(kind.is_refresh());
        if let Some((_, previous, _, _)) = self.0.as_mut() {
            assert!(previous.is_refresh());
            *previous = kind;
        }
    }
    pub(crate) fn enabled(&self) -> bool {
        self.0.is_some()
    }
    pub(crate) fn set_units(&mut self, value: u64) {
        if let Some((_, _, units, _)) = self.0.as_mut() {
            *units = value;
        }
    }
    pub(crate) fn new(kind: WorkKind, units: u64) -> Self {
        Self(TRACE.with(|slot| {
            let mut slot = slot.borrow_mut();
            let trace = slot.as_mut()?;
            if !kind.enabled_under(
                trace.stages,
                trace.root.is_some(),
                trace.map_work_active,
                trace.live_work_active,
            ) {
                return None;
            }
            if matches!(kind, WorkKind::Map) {
                assert!(!trace.map_work_active, "nested native anchor map");
                trace.map_work_active = true;
            }
            Some((trace.root.as_ref()?.tick.id, kind, units, Instant::now()))
        }))
    }
}
impl Drop for WorkScope {
    fn drop(&mut self) {
        if let Some((root, kind, units, start)) = self.0.take() {
            let ns = u64::try_from(start.elapsed().as_nanos()).expect("native work duration bound");
            TRACE.with(|slot| {
                let mut slot = slot.borrow_mut();
                let trace = slot.as_mut().expect("native work trace");
                assert_eq!(
                    trace.root.as_ref().map(|r| r.tick.id),
                    Some(root),
                    "native work crossed root"
                );
                trace.work.record(kind, units, ns);
                if kind.is_refresh() || kind.is_source() {
                    assert!(trace.live_work_active, "refresh work crossed live parent");
                }
                if matches!(kind, WorkKind::Map) {
                    assert!(trace.map_work_active, "missing native anchor map parent");
                    trace.map_work_active = false;
                }
            });
        }
    }
}
impl Trace {
    fn begin(&mut self, stage: &str, kind: &str, sample: u32) -> Tick {
        self.seq += 1;
        let id = self.seq;
        let parent = self.stack.begin(id).expect("native scope begin");
        self.client.request(
            &format!("begin,{id},{parent},{kind},{sample},{stage}"),
            &format!("ok,{id}"),
        );
        Tick {
            id,
            start: Instant::now(),
        }
    }
    fn end(&mut self, tick: Tick) {
        let ns = tick.start.elapsed().as_nanos();
        self.stack.end(tick.id).expect("native scope end");
        self.client
            .request(&format!("end,{},{ns}", tick.id), &format!("ok,{}", tick.id));
    }
    fn begin_root(&mut self, kind: &'static str, sample: u32, stage: &str) {
        assert!(self.root.is_none() && self.stack.0.is_empty());
        assert!(!self.map_work_active, "native helper crossed root");
        assert!(!self.live_work_active, "native live refresh crossed root");
        self.work.take();
        self.mapping = None;
        let tick = self.begin(stage, kind, sample);
        self.root = Some(Root { tick, kind, sample });
    }
}
thread_local! { static TRACE: RefCell<Option<Trace>> = const { RefCell::new(None) }; }
pub(crate) fn legacy_preparation() -> bool {
    TRACE.with(|slot| {
        slot.borrow()
            .as_ref()
            .is_some_and(|trace| trace.preparation == "legacy")
    })
}
pub(crate) fn baseline_anchor_layout() -> bool {
    TRACE.with(|slot| {
        slot.borrow()
            .as_ref()
            .is_some_and(|trace| trace.anchor_layout == "baseline")
    })
}
pub(crate) fn baseline_refresh_reuse() -> bool {
    TRACE.with(|slot| {
        slot.borrow()
            .as_ref()
            .is_some_and(|trace| trace.refresh_reuse == "baseline")
    })
}
pub(crate) fn baseline_first_refresh() -> bool {
    TRACE.with(|slot| {
        slot.borrow()
            .as_ref()
            .is_some_and(|trace| trace.first_refresh == "baseline")
    })
}

pub(crate) struct Scope(Option<(Tick, bool)>);
impl Scope {
    pub(crate) fn new(stage: &str) -> Self {
        Self(TRACE.with(|slot| {
            let mut slot = slot.borrow_mut();
            let trace = slot.as_mut()?;
            if !trace.stages {
                return None;
            }
            let root = trace.root.as_ref()?;
            let (kind, sample) = (root.kind, root.sample);
            let live = stage == "live_refresh";
            if live {
                assert!(!trace.live_work_active, "nested native live refresh");
                trace.live_work_active = true;
            }
            Some((trace.begin(stage, kind, sample), live))
        }))
    }
}
impl Drop for Scope {
    fn drop(&mut self) {
        if let Some((tick, live)) = self.0.take() {
            TRACE.with(|slot| {
                let mut slot = slot.borrow_mut();
                let trace = slot.as_mut().expect("native trace");
                if live {
                    assert!(trace.live_work_active, "missing native live refresh parent");
                    trace.live_work_active = false;
                }
                trace.end(tick);
            });
        }
    }
}

pub(crate) fn validate_environment() -> Result<(), String> {
    Config::from_env().map(|_| ())
}
pub(crate) struct Driver {
    source: String,
    schedule: Schedule,
    due: Instant,
    initialized: bool,
    editing: bool,
    action: Action,
}
impl Driver {
    pub(crate) fn source(&self) -> &str {
        &self.source
    }
    pub(crate) fn connect(window: &Window) -> Result<Option<Self>, Box<dyn std::error::Error>> {
        let Some(config) = Config::from_env()? else {
            return Ok(None);
        };
        #[cfg(not(target_os = "windows"))]
        {
            let _ = (window, config);
            Err("native CPU observer requires Windows".into())
        }
        #[cfg(target_os = "windows")]
        {
            use winit::raw_window_handle::{HasWindowHandle, RawWindowHandle};
            let RawWindowHandle::Win32(handle) = window.window_handle()?.as_raw() else {
                return Err("native Win32 window required".into());
            };
            let source_fixture =
                fixture::Fixture::from_name(&config.fixture).expect("validated fixture");
            let source = source_fixture.source();
            let writer = OpenOptions::new()
                .read(true)
                .write(true)
                .open(format!(r"\\.\pipe\{}", config.pipe))?;
            let mut client = Client {
                reader: BufReader::new(writer.try_clone()?),
                writer,
            };
            client.request(
                &format!(
                    "hello,6,{},{},{},{},{},{},{},{},{},{},{},{},{},{}",
                    config.run_id,
                    std::process::id(),
                    handle.hwnd.get(),
                    source_fixture.name(),
                    if config.stages { "stages" } else { "total" },
                    config.samples,
                    config.warmups,
                    source.len(),
                    digest(&source),
                    config.preparation,
                    config.anchor_layout,
                    config.refresh_reuse,
                    config.first_refresh,
                    config.action.name(),
                ),
                "ok,hello",
            );
            let mut trace = Trace {
                client,
                stages: config.stages,
                seq: 0,
                stack: ScopeStack::default(),
                root: None,
                completed: None,
                expected_reset: None,
                source: source.clone(),
                work: WorkStats::default(),
                preparation: config.preparation,
                mapping: None,
                map_work_active: false,
                live_work_active: false,
                anchor_layout: config.anchor_layout,
                refresh_reuse: config.refresh_reuse,
                first_refresh: config.first_refresh,
                action: config.action,
            };
            trace.begin_root("startup", 0, "startup");
            TRACE.with(|slot| *slot.borrow_mut() = Some(trace));
            Ok(Some(Self {
                source,
                schedule: Schedule::new(config.samples, config.warmups),
                due: Instant::now(),
                initialized: false,
                editing: false,
                action: config.action,
            }))
        }
    }
    pub(crate) fn tick(&mut self, state: &mut crate::WindowState, event_loop: &ActiveEventLoop) {
        if self.schedule.done {
            return;
        }
        let completed = TRACE.with(|slot| {
            slot.borrow_mut()
                .as_mut()
                .and_then(|trace| trace.completed.take())
        });
        if let Some(kind) = completed {
            if kind == "startup" {
                self.initialized = true;
            } else if kind == "reset" {
                self.schedule
                    .reset_presented()
                    .expect("native reset present");
                self.editing = false;
            } else {
                assert!(self.editing);
                self.schedule.presented().expect("native scenario present");
                if self.action.restores_with_undo() {
                    state
                        .apply_input(EditorInput::Undo)
                        .expect("native scenario undo");
                }
                state
                    .session
                    .set_caret(Anchor::new(TextSize::ZERO, Affinity::After));
                state.after_caret_action();
                // The next edit AND done remain blocked until a successful
                // restored queue.present has produced and verified a reset record.
            }
            self.due = Instant::now() + Duration::from_millis(250);
        }
        if !self.initialized || self.editing {
            return;
        }
        if Instant::now() < self.due {
            event_loop.set_control_flow(ControlFlow::WaitUntil(self.due));
            return;
        }
        if self.schedule.next == 0 {
            for (sample, stage) in ["control_empty", "control_busy", "control_sleep"]
                .into_iter()
                .enumerate()
            {
                TRACE.with(|slot| {
                    slot.borrow_mut()
                        .as_mut()
                        .expect("native trace")
                        .begin_root("control", sample as u32, stage)
                });
                if stage == "control_busy" {
                    let start = Instant::now();
                    while start.elapsed() < Duration::from_millis(80) {
                        std::hint::black_box(start.elapsed());
                    }
                }
                if stage == "control_sleep" {
                    std::thread::sleep(Duration::from_millis(80));
                }
                TRACE.with(|slot| {
                    let mut slot = slot.borrow_mut();
                    let trace = slot.as_mut().expect("native trace");
                    let root = trace.root.take().expect("native control");
                    trace.end(root.tick);
                });
            }
        }
        let Some((kind, sample)) = self.schedule.begin().expect("native next edit") else {
            if !self.schedule.take_done() {
                return;
            }
            TRACE.with(|slot| {
                slot.borrow_mut()
                    .as_mut()
                    .expect("native trace")
                    .client
                    .request("done", "ok,done")
            });
            eprintln!("[mdedit-native] protocol complete; disabling IME");
            state.prepare_for_window_teardown();
            eprintln!("[mdedit-native] requesting event-loop exit");
            // Windows winit dispatches AboutToWait immediately before waiting.
            // Do not leave its previous Wait flow blocking the exit check.
            event_loop.set_control_flow(ControlFlow::Poll);
            event_loop.exit();
            eprintln!("[mdedit-native] exit requested");
            return;
        };
        assert_eq!(
            state.session.document().text(),
            self.source,
            "native restore differs"
        );
        state
            .session
            .set_caret(Anchor::new(TextSize::ZERO, Affinity::After));
        context(state, kind, sample, "before");
        TRACE.with(|slot| {
            slot.borrow_mut()
                .as_mut()
                .expect("native trace")
                .begin_root(kind, sample, "edit_total")
        });
        self.editing = true;
        match self.action {
            Action::Edit => state.insert_text("x"),
            Action::Selection => {
                state
                    .session
                    .set_caret(Anchor::new(TextSize::new(1), Affinity::After));
                state.after_caret_action();
            }
        }
        event_loop.set_control_flow(ControlFlow::Wait);
    }
}

fn after_counter_end<T>(end: impl FnOnce() -> T, verify: impl FnOnce(T)) {
    let value = end();
    verify(value);
}

fn context(state: &crate::WindowState, kind: &str, sample: u32, point: &str) {
    let selection = state.session.selections().primary();
    let scroll = state.text_buffer.scroll();
    TRACE.with(|slot| {
        if let Some(trace) = slot.borrow_mut().as_mut() {
            trace.client.request(
                &format!(
                    "context,{kind},{sample},{point},{},{},{},{},{},{},{},{},{},{}",
                    selection.head.offset.get(),
                    selection.anchor.offset.get(),
                    state.session.selections().ranges().len(),
                    state.surface_config.width,
                    state.surface_config.height,
                    state.window.scale_factor().to_bits(),
                    scroll.line,
                    scroll.vertical.to_bits(),
                    scroll.horizontal.to_bits(),
                    state.live_preview.native_reservations_digest()
                ),
                "ok,context",
            );
        }
    });
}

pub(crate) fn presented(state: &crate::WindowState) {
    after_counter_end(
        || {
            TRACE.with(|slot| {
                let mut slot = slot.borrow_mut();
                let trace = slot.as_mut()?;
                if let Some(root) = trace.root.take() {
                    let (kind, sample) = (root.kind, root.sample);
                    trace.end(root.tick);
                    Some((
                        "frame",
                        kind,
                        sample,
                        trace.work.take(),
                        trace.mapping.take(),
                    ))
                } else {
                    trace.expected_reset.take().map(|(kind, sample)| {
                        (
                            "reset",
                            kind,
                            sample,
                            [WorkSummary::default(); 20],
                            trace.mapping.take(),
                        )
                    })
                }
            })
        },
        |key| {
            let Some((record, kind, sample, work, mapping)) = key else {
                return;
            };
            // No semantic/reference/context evaluation occurs before the root end
            // acknowledgement, and no TLS borrow is held while building a reference.
            let edited = record == "frame" && kind != "startup";
            let expected = TRACE.with(|slot| {
                let slot = slot.borrow();
                let trace = slot.as_ref().expect("native trace");
                trace.action.expected_source(&trace.source, edited)
            });
            let mut reference_session =
                EditorSession::new(&expected).expect("native reference source");
            reference_session.set_caret(Anchor::new(
                TextSize::new(u32::from(edited)),
                Affinity::After,
            ));
            let reference = state
                .live_preview
                .native_reference_frame(&reference_session)
                .expect("native fresh reference");
            let current = state.live_preview.native_projection_current(&state.session);
            let source = state.session.document().text();
            let (widgets, actual_mapping, reference_mapping) = state.native_mapping_proof(
                &mapping.expect("native rendered widget mapping"),
                &reference,
            );
            assert_eq!(
                actual_mapping, reference_mapping,
                "native independent widget mapping differs"
            );
            context(state, kind, sample, record);
            TRACE.with(|slot| {
                let mut slot = slot.borrow_mut();
                let trace = slot.as_mut().expect("native trace");
                if record == "frame" {
                    for (kind_work, row) in WorkKind::ALL.into_iter().zip(work) {
                        trace.client.request(&format!("work,{kind},{sample},{},{},{},{}", kind_work.name(), row.calls, row.units, row.ns), "ok,work");
                    }
                }
                trace.client.request(&format!("mapping,{kind},{sample},{record},{widgets},{actual_mapping},{reference_mapping}"), "ok,mapping");
                trace.client.request(
                    &format!(
                        "{record},{kind},{sample},{},{},{},{},1,{},{},1",
                        source.len(),
                        digest(&source),
                        digest(&state.display_text),
                        state.session.document().revision().get(),
                        u8::from(current),
                        digest(reference.display_text())
                    ),
                    &format!("ok,{record}"),
                );
                if edited {
                    trace.expected_reset = Some((kind, sample));
                }
                trace.completed = Some(if record == "reset" { "reset" } else { kind });
            });
        },
    );
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn first_refresh_source_work_and_actions_keep_their_identity() {
        assert_eq!(parse_first_refresh("baseline"), Ok("baseline"));
        assert_eq!(parse_first_refresh("optimized"), Ok("optimized"));
        assert_eq!(Action::parse("edit"), Ok(Action::Edit));
        assert_eq!(Action::parse("selection"), Ok(Action::Selection));
        for invalid in ["", "Edit", "Selection", "unknown"] {
            assert!(Action::parse(invalid).is_err());
            assert!(parse_first_refresh(invalid).is_err());
        }
        assert_eq!(Action::Edit.expected_source("한\r\nx", true), "x한\r\nx");
        assert_eq!(Action::Edit.expected_source("한\r\nx", false), "한\r\nx");
        assert_eq!(
            Action::Selection.expected_source("한\r\nx", true),
            "한\r\nx"
        );
        assert!(Action::Edit.restores_with_undo());
        assert!(!Action::Selection.restores_with_undo());
        assert_eq!(
            &WorkKind::ALL.map(WorkKind::name)[14..],
            [
                "source_prepare",
                "source_reuse",
                "source_release",
                "source_snapshot",
                "source_check",
                "refresh_projection",
            ]
        );
        for kind in [
            WorkKind::SourcePrepare,
            WorkKind::SourceReuse,
            WorkKind::SourceRelease,
            WorkKind::SourceSnapshot,
            WorkKind::SourceCheck,
            WorkKind::RefreshProjection,
        ] {
            assert!(!kind.enabled_under(false, true, false, true));
            assert!(!kind.enabled_under(true, false, false, true));
            assert!(!kind.enabled_under(true, true, false, false));
            assert!(kind.enabled_under(true, true, false, true));
        }
    }

    #[test]
    fn refresh_work_requires_its_live_parent_and_preserves_branch_identity() {
        assert_eq!(parse_refresh_reuse("baseline"), Ok("baseline"));
        assert_eq!(parse_refresh_reuse("optimized"), Ok("optimized"));
        for invalid in ["Baseline", "Optimized", "", "unknown"] {
            assert!(parse_refresh_reuse(invalid).is_err());
        }
        assert_eq!(
            &WorkKind::ALL.map(WorkKind::name)[..14],
            [
                "anchor_map",
                "anchor_cursor",
                "anchor_runs",
                "map_check",
                "map_endpoint",
                "map_reservation",
                "map_composition",
                "reservation_source",
                "overlay_lookup",
                "refresh_build",
                "reservation_rebuild",
                "reservation_reuse",
                "composition_reuse",
                "refresh_unchanged"
            ]
        );
        for kind in [
            WorkKind::RefreshBuild,
            WorkKind::ReservationRebuild,
            WorkKind::ReservationReuse,
            WorkKind::CompositionReuse,
            WorkKind::RefreshUnchanged,
        ] {
            assert!(kind.enabled_under(true, true, false, true));
            assert!(!kind.enabled_under(true, true, false, false));
            assert!(!kind.enabled_under(true, false, false, true));
            assert!(!kind.enabled_under(false, true, false, true));
        }
        let mut stats = WorkStats::default();
        stats.record(WorkKind::RefreshBuild, 0, 11);
        stats.record(WorkKind::ReservationRebuild, 0, 17);
        let rows = stats.take();
        assert_eq!(
            rows[9],
            WorkSummary {
                calls: 1,
                units: 0,
                ns: 11
            }
        );
        assert_eq!(
            rows[10],
            WorkSummary {
                calls: 1,
                units: 0,
                ns: 17
            }
        );
        assert_eq!(rows[11], WorkSummary::default());
        assert!(stats.take().iter().all(|r| *r == WorkSummary::default()));
    }

    #[test]
    fn anchor_layout_protocol_work_order_and_root_parent_eligibility() {
        assert_eq!(parse_anchor_layout("baseline"), Ok("baseline"));
        assert_eq!(parse_anchor_layout("optimized"), Ok("optimized"));
        assert!(parse_anchor_layout("unknown").is_err());
        assert_eq!(
            &WorkKind::ALL.map(WorkKind::name)[..14],
            [
                "anchor_map",
                "anchor_cursor",
                "anchor_runs",
                "map_check",
                "map_endpoint",
                "map_reservation",
                "map_composition",
                "reservation_source",
                "overlay_lookup",
                "refresh_build",
                "reservation_rebuild",
                "reservation_reuse",
                "composition_reuse",
                "refresh_unchanged",
            ]
        );
        for kind in [
            WorkKind::MapCheck,
            WorkKind::MapEndpoint,
            WorkKind::MapReservation,
            WorkKind::MapComposition,
        ] {
            assert!(kind.enabled_under(true, true, true, false));
            assert!(!kind.enabled_under(true, true, false, false));
            assert!(!kind.enabled_under(false, true, true, false));
            assert!(!kind.enabled_under(true, false, true, false));
        }
        assert!(WorkKind::ReservationSource.enabled_under(true, true, false, false));
        let mut stats = WorkStats::default();
        stats.record(WorkKind::MapEndpoint, 0, 21);
        stats.record(WorkKind::ReservationSource, 1_000_001, 34);
        let work = stats.take();
        assert_eq!(work.len(), 20);
        assert_eq!(
            work[4],
            WorkSummary {
                calls: 1,
                units: 0,
                ns: 21
            }
        );
        assert_eq!(
            work[7],
            WorkSummary {
                calls: 1,
                units: 1_000_001,
                ns: 34
            }
        );
        assert!(
            stats
                .take()
                .iter()
                .all(|row| *row == WorkSummary::default())
        );
    }

    #[test]
    fn captured_mapping_fingerprint_uses_actual_cursor_and_geometry() {
        let sample = WidgetMappingSample {
            range: mdedit_core::TextRange::new(TextSize::ZERO, TextSize::new(1)).unwrap(),
            cursor: Some(crate::CosmicCursor::new(0, 0)),
            geometry: Some((2.0, 3.0, 4.0)),
        };
        let original = mapping_fingerprint(&[sample]);
        assert_eq!(original, 12_903_830_961_301_700_165);
        assert_ne!(
            original,
            mapping_fingerprint(&[WidgetMappingSample {
                cursor: Some(crate::CosmicCursor::new(1, 0)),
                ..sample
            }])
        );
        assert_ne!(
            original,
            mapping_fingerprint(&[WidgetMappingSample {
                geometry: None,
                ..sample
            }])
        );
        assert_ne!(original, mapping_fingerprint(&[]));
    }

    #[test]
    fn helper_work_accumulates_units_and_resets_between_roots() {
        let mut work = WorkStats::default();
        work.record(WorkKind::Map, 7, 31);
        work.record(WorkKind::Map, 11, 5);
        work.record(WorkKind::Cursor, 900, 400);
        let first = work.take();
        assert_eq!(
            first[0],
            WorkSummary {
                calls: 2,
                units: 18,
                ns: 36
            }
        );
        assert_eq!(
            first[1],
            WorkSummary {
                calls: 1,
                units: 900,
                ns: 400
            }
        );
        assert_eq!(first[2], WorkSummary::default());
        assert_eq!(work.take(), [WorkSummary::default(); 20]);
    }

    #[test]
    fn preparation_policy_accepts_only_supported_exact_strategies() {
        assert_eq!(parse_preparation("legacy").unwrap(), "legacy");
        assert_eq!(parse_preparation("indexed").unwrap(), "indexed");
        for bad in ["Legacy", "Indexed", "", "unknown"] {
            assert!(parse_preparation(bad).is_err());
        }
    }

    #[test]
    fn semantic_check_runs_only_after_end_acknowledgement() {
        let step = std::cell::Cell::new(0);
        after_counter_end(
            || {
                assert_eq!(step.get(), 0);
                step.set(1);
                42
            },
            |value| {
                assert_eq!(step.get(), 1);
                assert_eq!(value, 42);
                step.set(2);
            },
        );
        assert_eq!(step.get(), 2);
    }

    #[test]
    fn expired_settle_timer_cannot_skip_reset_or_final_reset() {
        let mut schedule = Schedule::new(2, 0);
        schedule.begin().unwrap();
        schedule.presented().unwrap();
        // A restore redraw may fail/retry for longer than the old 250ms timer.
        for _ in 0..20 {
            assert!(schedule.begin().is_err());
            assert!(!schedule.take_done());
        }
        schedule.reset_presented().unwrap();
        schedule.begin().unwrap();
        schedule.presented().unwrap();
        assert!(!schedule.take_done());
        assert!(schedule.begin().is_err());
        schedule.reset_presented().unwrap();
        assert!(schedule.take_done());
    }

    fn config() -> Config {
        Config::parse(
            "mdedit-native-0123456789abcdef0123456789abcdef",
            "0123456789abcdef0123456789abcdef",
            "mixed-1mb",
            "total",
            "2",
            "1",
        )
        .unwrap()
    }

    #[test]
    fn config_binds_pipe_to_run_and_bounds_scenario() {
        let cfg = config();
        assert_eq!(cfg.samples, 2);
        assert_eq!(cfg.warmups, 1);
        assert!(!cfg.stages);
        assert!(Config::parse("unrelated", &cfg.run_id, "mixed-1mb", "total", "2", "1").is_err());
        for fixture in ["unknown", "mixed-10mb"] {
            assert!(Config::parse(&cfg.pipe, &cfg.run_id, fixture, "total", "2", "1").is_err());
        }
        for samples in ["0", "11", "NaN", "-1"] {
            assert!(
                Config::parse(&cfg.pipe, &cfg.run_id, "mixed-1mb", "total", samples, "1").is_err()
            );
        }
        assert!(Config::parse(&cfg.pipe, &cfg.run_id, "mixed-1mb", "unknown", "2", "1").is_err());
        assert!(Config::parse(&cfg.pipe, &cfg.run_id, "mixed-1mb", "stages", "2", "4").is_err());
    }

    #[test]
    fn scenario_requires_a_present_for_every_edit() {
        let mut schedule = Schedule::new(2, 1);
        assert_eq!(schedule.begin().unwrap(), Some(("warmup", 0)));
        assert!(schedule.begin().is_err());
        schedule.presented().unwrap();
        assert!(schedule.presented().is_err());
        schedule.reset_presented().unwrap();
        assert_eq!(schedule.begin().unwrap(), Some(("sample", 0)));
        schedule.presented().unwrap();
        schedule.reset_presented().unwrap();
        assert_eq!(schedule.begin().unwrap(), Some(("sample", 1)));
        schedule.presented().unwrap();
        schedule.reset_presented().unwrap();
        assert_eq!(schedule.begin().unwrap(), None);
    }

    #[test]
    fn completion_signal_is_consumed_once_after_the_last_present() {
        let mut schedule = Schedule::new(1, 0);
        assert!(!schedule.take_done());
        assert_eq!(schedule.begin().unwrap(), Some(("sample", 0)));
        assert!(!schedule.take_done());
        schedule.presented().unwrap();
        assert!(!schedule.take_done());
        schedule.reset_presented().unwrap();
        assert!(schedule.take_done());
        assert!(!schedule.take_done());
    }

    #[test]
    fn counter_scopes_must_close_in_lifo_order() {
        let mut stack = ScopeStack::default();
        assert_eq!(stack.begin(1).unwrap(), 0);
        assert_eq!(stack.begin(2).unwrap(), 1);
        assert!(stack.end(1).is_err());
        stack.end(2).unwrap();
        stack.end(1).unwrap();
        assert!(stack.end(1).is_err());
    }

    #[test]
    fn digest_is_stable_over_exact_utf8_bytes() {
        assert_eq!(digest("hello"), 0xa430_d846_80aa_bd0b);
        assert_ne!(digest("한🙂"), digest("한"));
    }
}
