#[cfg(feature = "native-host-profiling")]
macro_rules! host_scope {
    ($stage:literal) => {
        crate::native_profile::Scope::new($stage)
    };
}
#[cfg(not(feature = "native-host-profiling"))]
macro_rules! host_scope {
    ($stage:literal) => {
        ()
    };
}
macro_rules! host_phase {
    ($stage:literal, $work:expr) => {{
        let _native_scope = host_scope!($stage);
        #[cfg(feature = "edit-cost-profiling")]
        let _edit_scope = crate::edit_costs::Scope::new($stage);
        $work
    }};
}
#[cfg(feature = "edit-cost-profiling")]
macro_rules! edit_phase {
    ($stage:literal, $work:expr) => {
        crate::edit_costs::measure($stage, || $work)
    };
}
#[cfg(not(feature = "edit-cost-profiling"))]
macro_rules! edit_phase {
    ($stage:literal, $work:expr) => {
        $work
    };
}
macro_rules! host_work {
    ($kind:ident, $units:expr, $value:expr) => {{
        #[cfg(feature = "native-host-profiling")]
        let _work =
            crate::native_profile::WorkScope::new(crate::native_profile::WorkKind::$kind, $units);
        $value
    }};
}

mod accessibility;
mod anchor_layout;
mod callout_embed_widget;
mod first_refresh;
mod geometry;
mod image_widget;
mod live_preview;
mod math_widget;
#[cfg(feature = "native-host-profiling")]
mod native_profile;
#[cfg(any(
    all(feature = "native-host-profiling", target_os = "windows"),
    feature = "edit-cost-profiling"
))]
#[path = "../../../crates/mdedit-markdown/examples/support/phase8_fixture.rs"]
mod phase8_fixture;
mod refresh_reuse;

mod display_lines;

#[cfg(feature = "edit-cost-profiling")]
mod edit_costs;
#[cfg(feature = "edit-cost-allocation-profiling")]
#[global_allocator]
static EDIT_COST_ALLOCATOR: &stats_alloc::StatsAlloc<std::alloc::System> =
    &stats_alloc::INSTRUMENTED_SYSTEM;
#[cfg(all(test, feature = "edit-cost-profiling"))]
mod edit_costs_tests;

mod trace_capture;

use std::{
    env,
    error::Error,
    ops::Range,
    sync::Arc,
    time::{Duration, Instant},
};

use accessibility::{EditorAccessibilityAction, build_tree_update, translate_action};
use accesskit::ActionRequest;
use accesskit_winit::{
    Adapter as AccessKitAdapter, Event as AccessKitEvent, WindowEvent as AccessKitWindowEvent,
};
use arboard::Clipboard;
use callout_embed_widget::{
    CardTextRole, CardTextSpec, append_callout_rects, append_custom_embed_rects,
    callout_block_layout, callout_geometry, callout_palette, callout_text_specs,
    custom_embed_geometry, custom_embed_text_spec, source_range_newline_count,
};
use cosmic_text::{Align, AttrsList, BufferLine, LineEnding, Motion as CosmicMotion, Scroll};
use geometry::{RectRenderer, ScreenRect};
use glyphon::{
    Attrs, Buffer, Cache, Color, Cursor as CosmicCursor, Family, FontSystem, Metrics, Resolution,
    Shaping, SwashCache, TextArea, TextAtlas, TextBounds, TextRenderer, Viewport, Wrap,
};
use image_widget::{ImageDrawRequest, ImageHostState, ImageWidgetHost};
use live_preview::{LivePreviewState, WidgetBlockReservation};
use math_widget::{MathHostState, MathWidgetHost};
use mdedit_core::{
    Affinity, Anchor, DeleteDirection, Movement, SelectionRange, SelectionSet, TextRange, TextSize,
};
use mdedit_input::{EditorInput, EditorSession};
use mdedit_live::{
    CaretDirection, LayoutPosition, ProjectedWidget, ReflowMeasurement, TableWidgetData,
    WidgetAction, WidgetKind,
};
use mdedit_markdown::SyntaxTableAlignment;
use trace_capture::TraceCapture;
use unicode_segmentation::UnicodeSegmentation;
use wgpu::{
    CommandEncoderDescriptor, CompositeAlphaMode, DeviceDescriptor, Instance, InstanceDescriptor,
    LoadOp, MultisampleState, Operations, PresentMode, RenderPassColorAttachment,
    RenderPassDescriptor, RequestAdapterOptions, SurfaceColorSpace, SurfaceConfiguration,
    TextureFormat, TextureUsages, TextureViewDescriptor,
};
use winit::{
    application::ApplicationHandler,
    dpi::{LogicalSize, PhysicalPosition, PhysicalSize},
    event::{ElementState, Ime, KeyEvent, MouseButton, MouseScrollDelta, WindowEvent},
    event_loop::{ActiveEventLoop, EventLoop, EventLoopProxy},
    keyboard::{Key, KeyCode, ModifiersState, NamedKey, PhysicalKey},
    window::{Window, WindowId},
};

const TEXT_LEFT: f32 = 24.0;
const TEXT_TOP: f32 = 24.0;
const FONT_SIZE: f32 = 22.0;
const LINE_HEIGHT: f32 = 31.0;
const CARET_WIDTH: f32 = 2.0;
const DRAG_SCROLL_MARGIN: f32 = 42.0;
const SELECTION_COLOR: [f32; 4] = [0.18, 0.38, 0.72, 0.55];
const CARET_COLOR: [f32; 4] = [0.96, 0.97, 0.99, 1.0];
const HORIZONTAL_RULE_COLOR: [f32; 4] = [0.48, 0.50, 0.56, 0.92];
const HORIZONTAL_RULE_THICKNESS: f32 = 1.5;
const HORIZONTAL_RULE_INSET: f32 = 8.0;
const TASK_CHECKBOX_SIZE: f32 = 14.0;
const TASK_CHECKBOX_GAP: f32 = 5.0;
const TASK_CHECKBOX_HIT_PADDING: f32 = 5.0;
const TASK_CHECKBOX_BORDER: f32 = 1.5;
const TASK_CHECKBOX_COLOR: [f32; 4] = [0.72, 0.74, 0.80, 0.96];
const TASK_CHECKBOX_CHECKED_COLOR: [f32; 4] = [0.42, 0.72, 0.54, 0.98];
const IMAGE_BLOCK_MAX_HEIGHT: f32 = 360.0;
const IMAGE_BLOCK_MAX_WIDTH: f32 = 720.0;
const IMAGE_BLOCK_PADDING: f32 = 8.0;
const IMAGE_PLACEHOLDER_WIDTH: f32 = 56.0;
const IMAGE_PLACEHOLDER_COLOR: [f32; 4] = [0.45, 0.48, 0.56, 0.90];
const IMAGE_LOADING_COLOR: [f32; 4] = [0.55, 0.60, 0.72, 0.75];
const IMAGE_FAILED_COLOR: [f32; 4] = [0.78, 0.38, 0.38, 0.92];
const MATH_BLOCK_MAX_HEIGHT: f32 = 240.0;
const MATH_BLOCK_MAX_WIDTH: f32 = 720.0;
const MATH_BLOCK_MIN_HEIGHT: f32 = 42.0;
const MATH_BLOCK_PADDING: f32 = 10.0;
const MATH_PLACEHOLDER_WIDTH: f32 = 112.0;
const MATH_LOADING_COLOR: [f32; 4] = [0.54, 0.58, 0.72, 0.78];
const MATH_FAILED_COLOR: [f32; 4] = [0.82, 0.40, 0.40, 0.94];
const TABLE_BLOCK_MAX_WIDTH: f32 = 720.0;
const TABLE_GRID_THICKNESS: f32 = 1.0;
const TABLE_GRID_COLOR: [f32; 4] = [0.36, 0.39, 0.46, 0.92];
const TABLE_HEADER_COLOR: [f32; 4] = [0.12, 0.14, 0.18, 0.96];
const TABLE_CELL_PADDING: f32 = 7.0;
const TABLE_FONT_SIZE: f32 = 17.0;
const TABLE_TEXT_LINE_HEIGHT: f32 = 24.0;
const DEFAULT_IME_DOCUMENT: &str = "IME Lab\n\n한글 / 日本語 / 中文 / English / العربية\n\n여기에 입력해 보세요.\n\n스크롤 테스트 01\n스크롤 테스트 02\n스크롤 테스트 03\n스크롤 테스트 04\n스크롤 테스트 05\n스크롤 테스트 06\n스크롤 테스트 07\n스크롤 테스트 08\n스크롤 테스트 09\n스크롤 테스트 10\n스크롤 테스트 11\n스크롤 테스트 12\n스크롤 테스트 13\n스크롤 테스트 14\n스크롤 테스트 15\n스크롤 테스트 16\n스크롤 테스트 17\n스크롤 테스트 18\n스크롤 테스트 19\n스크롤 테스트 20\n스크롤 테스트 21\n스크롤 테스트 22\n스크롤 테스트 23\n스크롤 테스트 24";
const LIVE_PREVIEW_ACCEPTANCE_DOCUMENT: &str =
    include_str!("../fixtures/live-preview-acceptance.md");

fn initial_document(live_preview_acceptance: bool) -> &'static str {
    if live_preview_acceptance {
        LIVE_PREVIEW_ACCEPTANCE_DOCUMENT
    } else {
        DEFAULT_IME_DOCUMENT
    }
}

fn main() -> Result<(), Box<dyn Error>> {
    #[cfg(feature = "edit-cost-profiling")]
    if edit_costs::maybe_run()? {
        return Ok(());
    }
    #[cfg(feature = "native-host-profiling")]
    native_profile::validate_environment()?;
    let event_loop = EventLoop::<AccessKitEvent>::with_user_event().build()?;
    let mut app = Application::new(event_loop.create_proxy());
    event_loop.run_app(&mut app)?;
    #[cfg(feature = "native-host-profiling")]
    if env::var_os("MDEDIT_NATIVE_PIPE").is_some() {
        eprintln!("[mdedit-native] event loop returned");
    }
    Ok(())
}

struct Application {
    event_loop_proxy: EventLoopProxy<AccessKitEvent>,
    state: Option<WindowState>,
    #[cfg(feature = "native-host-profiling")]
    native_profile: Option<native_profile::Driver>,
}

impl Application {
    fn new(event_loop_proxy: EventLoopProxy<AccessKitEvent>) -> Self {
        Self {
            event_loop_proxy,
            state: None,
            #[cfg(feature = "native-host-profiling")]
            native_profile: None,
        }
    }
}

impl ApplicationHandler<AccessKitEvent> for Application {
    fn resumed(&mut self, event_loop: &ActiveEventLoop) {
        if self.state.is_some() {
            return;
        }

        eprintln!("[mdedit-ime-lab] creating native window");
        let attributes = Window::default_attributes()
            .with_title("mdedit IME Lab")
            .with_inner_size(LogicalSize::new(960.0, 680.0))
            .with_visible(false);
        let window = Arc::new(
            event_loop
                .create_window(attributes)
                .expect("create IME lab window"),
        );
        eprintln!("[mdedit-ime-lab] native window created");
        let accessibility_adapter = AccessKitAdapter::with_event_loop_proxy(
            event_loop,
            &window,
            self.event_loop_proxy.clone(),
        );
        eprintln!("[mdedit-ime-lab] AccessKit adapter created");
        window.set_visible(true);
        window.set_ime_allowed(true);

        #[cfg(feature = "native-host-profiling")]
        {
            self.native_profile =
                native_profile::Driver::connect(&window).expect("connect native observer");
        }

        let state = pollster::block_on(WindowState::new(
            window,
            event_loop,
            accessibility_adapter,
            #[cfg(feature = "native-host-profiling")]
            self.native_profile
                .as_ref()
                .map(native_profile::Driver::source),
        ));
        state.window.request_redraw();
        self.state = Some(state);
    }

    fn window_event(
        &mut self,
        event_loop: &ActiveEventLoop,
        _window_id: WindowId,
        event: WindowEvent,
    ) {
        let Some(state) = self.state.as_mut() else {
            return;
        };

        state
            .accessibility_adapter
            .process_event(&state.window, &event);

        match event {
            WindowEvent::CloseRequested => {
                eprintln!("[mdedit-ime-lab] close requested");
                state.prepare_for_window_teardown();
                event_loop.exit();
            }
            WindowEvent::Resized(size) => state.resize(size),
            WindowEvent::Focused(focused) => state.set_focused(focused),
            WindowEvent::ModifiersChanged(modifiers) => {
                state.modifiers = modifiers.state();
            }
            WindowEvent::Ime(ime) => state.handle_ime(ime),
            WindowEvent::KeyboardInput { event, .. } => {
                if state.ime_trace_enabled {
                    eprintln!(
                        "[mdedit-ime] key state={:?} repeat={} logical={:?} physical={:?} text={:?} composition={}",
                        event.state,
                        event.repeat,
                        event.logical_key,
                        event.physical_key,
                        event.text,
                        state.session.composition().is_some(),
                    );
                }

                if event.state == ElementState::Pressed {
                    if !event.repeat {
                        state.begin_latency_probe(event.logical_key.as_ref());
                    }
                    state.handle_key(&event);
                    if !event.repeat {
                        state.mark_latency_input_handled();
                    }
                }
            }
            WindowEvent::CursorMoved { position, .. } => {
                state.cursor_position = position;
                if state.dragging {
                    state.extend_drag_selection();
                }
            }
            WindowEvent::MouseInput {
                state: button_state,
                button: MouseButton::Left,
                ..
            } => match button_state {
                ElementState::Pressed => state.begin_drag_selection(),
                ElementState::Released => state.dragging = false,
            },
            WindowEvent::MouseWheel { delta, .. } => state.scroll(delta),
            WindowEvent::RedrawRequested => {
                state.mark_latency_redraw_received();
                let continue_drag_scroll = state.continue_drag_auto_scroll();
                let render_result = state.render();
                state.finish_latency_probe();
                if let Err(error) = render_result {
                    eprintln!("render error: {error}");
                }
                if continue_drag_scroll {
                    state.request_redraw();
                }
            }
            _ => {}
        }
    }

    fn user_event(&mut self, _event_loop: &ActiveEventLoop, event: AccessKitEvent) {
        let Some(state) = self.state.as_mut() else {
            return;
        };
        if event.window_id != state.window.id() {
            return;
        }

        match event.window_event {
            AccessKitWindowEvent::InitialTreeRequested => state.update_accessibility_tree(),
            AccessKitWindowEvent::ActionRequested(request) => {
                state.handle_accessibility_action(request);
            }
            AccessKitWindowEvent::AccessibilityDeactivated => {}
        }
    }

    #[cfg(feature = "native-host-profiling")]
    fn about_to_wait(&mut self, event_loop: &ActiveEventLoop) {
        if let (Some(driver), Some(state)) = (self.native_profile.as_mut(), self.state.as_mut()) {
            driver.tick(state, event_loop);
        }
    }
}

struct WindowState {
    instance: Instance,
    device: wgpu::Device,
    queue: wgpu::Queue,
    surface: wgpu::Surface<'static>,
    surface_config: SurfaceConfiguration,

    font_system: FontSystem,
    swash_cache: SwashCache,
    viewport: Viewport,
    atlas: TextAtlas,
    text_renderer: TextRenderer,
    rect_renderer: RectRenderer,
    image_widgets: ImageWidgetHost,
    math_widgets: MathWidgetHost,
    text_buffer: Buffer,
    accessibility_adapter: AccessKitAdapter,

    session: EditorSession,
    live_preview: LivePreviewState,
    trace_capture: Option<TraceCapture>,
    clipboard: Option<Clipboard>,
    modifiers: ModifiersState,
    cursor_position: PhysicalPosition<f64>,
    drag_anchor: Option<Anchor>,
    dragging: bool,

    display_text: String,
    preedit_text: Option<String>,
    preedit_range: Option<Range<usize>>,
    caret_xy: (f32, f32),
    caret_height: f32,
    preferred_x: Option<f32>,
    ensure_caret_visible: bool,
    layout_dirty: bool,
    text_render_dirty: bool,
    viewport_dirty: bool,
    window_title: String,
    latency_trace_enabled: bool,
    latency_probe: Option<LatencyProbe>,
    ime_trace_enabled: bool,
    live_preview_trace_enabled: bool,
    pending_ime_viewport_anchor: Option<ImeViewportAnchor>,
    pending_history_viewport_anchor: Option<ImeViewportAnchor>,
    pending_widget_viewport_anchor: Option<ImeViewportAnchor>,
    #[cfg(target_os = "macos")]
    deferred_composition_text: DeferredCompositionText,

    // The window is intentionally last so the surface is dropped first.
    window: Arc<Window>,
}

impl WindowState {
    async fn new(
        window: Arc<Window>,
        event_loop: &ActiveEventLoop,
        accessibility_adapter: AccessKitAdapter,
        #[cfg(feature = "native-host-profiling")] native_source: Option<&str>,
    ) -> Self {
        let physical_size = window.inner_size();

        eprintln!("[mdedit-ime-lab] wgpu: creating instance");
        let mut instance_descriptor = InstanceDescriptor::new_with_display_handle(Box::new(
            event_loop.owned_display_handle(),
        ));
        apply_platform_backend_default(&mut instance_descriptor);
        let instance_descriptor = instance_descriptor.with_env();
        eprintln!(
            "[mdedit-ime-lab] wgpu: enabled backends={:?}",
            instance_descriptor.backends
        );
        let instance = Instance::new(instance_descriptor);
        eprintln!("[mdedit-ime-lab] wgpu: instance created; requesting adapter");
        let adapter = instance
            .request_adapter(&RequestAdapterOptions::default())
            .await
            .expect("request graphics adapter");
        let adapter_info = adapter.get_info();
        eprintln!(
            "[mdedit-ime-lab] wgpu: adapter={} backend={:?} device_type={:?}",
            adapter_info.name, adapter_info.backend, adapter_info.device_type
        );
        eprintln!("[mdedit-ime-lab] wgpu: requesting device");
        let (device, queue) = adapter
            .request_device(&DeviceDescriptor::default())
            .await
            .expect("request graphics device");
        eprintln!("[mdedit-ime-lab] wgpu: device created; creating surface");

        let surface = instance
            .create_surface(window.clone())
            .expect("create window surface");
        eprintln!("[mdedit-ime-lab] wgpu: surface created");
        let capabilities = surface.get_capabilities(&adapter);
        let present_mode = choose_present_mode(&capabilities.present_modes);
        eprintln!(
            "[mdedit-ime-lab] wgpu: supported present modes={:?}; selected={:?}",
            capabilities.present_modes, present_mode
        );

        let format = TextureFormat::Bgra8UnormSrgb;
        let surface_config = SurfaceConfiguration {
            usage: TextureUsages::RENDER_ATTACHMENT,
            format,
            width: physical_size.width.max(1),
            height: physical_size.height.max(1),
            present_mode,
            alpha_mode: CompositeAlphaMode::Opaque,
            view_formats: vec![],
            // Text-editor interaction is latency-sensitive. Avoid queueing a second
            // frame behind the compositor regardless of the selected present mode.
            desired_maximum_frame_latency: 1,
            color_space: SurfaceColorSpace::Auto,
        };
        eprintln!("[mdedit-ime-lab] wgpu: configuring surface");
        surface.configure(&device, &surface_config);
        eprintln!("[mdedit-ime-lab] wgpu: surface configured; creating text renderer");

        let mut font_system = FontSystem::new();
        let swash_cache = SwashCache::new();
        let cache = Cache::new(&device);
        let viewport = Viewport::new(&device, &cache);
        let mut atlas = TextAtlas::new(&device, &queue, &cache, format);
        let text_renderer =
            TextRenderer::new(&mut atlas, &device, MultisampleState::default(), None);
        let rect_renderer = RectRenderer::new(&device, format);
        let image_ready_delay = image_ready_delay();
        if !image_ready_delay.is_zero() {
            eprintln!(
                "[mdedit-ime-lab] image ready acceptance delay enabled: {} ms",
                image_ready_delay.as_millis()
            );
        }
        let image_widgets = ImageWidgetHost::new(
            &device,
            format,
            window.clone(),
            image_base_dir(),
            image_ready_delay,
        );
        let math_widgets = MathWidgetHost::new(window.clone());
        eprintln!("[mdedit-ime-lab] wgpu: render resources created");

        let mut text_buffer = Buffer::new(&mut font_system, Metrics::new(FONT_SIZE, LINE_HEIGHT));
        text_buffer.set_wrap(Wrap::Word);
        text_buffer.set_size(
            Some(surface_config.width as f32 - TEXT_LEFT * 2.0),
            Some(surface_config.height as f32 - TEXT_TOP * 2.0),
        );

        let live_preview_acceptance = env_flag("MDEDIT_LIVE_PREVIEW_ACCEPTANCE");
        let initial_document = initial_document(live_preview_acceptance);
        #[cfg(feature = "native-host-profiling")]
        let initial_document = native_source.unwrap_or(initial_document);
        if live_preview_acceptance {
            eprintln!("[mdedit-ime-lab] live preview acceptance fixture enabled");
        }

        let mut session = EditorSession::new(initial_document).expect("create editor session");
        let initial_caret = if cfg!(feature = "native-host-profiling")
            && env::var_os("MDEDIT_NATIVE_PIPE").is_some()
        {
            TextSize::ZERO
        } else if live_preview_acceptance && !image_ready_delay.is_zero() {
            initial_document
                .find("This sentence must stay below")
                .and_then(|offset| TextSize::try_from_usize(offset).ok())
                .unwrap_or(TextSize::new(0))
        } else if live_preview_acceptance {
            initial_document
                .find("Use this document")
                .and_then(|offset| TextSize::try_from_usize(offset).ok())
                .unwrap_or(TextSize::new(0))
        } else {
            session.document().len().expect("document length")
        };
        session.set_caret(Anchor::new(initial_caret, Affinity::After));
        let trace_capture = TraceCapture::from_env(&session);

        let mut state = Self {
            instance,
            device,
            queue,
            surface,
            surface_config,
            font_system,
            swash_cache,
            viewport,
            atlas,
            text_renderer,
            rect_renderer,
            image_widgets,
            math_widgets,
            text_buffer,
            accessibility_adapter,
            session,
            live_preview: LivePreviewState::new(),
            trace_capture,
            clipboard: Clipboard::new().ok(),
            modifiers: ModifiersState::empty(),
            cursor_position: PhysicalPosition::new(0.0, 0.0),
            drag_anchor: None,
            dragging: false,
            display_text: String::new(),
            preedit_text: None,
            preedit_range: None,
            caret_xy: (0.0, 0.0),
            caret_height: LINE_HEIGHT,
            preferred_x: None,
            ensure_caret_visible: true,
            layout_dirty: true,
            text_render_dirty: true,
            viewport_dirty: true,
            window_title: String::new(),
            latency_trace_enabled: env_flag("MDEDIT_LATENCY_TRACE"),
            latency_probe: None,
            ime_trace_enabled: env_flag("MDEDIT_IME_TRACE"),
            live_preview_trace_enabled: env_flag("MDEDIT_LIVE_PREVIEW_TRACE"),
            pending_ime_viewport_anchor: None,
            pending_history_viewport_anchor: None,
            pending_widget_viewport_anchor: None,
            #[cfg(target_os = "macos")]
            deferred_composition_text: DeferredCompositionText::default(),
            window,
        };

        state.refresh_layout(false, None);
        eprintln!("[mdedit-ime-lab] initialization complete");
        state
    }

    fn prepare_for_window_teardown(&mut self) {
        // winit 0.30.x can receive a late NSTextInputClient::insertText callback
        // while a macOS window is being dropped with marked text active. Disable
        // IME while the native window is still alive so AppKit clears marked text
        // before teardown (rust-windowing/winit#4626).
        self.window.set_ime_allowed(false);
        self.session.cancel_composition();
    }

    fn set_focused(&mut self, focused: bool) {
        if focused {
            self.window.set_ime_allowed(true);
        }

        if let Err(error) = self.apply_input(EditorInput::Focused(focused)) {
            eprintln!("focus input error: {error}");
        }

        if !focused {
            // Finalize the editor-side preedit before AppKit clears its marked
            // text state. This matches native text-input semantics more closely
            // and avoids silently discarding visible composition on focus loss.
            self.window.set_ime_allowed(false);
        }

        self.preferred_x = None;
        self.ensure_caret_visible = focused;
        self.request_redraw();
    }

    fn resize(&mut self, size: PhysicalSize<u32>) {
        if size.width == 0 || size.height == 0 {
            return;
        }

        self.surface_config.width = size.width;
        self.surface_config.height = size.height;
        self.surface.configure(&self.device, &self.surface_config);
        self.text_buffer.set_size(
            Some((size.width as f32 - TEXT_LEFT * 2.0).max(1.0)),
            Some((size.height as f32 - TEXT_TOP * 2.0).max(1.0)),
        );
        self.layout_dirty = true;
        self.text_render_dirty = true;
        self.viewport_dirty = true;
        self.ensure_caret_visible = true;
        self.request_redraw();
    }

    fn handle_ime(&mut self, ime: Ime) {
        if self.ime_trace_enabled {
            eprintln!("[mdedit-ime] event={ime:?}");
        }

        // IME preedit is an overlay on the canonical document. Rebuilding the
        // projected cosmic-text buffer must therefore never choose a different
        // viewport just because the temporary preedit changed shaping. Keep the
        // exact scroll through the whole IME transition, including Disabled;
        // ordinary post-composition editing can resume caret-follow afterwards.
        let preserve_viewport = matches!(&ime, Ime::Preedit(_, _) | Ime::Commit(_) | Ime::Disabled);
        if preserve_viewport {
            self.pending_ime_viewport_anchor = Some(ImeViewportAnchor {
                scroll: self.text_buffer.scroll(),
            });
        }

        #[cfg(target_os = "macos")]
        let previous_preedit = self
            .session
            .composition()
            .map(|composition| composition.preedit().to_owned());
        #[cfg(target_os = "macos")]
        let transition = ImeTransition::from_event(&ime);

        let input = match ime {
            Ime::Enabled => EditorInput::ImeEnabled,
            Ime::Preedit(text, selection) => EditorInput::ImePreedit {
                text,
                selection: selection.map(|(start, end)| start..end),
            },
            Ime::Commit(text) => EditorInput::ImeCommit(text),
            Ime::Disabled => EditorInput::ImeDisabled,
        };

        if let Err(error) = self.apply_input(input) {
            eprintln!("IME input error: {error}");
        }

        #[cfg(target_os = "macos")]
        match transition {
            ImeTransition::Preedit(text) => {
                self.deferred_composition_text
                    .observe_preedit(previous_preedit.as_deref(), &text);
            }
            ImeTransition::Commit(text) => {
                if let Some(deferred) = self.deferred_composition_text.take_after_commit(&text) {
                    if self.ime_trace_enabled {
                        eprintln!(
                            "[mdedit-ime] replaying deferred printable key after composition commit: {deferred:?}"
                        );
                    }
                    if let Err(error) = self.apply_input(EditorInput::InsertText(deferred)) {
                        eprintln!("deferred post-composition input error: {error}");
                    }
                }
            }
            ImeTransition::Disabled => self.deferred_composition_text.clear(),
            ImeTransition::Enabled => {}
        }

        self.preferred_x = None;
        self.ensure_caret_visible = self.pending_ime_viewport_anchor.is_none();
        self.request_redraw();
    }

    fn handle_key(&mut self, event: &KeyEvent) {
        let key = event.logical_key.as_ref();
        let text = event.text.as_deref();
        let shortcut = self.modifiers.control_key() || self.modifiers.super_key();
        let extend = self.modifiers.shift_key();

        // Native IMEs own ordinary editing/candidate-navigation keys while
        // visible preedit is active. A trailing empty Preedit is only a clearing
        // boundary; if a raw key follows it, end that empty composition and let
        // the editor handle the key normally.
        if !shortcut {
            if self
                .session
                .composition()
                .is_some_and(|composition| !composition.preedit().is_empty())
            {
                #[cfg(target_os = "macos")]
                if !self.modifiers.alt_key()
                    && self.deferred_composition_text.capture(text)
                    && self.ime_trace_enabled
                {
                    eprintln!(
                        "[mdedit-ime] deferred printable key until composition commit: {text:?}"
                    );
                }
                return;
            }
            if self.session.composition().is_some() {
                self.session.cancel_composition();
            }
        }

        let handled = if shortcut {
            self.handle_shortcut(key, &event.physical_key)
        } else {
            match key {
                Key::Named(NamedKey::ArrowLeft) => {
                    self.move_cursor_horizontal_visual(-1, extend);
                    true
                }
                Key::Named(NamedKey::ArrowRight) => {
                    self.move_cursor_horizontal_visual(1, extend);
                    true
                }
                Key::Named(NamedKey::ArrowUp) => {
                    self.move_cursor_vertical(-1, extend);
                    true
                }
                Key::Named(NamedKey::ArrowDown) => {
                    self.move_cursor_vertical(1, extend);
                    true
                }
                Key::Named(NamedKey::Home) => {
                    self.move_cursor(Movement::LineStart, extend);
                    true
                }
                Key::Named(NamedKey::End) => {
                    self.move_cursor(Movement::LineEnd, extend);
                    true
                }
                Key::Named(NamedKey::Backspace) => {
                    self.delete(DeleteDirection::Backward);
                    true
                }
                Key::Named(NamedKey::Delete) => {
                    self.delete(DeleteDirection::Forward);
                    true
                }
                Key::Named(NamedKey::Enter) => {
                    self.insert_text("\n");
                    true
                }
                Key::Named(NamedKey::Tab) => {
                    self.insert_text("\t");
                    true
                }
                _ => false,
            }
        };

        if !handled
            && !self.modifiers.control_key()
            && !self.modifiers.super_key()
            && !self.modifiers.alt_key()
            && let Some(text) = text.filter(|text| !text.chars().all(char::is_control))
        {
            self.insert_text(text);
        }
    }

    fn handle_shortcut(&mut self, key: Key<&str>, physical_key: &PhysicalKey) -> bool {
        let Some(character) = shortcut_character(key, physical_key) else {
            return false;
        };

        if character == 'z' {
            let before = self.session.selections().clone();
            let result = if self.modifiers.shift_key() {
                self.apply_input(EditorInput::Redo)
            } else {
                self.apply_input(EditorInput::Undo)
            };
            if let Err(error) = result {
                eprintln!("history error: {error}");
            }
            self.after_history_action(&before);
            return true;
        }

        if character == 'y' {
            let before = self.session.selections().clone();
            if let Err(error) = self.apply_input(EditorInput::Redo) {
                eprintln!("redo error: {error}");
            }
            self.after_history_action(&before);
            return true;
        }

        if character == 'a' {
            let end = self.session.document().len().expect("document length");
            let selection = SelectionSet::new(
                vec![SelectionRange {
                    anchor: Anchor::new(TextSize::ZERO, Affinity::Before),
                    head: Anchor::new(end, Affinity::After),
                }],
                0,
            )
            .expect("select all");
            if let Err(error) = self.apply_input(EditorInput::SetSelection(selection)) {
                eprintln!("select all error: {error}");
            }
            self.after_caret_action();
            return true;
        }

        if character == 'c' {
            self.copy_selection(false);
            return true;
        }

        if character == 'x' {
            self.copy_selection(true);
            return true;
        }

        if character == 'v' {
            if let Some(clipboard) = self.clipboard.as_mut() {
                match clipboard.get_text() {
                    Ok(text) => self.insert_text(&text),
                    Err(error) => eprintln!("clipboard paste error: {error}"),
                }
            }
            return true;
        }

        false
    }

    fn copy_selection(&mut self, cut: bool) {
        let selection = self.session.selections().primary();
        let (start, end) = selection.ordered_offsets();
        if start == end {
            return;
        }

        let range = TextRange::new(start, end).expect("ordered selection");
        let Ok(text) = self.session.document().slice(range) else {
            return;
        };

        if let Some(clipboard) = self.clipboard.as_mut()
            && let Err(error) = clipboard.set_text(text)
        {
            eprintln!("clipboard copy error: {error}");
            return;
        }

        if cut {
            self.delete(DeleteDirection::Backward);
        }
    }

    fn insert_text(&mut self, text: &str) {
        if let Err(error) = self.apply_input(EditorInput::InsertText(text.to_owned())) {
            eprintln!("insert error: {error}");
        }
        self.after_caret_action();
    }

    fn move_cursor(&mut self, movement: Movement, extend: bool) {
        if let Err(error) = self.apply_input(EditorInput::Move { movement, extend }) {
            eprintln!("movement error: {error}");
        }
        self.after_caret_action();
    }

    fn move_cursor_horizontal_visual(&mut self, direction: i32, extend: bool) {
        self.session.cancel_composition();
        self.refresh_layout_with_widgets();

        let primary = self.session.selections().primary();
        let Some(display_offset) = self
            .live_preview
            .source_anchor_to_display(&self.session, primary.head)
        else {
            return;
        };
        let cursor = display_offset_to_cursor(&self.display_text, display_offset);

        let projected_head = visual_horizontal_target(
            &mut self.text_buffer,
            &mut self.font_system,
            cursor,
            direction,
        )
        .and_then(|target_cursor| {
            let target_offset = cursor_to_display_offset(&self.display_text, target_cursor)?;
            self.live_preview.display_to_source_anchor(
                &self.session,
                target_offset,
                cosmic_to_core_affinity(target_cursor.affinity),
            )
        });

        let fallback_direction = if direction < 0 {
            CaretDirection::Backward
        } else {
            CaretDirection::Forward
        };
        let head = projected_head
            .filter(|head| head.offset != primary.head.offset)
            .or_else(|| {
                self.live_preview
                    .move_source_caret(&self.session, primary.head, fallback_direction)
            });

        let Some(head) = head else {
            return;
        };
        let selection = if extend {
            SelectionRange {
                anchor: primary.anchor,
                head,
            }
        } else {
            SelectionRange::caret(head)
        };

        match SelectionSet::new(vec![selection], 0) {
            Ok(selection) => {
                if let Err(error) = self.apply_input(EditorInput::SetSelection(selection)) {
                    eprintln!("horizontal selection input error: {error}");
                    return;
                }
            }
            Err(error) => {
                eprintln!("horizontal selection error: {error}");
                return;
            }
        }

        self.preferred_x = None;
        self.ensure_caret_visible = true;
        self.request_redraw();
    }

    fn move_cursor_vertical(&mut self, direction: i32, extend: bool) {
        self.session.cancel_composition();
        self.ensure_caret_visible = true;
        self.refresh_layout_with_widgets();

        let primary = self.session.selections().primary();
        let Some(display_offset) = self
            .live_preview
            .source_anchor_to_display(&self.session, primary.head)
        else {
            return;
        };
        let cursor = display_offset_to_cursor(&self.display_text, display_offset);
        self.text_buffer
            .shape_until_cursor(&mut self.font_system, cursor, false);

        let Some((current_x, current_top, current_height)) =
            self.text_buffer.layout_runs().find_map(|run| {
                run.cursor_position(&cursor)
                    .map(|x| (x, run.line_top, run.line_height))
            })
        else {
            return;
        };

        let preferred_x = self.preferred_x.unwrap_or(current_x);
        self.preferred_x = Some(preferred_x);

        let target_cursor = vertical_target_cursor(
            &mut self.text_buffer,
            &mut self.font_system,
            cursor,
            preferred_x,
            current_top,
            current_height,
            direction,
        );

        let projected_head = target_cursor.and_then(|target_cursor| {
            let target_offset = cursor_to_display_offset(&self.display_text, target_cursor)?;
            self.live_preview.display_to_source_anchor(
                &self.session,
                target_offset,
                cosmic_to_core_affinity(target_cursor.affinity),
            )
        });

        let fallback_direction = if direction < 0 {
            CaretDirection::Backward
        } else {
            CaretDirection::Forward
        };
        let head = projected_head
            .filter(|head| head.offset != primary.head.offset)
            .or_else(|| {
                self.live_preview
                    .move_source_caret(&self.session, primary.head, fallback_direction)
            });

        let Some(head) = head else {
            return;
        };
        let selection = if extend {
            SelectionRange {
                anchor: primary.anchor,
                head,
            }
        } else {
            SelectionRange::caret(head)
        };

        match SelectionSet::new(vec![selection], 0) {
            Ok(selection) => {
                if let Err(error) = self.apply_input(EditorInput::SetSelection(selection)) {
                    eprintln!("vertical selection input error: {error}");
                    return;
                }
            }
            Err(error) => {
                eprintln!("vertical selection error: {error}");
                return;
            }
        }

        self.ensure_caret_visible = true;
        self.request_redraw();
    }

    fn delete(&mut self, direction: DeleteDirection) {
        if let Err(error) = self.apply_input(EditorInput::Delete(direction)) {
            eprintln!("delete error: {error}");
        }
        self.after_caret_action();
    }

    fn after_caret_action(&mut self) {
        self.preferred_x = None;
        self.ensure_caret_visible = true;
        self.request_redraw();
    }

    fn after_history_action(&mut self, before: &SelectionSet) {
        self.preferred_x = None;
        self.pending_history_viewport_anchor =
            history_viewport_anchor(before, self.session.selections(), self.text_buffer.scroll());
        self.ensure_caret_visible = self.pending_history_viewport_anchor.is_none();
        self.request_redraw();
    }

    fn scroll(&mut self, delta: MouseScrollDelta) {
        let pixels = match delta {
            MouseScrollDelta::LineDelta(_, y) => -y * LINE_HEIGHT * 3.0,
            MouseScrollDelta::PixelDelta(position) => -position.y as f32,
        };

        if pixels.abs() < f32::EPSILON {
            return;
        }

        let mut scroll = self.text_buffer.scroll();
        scroll.vertical += pixels;
        self.text_buffer.set_scroll(scroll);
        self.text_buffer
            .shape_until_scroll(&mut self.font_system, false);
        self.layout_dirty = false;
        self.text_render_dirty = true;
        self.ensure_caret_visible = false;
        self.request_redraw();
    }

    fn begin_drag_selection(&mut self) {
        if self.activate_widget_at_pointer() {
            self.drag_anchor = None;
            self.dragging = false;
            return;
        }

        let Some(anchor) = self.hit_test_source_anchor() else {
            return;
        };
        self.drag_anchor = Some(anchor);
        self.dragging = true;
        if let Err(error) = self.apply_input(EditorInput::SetSelection(SelectionSet::caret(anchor)))
        {
            eprintln!("drag caret input error: {error}");
            return;
        }
        self.preferred_x = None;
        self.ensure_caret_visible = false;
        self.request_redraw();
    }

    fn extend_drag_selection(&mut self) {
        self.auto_scroll_drag();
        self.update_drag_selection_from_pointer();
        self.request_redraw();
    }

    fn continue_drag_auto_scroll(&mut self) -> bool {
        if !self.dragging || !self.auto_scroll_drag() {
            return false;
        }

        self.update_drag_selection_from_pointer();
        true
    }

    fn update_drag_selection_from_pointer(&mut self) {
        let Some(drag_anchor) = self.drag_anchor else {
            return;
        };
        let Some(head) = self.hit_test_source_anchor() else {
            return;
        };

        let selection = SelectionSet::new(
            vec![SelectionRange {
                anchor: drag_anchor,
                head,
            }],
            0,
        )
        .expect("drag selection");
        if let Err(error) = self.apply_input(EditorInput::SetSelection(selection)) {
            eprintln!("drag selection input error: {error}");
            return;
        }
        self.preferred_x = None;
        self.ensure_caret_visible = false;
    }

    fn auto_scroll_drag(&mut self) -> bool {
        let pointer_y = self.cursor_position.y as f32;
        let viewport_top = TEXT_TOP;
        let viewport_bottom = self.surface_config.height as f32 - TEXT_TOP;

        let signed_factor = if pointer_y < viewport_top + DRAG_SCROLL_MARGIN {
            -((viewport_top + DRAG_SCROLL_MARGIN - pointer_y) / DRAG_SCROLL_MARGIN)
        } else if pointer_y > viewport_bottom - DRAG_SCROLL_MARGIN {
            (pointer_y - (viewport_bottom - DRAG_SCROLL_MARGIN)) / DRAG_SCROLL_MARGIN
        } else {
            return false;
        };

        let factor = signed_factor.abs().clamp(0.15, 2.5) * signed_factor.signum();
        let pixels = LINE_HEIGHT * 0.35 * factor;
        let before = self.text_buffer.scroll();
        let mut scroll = before;
        scroll.vertical += pixels;
        self.text_buffer.set_scroll(scroll);
        self.text_buffer
            .shape_until_scroll(&mut self.font_system, false);
        self.layout_dirty = false;
        self.text_render_dirty = true;
        self.ensure_caret_visible = false;

        self.text_buffer.scroll() != before
    }

    fn hit_test_source_anchor(&mut self) -> Option<Anchor> {
        self.refresh_layout_with_widgets();

        let width = (self.surface_config.width as f32 - TEXT_LEFT * 2.0).max(1.0);
        let height = (self.surface_config.height as f32 - TEXT_TOP * 2.0).max(1.0);
        let x = (self.cursor_position.x as f32 - TEXT_LEFT).clamp(0.0, width - 0.001);
        let y = (self.cursor_position.y as f32 - TEXT_TOP).clamp(0.0, height - 0.001);

        self.text_buffer
            .shape_until_scroll(&mut self.font_system, false);
        let cursor = self.text_buffer.hit(x, y)?;
        let display_offset = cursor_to_display_offset(&self.display_text, cursor)?;
        self.live_preview
            .display_to_source_anchor(&self.session, display_offset, Affinity::After)
    }

    fn refresh_layout_with_widgets(&mut self) {
        let scroll_before = self.text_buffer.scroll();
        let staged = stage_widget_projection(
            &mut self.live_preview,
            &self.session,
            self.pending_ime_viewport_anchor,
            self.ensure_caret_visible && self.pending_history_viewport_anchor.is_none(),
        );
        if !staged {
            self.refresh_layout(false, None);
        }
        // The old first layout followed an ordinary keyboard edit. Preserve
        // its caret only if the final widget anchor will hide it (e.g. a long
        // paste). Map it now, before the reservation key changes.
        let provisional_caret = (staged && self.pending_ime_viewport_anchor.is_none()).then(|| {
            self.live_preview
                .display_caret_offset(&self.session)
                .unwrap_or_else(|| self.session.selections().primary().head.offset.to_usize())
        });
        host_phase!("widget_sync", {
            self.sync_image_widgets();
            self.sync_math_widgets();
        });
        let reservations_changed = host_phase!(
            "widget_reservations",
            self.update_block_widget_reservations()
        );
        if let Some(anchor) =
            widget_reservation_viewport_anchor(scroll_before, reservations_changed)
        {
            self.pending_widget_viewport_anchor = Some(anchor);
        }
        // Even if every widget preceded the edit, the staged text is still unpublished.
        if staged || reservations_changed {
            self.refresh_layout(staged, provisional_caret.filter(|_| reservations_changed));
        }
    }

    fn refresh_layout(&mut self, staged: bool, provisional_caret: Option<usize>) {
        let _native_scope = host_scope!("layout_refresh");
        let provisional = provisional_caret.and_then(|offset| {
            self.live_preview
                .display_text()
                .map(|text| ProvisionalCaret::capture(&self.text_buffer, text, offset))
        });
        let scroll_before = self.text_buffer.scroll();
        let ime_viewport_anchor = self.pending_ime_viewport_anchor.take();
        let history_viewport_anchor = self.pending_history_viewport_anchor.take();
        let widget_viewport_anchor = self.pending_widget_viewport_anchor.take();
        let viewport_anchor = layout_viewport_anchor(
            staged,
            ime_viewport_anchor,
            history_viewport_anchor,
            widget_viewport_anchor,
        );
        let next_preedit_text = self
            .session
            .composition()
            .map(|composition| composition.preedit());

        let (projection_changed, reflow) =
            match host_phase!("live_refresh", self.live_preview.refresh(&self.session)) {
                // A reservation-only reflow would refer to the unpublished,
                // provisional display, not the rows currently in the buffer.
                Ok(_) if staged => {
                    // A changed widget payload can leave the final display bytes identical.
                    self.text_render_dirty = true;
                    (true, None)
                }
                Ok(refresh) => (refresh.changed(), refresh.reflow()),
                Err(error) => {
                    eprintln!("[mdedit-ime-lab] live preview projection error: {error}");
                    (false, None)
                }
            };
        let reflow_before = reflow.and_then(|reflow| {
            let _scope = host_scope!("reflow_before");
            measure_layout_position(
                &mut self.text_buffer,
                &mut self.font_system,
                &self.display_text,
                reflow.before_display_offset(),
            )
            .map(|position| (reflow, position))
        });

        let (next_display_text, next_preedit_range, display_changed) =
            host_phase!("display_copy", {
                let next_display_text = self
                    .live_preview
                    .display_text()
                    .map(str::to_owned)
                    .unwrap_or_else(|| {
                        self.session
                            .display_text()
                            .unwrap_or_else(|_| self.session.document().text())
                    });
                let next_preedit_range = self.live_preview.preedit_range();
                let display_changed = self.display_text != next_display_text
                    || self.preedit_range != next_preedit_range;
                (next_display_text, next_preedit_range, display_changed)
            });

        if self.live_preview_trace_enabled && display_changed {
            let primary = self.session.selections().primary();
            let projected_anchor = self
                .live_preview
                .source_anchor_to_display(&self.session, primary.anchor);
            let projected_head = self
                .live_preview
                .source_anchor_to_display(&self.session, primary.head);
            let reflow_offsets =
                reflow.map(|value| (value.before_display_offset(), value.after_display_offset()));

            eprintln!(
                "[mdedit-live-preview] projection_changed={projection_changed} source_len={} display_len={} source_selection={}..{} projected_selection={projected_anchor:?}..{projected_head:?} preedit={next_preedit_range:?} reflow={reflow_offsets:?}",
                self.session.document().text().len(),
                next_display_text.len(),
                primary.anchor.offset.to_usize(),
                primary.head.offset.to_usize(),
            );
        }

        if display_changed {
            let _scope = host_scope!("buffer_update");
            let old_scroll = viewport_anchor
                .map(|anchor| anchor.scroll)
                .unwrap_or_else(|| self.text_buffer.scroll());

            let normal = Attrs::new()
                .family(Family::SansSerif)
                .color(Color::rgb(210, 214, 220));

            let preedit = normal.clone().color(Color::rgb(255, 214, 102));
            let touched = sync_changed_display_lines(
                &mut self.text_buffer,
                &self.display_text,
                self.preedit_range.as_ref(),
                &next_display_text,
                next_preedit_range.as_ref(),
                &normal,
                &preedit,
            );
            self.display_text = next_display_text;
            self.preedit_text = next_preedit_text.map(str::to_owned);
            self.preedit_range = next_preedit_range;

            if touched.is_none() {
                rebuild_buffer_text(
                    &mut self.text_buffer,
                    &self.display_text,
                    self.preedit_range.as_ref(),
                    &normal,
                    &preedit,
                );
                self.text_buffer.set_scroll(old_scroll);
            }

            self.layout_dirty = true;
            self.text_render_dirty = true;
        }

        if viewport_anchor.is_none()
            && let Some((reflow, before)) = reflow_before
        {
            let _scope = host_scope!("reflow_after");
            if let Some(after) = measure_layout_position(
                &mut self.text_buffer,
                &mut self.font_system,
                &self.display_text,
                reflow.after_display_offset(),
            ) {
                let measurement = ReflowMeasurement::new(reflow.anchor(), before, after);
                if let Some(adjustment) = measurement.scroll_adjustment()
                    && adjustment.block().abs() > f32::EPSILON
                {
                    let mut scroll = self.text_buffer.scroll();
                    scroll.vertical += adjustment.block();
                    self.text_buffer.set_scroll(scroll);
                    self.text_buffer
                        .shape_until_scroll(&mut self.font_system, false);
                    self.layout_dirty = false;
                    self.text_render_dirty = true;
                }
            }
        }

        let (display_caret, cursor) = host_phase!("caret_map", {
            let display_caret = self
                .live_preview
                .display_caret_offset(&self.session)
                .unwrap_or_else(|| self.session.selections().primary().head.offset.to_usize());
            (
                display_caret,
                display_offset_to_cursor(&self.display_text, display_caret),
            )
        });

        if self.layout_dirty {
            let _scope = host_scope!("layout_shape");
            self.text_buffer
                .shape_until_scroll(&mut self.font_system, false);
            self.layout_dirty = false;
        }

        if let Some(anchor) = viewport_anchor {
            let _scope = host_scope!("viewport_restore");
            // A preserved viewport is authoritative across transient projection/layout
            // rebuilds. IME and widget history both use this path so an unrelated
            // caret cannot turn a source-only change into a persistent scroll jump.
            if restore_viewport_anchor(
                &mut self.text_buffer,
                &mut self.font_system,
                anchor,
                &mut self.ensure_caret_visible,
            ) {
                self.text_render_dirty = true;
            }
        }

        if self.ensure_caret_visible {
            let _scope = host_scope!("caret_visibility");
            follow_layout_caret(
                &mut self.text_buffer,
                &mut self.font_system,
                cursor,
                self.display_text.len(),
            );
            self.ensure_caret_visible = false;
        }

        {
            let _scope = host_scope!("caret_geometry_refresh");
            if let Some((x, top, height)) = visible_caret_geometry(&self.text_buffer, cursor)
                .or_else(|| {
                    provisional
                        .as_ref()?
                        .geometry(&self.text_buffer, &mut self.font_system)
                })
            {
                self.caret_xy = (x, top);
                self.caret_height = height;
            }
        }

        {
            let _scope = host_scope!("ime_area");
            self.window.set_ime_cursor_area(
                PhysicalPosition::new(
                    (TEXT_LEFT + self.caret_xy.0).round() as i32,
                    (TEXT_TOP + self.caret_xy.1).round() as i32,
                ),
                PhysicalSize::new(CARET_WIDTH.ceil() as u32, self.caret_height.ceil() as u32),
            );
        }

        if self.live_preview_trace_enabled && display_changed {
            eprintln!(
                "[mdedit-live-preview] layout scroll_before={scroll_before:?} scroll_after={:?} ime_anchor={:?} display_caret={display_caret} caret_xy={:?}",
                self.text_buffer.scroll(),
                viewport_anchor.map(|anchor| anchor.scroll),
                self.caret_xy,
            );
        }

        let scroll = self.text_buffer.scroll();
        if scroll != scroll_before {
            self.text_render_dirty = true;
        }

        let composition_label = self.session.composition().map_or("none", |composition| {
            if composition.preedit().is_empty() {
                "empty-preedit"
            } else {
                "preedit"
            }
        });
        let source_len = self
            .session
            .document()
            .len()
            .map_or(0, |length| length.to_usize());
        let next_title = format!(
            "mdedit IME Lab | source={source_len} bytes | composition={composition_label} | scroll={}:{:.0}",
            scroll.line, scroll.vertical
        );
        if next_title != self.window_title {
            self.window.set_title(&next_title);
            self.window_title = next_title;
        }
    }

    fn selection_rectangles(&self) -> Vec<ScreenRect> {
        if self.session.composition().is_some() {
            return Vec::new();
        }

        let selections = self
            .session
            .selections()
            .ranges()
            .iter()
            .filter_map(|selection| {
                let (start, end) = selection.ordered_offsets();
                if start == end {
                    return None;
                }

                let start = self.live_preview.source_anchor_to_display(
                    &self.session,
                    Anchor::new(start, Affinity::Before),
                )?;
                let end = self
                    .live_preview
                    .source_anchor_to_display(&self.session, Anchor::new(end, Affinity::After))?;
                Some((
                    display_offset_to_cursor(&self.display_text, start),
                    display_offset_to_cursor(&self.display_text, end),
                ))
            })
            .collect::<Vec<_>>();

        let mut rects = Vec::new();
        for run in self.text_buffer.layout_runs() {
            for (start, end) in &selections {
                if !selection_intersects_source_line(run.line_i, *start, *end) {
                    continue;
                }

                for (x, width) in run.highlight(*start, *end) {
                    rects.push(ScreenRect::new(
                        TEXT_LEFT + x,
                        TEXT_TOP + run.line_top,
                        width.max(1.0),
                        run.line_height,
                        SELECTION_COLOR,
                    ));
                }
            }
        }
        rects
    }

    fn widget_rectangles(&self, frame: &RenderWidgets) -> Vec<ScreenRect> {
        let available_width = (self.surface_config.width as f32 - TEXT_LEFT * 2.0).max(1.0);
        let line_width = (available_width - HORIZONTAL_RULE_INSET * 2.0).max(1.0);
        let archived_source =
            preserve_widget_source_profile().then(|| self.session.document().text());
        let mut rects = Vec::new();
        #[cfg(feature = "native-host-profiling")]
        let mut captured = native_profile::capture_mapping_enabled()
            .then(|| Vec::with_capacity(frame.widgets.len()));

        for (index, widget) in frame.widgets.iter().enumerate() {
            let Some((anchor_x, line_top, line_height)) = self.widget_anchor_geometry_observed(
                index,
                frame,
                #[cfg(feature = "native-host-profiling")]
                captured.as_mut(),
            ) else {
                continue;
            };

            match widget.kind() {
                WidgetKind::HorizontalRule => {
                    let y = TEXT_TOP + line_top + (line_height - HORIZONTAL_RULE_THICKNESS) * 0.5;
                    rects.push(ScreenRect::new(
                        TEXT_LEFT + HORIZONTAL_RULE_INSET,
                        y,
                        line_width,
                        HORIZONTAL_RULE_THICKNESS,
                        HORIZONTAL_RULE_COLOR,
                    ));
                }
                WidgetKind::TaskCheckbox => {
                    append_task_checkbox_rects(
                        &mut rects,
                        task_checkbox_rect(anchor_x, line_top, line_height),
                        widget.task_checked().unwrap_or(false),
                    );
                }
                WidgetKind::Image => {
                    let Some(image) = widget.image() else {
                        continue;
                    };
                    match self.image_widgets.state(image.destination()) {
                        ImageHostState::Ready => {}
                        ImageHostState::Loading | ImageHostState::Missing => {
                            append_image_placeholder_rects(
                                &mut rects,
                                image_placeholder_rect(anchor_x, line_top, line_height),
                                IMAGE_LOADING_COLOR,
                            );
                        }
                        ImageHostState::Failed => {
                            append_image_placeholder_rects(
                                &mut rects,
                                image_placeholder_rect(anchor_x, line_top, line_height),
                                IMAGE_FAILED_COLOR,
                            );
                        }
                    }
                }
                WidgetKind::DisplayMath => {
                    let Some(math) = widget.display_math() else {
                        continue;
                    };
                    match self.math_widgets.state(math.tex(), &self.image_widgets) {
                        MathHostState::Ready => {}
                        MathHostState::Loading | MathHostState::Missing => {
                            append_image_placeholder_rects(
                                &mut rects,
                                math_placeholder_rect(anchor_x, line_top, line_height),
                                MATH_LOADING_COLOR,
                            );
                        }
                        MathHostState::Failed => {
                            append_image_placeholder_rects(
                                &mut rects,
                                math_placeholder_rect(anchor_x, line_top, line_height),
                                MATH_FAILED_COLOR,
                            );
                        }
                    }
                }
                WidgetKind::Table => {
                    let Some(table) = widget.table() else {
                        continue;
                    };
                    let (columns, visual_rows) = table_dimensions(table);
                    let layout =
                        table_block_layout(columns, visual_rows, available_width, line_height);
                    let block = table_block_rect(line_top, line_height, available_width, layout);
                    append_table_rects(&mut rects, block, layout);
                }
                WidgetKind::Callout => {
                    let Some(callout) = widget.callout() else {
                        continue;
                    };
                    let reserved_rows = widget_source_newlines(widget, archived_source.as_deref())
                        .unwrap_or(1)
                        .saturating_add(1);
                    let layout = callout_block_layout(reserved_rows, available_width, line_height);
                    let geometry = callout_geometry(
                        TEXT_LEFT,
                        TEXT_TOP,
                        line_top,
                        line_height,
                        available_width,
                        layout,
                    );
                    append_callout_rects(
                        &mut rects,
                        geometry,
                        callout_palette(callout.callout_type()),
                    );
                }
                WidgetKind::CustomEmbed => {
                    if widget.custom_embed().is_none() {
                        continue;
                    }
                    let geometry = custom_embed_geometry(
                        TEXT_LEFT,
                        TEXT_TOP,
                        line_top,
                        line_height,
                        available_width,
                    );
                    append_custom_embed_rects(&mut rects, geometry);
                }
            }
        }

        #[cfg(feature = "native-host-profiling")]
        native_profile::save_mapping(captured);
        rects
    }

    fn widget_anchor_geometry(&self, widget: &ProjectedWidget) -> Option<(f32, f32, f32)> {
        // Input/accessibility lookup retains its original behavior and is not
        // mixed into render-only byte/comparison work counters.
        let offset = self.live_preview.source_anchor_to_display(
            &self.session,
            Anchor::new(widget.source_range().start(), Affinity::Before),
        )?;
        anchor_geometry_for_cursor(
            &self.text_buffer,
            display_offset_to_cursor(&self.display_text, offset),
        )
    }

    fn widget_anchor_geometry_with_cursor(
        &self,
        index: usize,
        frame: &RenderWidgets,
    ) -> Option<(f32, f32, f32)> {
        self.widget_anchor_geometry_observed(
            index,
            frame,
            #[cfg(feature = "native-host-profiling")]
            None,
        )
    }

    fn widget_anchor_geometry_observed(
        &self,
        index: usize,
        frame: &RenderWidgets,
        #[cfg(feature = "native-host-profiling")] captured: Option<
            &mut Vec<native_profile::WidgetMappingSample>,
        >,
    ) -> Option<(f32, f32, f32)> {
        #[cfg(feature = "native-host-profiling")]
        if let Some(lookup) = &frame.witness {
            let widget = &frame.widgets[index];
            let display_offset = host_work!(
                Map,
                0,
                self.live_preview.source_anchor_to_display(
                    &self.session,
                    Anchor::new(widget.source_range().start(), Affinity::Before),
                )
            );
            let cursor = display_offset.map(|offset| self.widget_display_cursor(lookup, offset));
            let geometry = cursor.and_then(|cursor| {
                host_work!(
                    Runs,
                    0,
                    anchor_geometry_for_cursor(&self.text_buffer, cursor)
                )
            });
            if let Some(captured) = captured {
                captured.push(native_profile::WidgetMappingSample {
                    range: widget.source_range(),
                    cursor,
                    geometry,
                });
            }
            return geometry;
        }
        frame.anchors[index]
    }

    #[cfg(feature = "native-host-profiling")]
    fn widget_display_cursor(&self, lookup: &WidgetCursorLookup, offset: usize) -> CosmicCursor {
        let mut work = native_profile::WorkScope::new(native_profile::WorkKind::Cursor, 0);
        if work.enabled() {
            let (cursor, units) = lookup.cursor_with_work(&self.display_text, offset);
            work.set_units(units);
            return cursor;
        }
        lookup.cursor(&self.display_text, offset)
    }

    #[cfg(feature = "native-host-profiling")]
    fn native_mapping_proof(
        &self,
        captured: &[native_profile::WidgetMappingSample],
        baseline: &live_preview::NativeReferenceFrame,
    ) -> (usize, u64, u64) {
        let widgets = baseline.widgets();
        assert_eq!(captured.len(), widgets.len(), "native widget witness count");
        let offsets = widgets
            .iter()
            .map(|widget| {
                baseline.source_anchor_to_display(Anchor::new(
                    widget.source_range().start(),
                    Affinity::Before,
                ))
            })
            .collect::<Vec<_>>();
        let expected = mapping_reference_cursors(baseline.display_text(), &offsets);
        let reference = widgets
            .iter()
            .zip(expected)
            .map(|(widget, cursor)| native_profile::WidgetMappingSample {
                range: widget.source_range(),
                cursor,
                geometry: cursor
                    .and_then(|cursor| anchor_geometry_for_cursor(&self.text_buffer, cursor)),
            })
            .collect::<Vec<_>>();
        (
            widgets.len(),
            native_profile::mapping_fingerprint(captured),
            native_profile::mapping_fingerprint(&reference),
        )
    }

    fn widget_hit_regions(&self) -> Vec<(ProjectedWidget, ScreenRect)> {
        self.live_preview
            .widgets(&self.session)
            .iter()
            .filter_map(|widget| match widget.kind() {
                WidgetKind::HorizontalRule
                | WidgetKind::Image
                | WidgetKind::DisplayMath
                | WidgetKind::Table
                | WidgetKind::Callout
                | WidgetKind::CustomEmbed => None,
                WidgetKind::TaskCheckbox => {
                    self.widget_anchor_geometry(widget)
                        .map(|(anchor_x, line_top, line_height)| {
                            let visual = task_checkbox_rect(anchor_x, line_top, line_height);
                            (widget.clone(), task_checkbox_hit_rect(visual))
                        })
                }
            })
            .collect()
    }

    fn activate_widget_at_pointer(&mut self) -> bool {
        self.refresh_layout_with_widgets();
        let pointer_x = self.cursor_position.x as f32;
        let pointer_y = self.cursor_position.y as f32;
        let action = widget_action_at_pointer(self.widget_hit_regions(), pointer_x, pointer_y);

        let Some(action) = action else {
            return false;
        };

        match action {
            WidgetAction::SetTaskChecked {
                marker_range,
                checked,
            } => {
                let replacement = if checked { "[x]" } else { "[ ]" };
                if let Err(error) = self.apply_input(EditorInput::WidgetReplace {
                    range: marker_range,
                    text: replacement.to_owned(),
                }) {
                    eprintln!("task checkbox widget action error: {error}");
                    return false;
                }
            }
        }

        self.preferred_x = None;
        self.ensure_caret_visible = false;
        self.request_redraw();
        true
    }

    fn widget_clip_rect(&self) -> ScreenRect {
        let left = (TEXT_LEFT - TASK_CHECKBOX_SIZE - TASK_CHECKBOX_GAP - 4.0).max(0.0);
        ScreenRect::new(
            left,
            TEXT_TOP,
            (self.surface_config.width as f32 - left - TEXT_LEFT).max(1.0),
            (self.surface_config.height as f32 - TEXT_TOP * 2.0).max(1.0),
            [0.0; 4],
        )
    }

    fn sync_image_widgets(&mut self) {
        let destinations = self
            .live_preview
            .widgets(&self.session)
            .iter()
            .filter_map(|widget| widget.image().map(|image| image.destination().to_owned()))
            .collect::<Vec<_>>();

        for destination in destinations {
            self.image_widgets.request(&destination);
        }
    }

    fn sync_math_widgets(&mut self) {
        let formulas = self
            .live_preview
            .widgets(&self.session)
            .iter()
            .filter_map(|widget| widget.display_math().map(|math| math.tex().to_owned()))
            .collect::<Vec<_>>();

        for tex in formulas {
            self.math_widgets.request(&tex);
        }
    }

    fn update_block_widget_reservations(&mut self) -> bool {
        let available_width = (self.surface_config.width as f32 - TEXT_LEFT * 2.0).max(LINE_HEIGHT);
        let mut cached_source = None;
        let policy = self.live_preview.policy();
        let preserve_source_profile = preserve_widget_source_profile();
        let reservations = host_phase!(
            "reservation_collect",
            self.live_preview
                .widgets(&self.session)
                .iter()
                .filter_map(|widget| {
                    let extra_lines = if let Some(image) = widget.image() {
                        let (width, height) =
                            self.image_widgets.intrinsic_size(image.destination())?;
                        image_block_layout(width, height, available_width, LINE_HEIGHT)
                            .rows
                            .saturating_sub(1)
                    } else if let Some(math) = widget.display_math() {
                        let (width, height) = self
                            .math_widgets
                            .intrinsic_size(math.tex(), &self.image_widgets)?;
                        math_block_layout(width, height, available_width, LINE_HEIGHT)
                            .rows
                            .saturating_sub(1)
                    } else if widget.table().is_some() || widget.callout().is_some() {
                        if preserve_source_profile {
                            let source = anchor_layout::reservation_source(
                                &mut cached_source,
                                policy,
                                || reservation_source_snapshot(&self.session),
                            );
                            widget_source_newlines(widget, Some(&source))?
                        } else {
                            widget_source_newlines(widget, None)?
                        }
                    } else {
                        widget.custom_embed()?;
                        0
                    };

                    (extra_lines > 0).then(|| {
                        WidgetBlockReservation::new(
                            widget.source_range(),
                            u16::try_from(extra_lines).unwrap_or(u16::MAX),
                        )
                    })
                })
                .collect()
        );

        host_phase!(
            "reservation_commit",
            self.live_preview.set_widget_reservations(reservations)
        )
    }

    fn image_draw_requests(&self, frame: &RenderWidgets) -> Vec<ImageDrawRequest> {
        let viewport_bottom = self.surface_config.height as f32 - TEXT_TOP;
        let available_width = (self.surface_config.width as f32 - TEXT_LEFT * 2.0).max(LINE_HEIGHT);

        frame
            .widgets
            .iter()
            .enumerate()
            .filter_map(|(index, widget)| {
                let image = widget.image()?;
                let (width, height) = self.image_widgets.intrinsic_size(image.destination())?;
                let (anchor_x, line_top, line_height) =
                    self.widget_anchor_geometry_with_cursor(index, frame)?;
                let layout = image_block_layout(width, height, available_width, line_height);
                let rect = image_block_rect(anchor_x, line_top, line_height, layout);

                (rect.y < viewport_bottom && rect.y + rect.height > TEXT_TOP)
                    .then(|| ImageDrawRequest::new(image.destination().to_owned(), rect))
            })
            .collect()
    }

    fn math_draw_requests(&self, frame: &RenderWidgets) -> Vec<ImageDrawRequest> {
        let viewport_bottom = self.surface_config.height as f32 - TEXT_TOP;
        let available_width = (self.surface_config.width as f32 - TEXT_LEFT * 2.0).max(LINE_HEIGHT);

        frame
            .widgets
            .iter()
            .enumerate()
            .filter_map(|(index, widget)| {
                let math = widget.display_math()?;
                let (width, height) = self
                    .math_widgets
                    .intrinsic_size(math.tex(), &self.image_widgets)?;
                let (_, line_top, line_height) =
                    self.widget_anchor_geometry_with_cursor(index, frame)?;
                let layout = math_block_layout(width, height, available_width, line_height);
                let rect = math_block_rect(line_top, line_height, available_width, layout);

                (rect.y < viewport_bottom && rect.y + rect.height > TEXT_TOP)
                    .then(|| self.math_widgets.draw_request(math.tex(), rect))
            })
            .collect()
    }

    fn table_text_specs(&self, frame: &RenderWidgets) -> Vec<TableTextSpec> {
        let available_width = (self.surface_config.width as f32 - TEXT_LEFT * 2.0).max(LINE_HEIGHT);
        let mut specs = Vec::new();

        for (index, widget) in frame.widgets.iter().enumerate() {
            let Some(table) = widget.table() else {
                continue;
            };
            let Some((_, line_top, line_height)) =
                self.widget_anchor_geometry_with_cursor(index, frame)
            else {
                continue;
            };
            let (columns, visual_rows) = table_dimensions(table);
            let layout = table_block_layout(columns, visual_rows, available_width, line_height);
            let block = table_block_rect(line_top, line_height, available_width, layout);
            specs.extend(
                table_cell_layouts(table, block, layout)
                    .into_iter()
                    .map(|cell| TableTextSpec {
                        text: cell.text.to_owned(),
                        bounds: cell.bounds,
                        alignment: cell.alignment,
                        header: cell.header,
                    }),
            );
        }

        specs
    }

    fn card_text_specs(&self, frame: &RenderWidgets) -> Vec<CardTextSpec> {
        let available_width = (self.surface_config.width as f32 - TEXT_LEFT * 2.0).max(LINE_HEIGHT);
        let archived_source =
            preserve_widget_source_profile().then(|| self.session.document().text());
        let mut specs = Vec::new();

        for (index, widget) in frame.widgets.iter().enumerate() {
            let Some((_, line_top, line_height)) =
                self.widget_anchor_geometry_with_cursor(index, frame)
            else {
                continue;
            };

            match widget.kind() {
                WidgetKind::Callout => {
                    let Some(callout) = widget.callout() else {
                        continue;
                    };
                    let reserved_rows = widget_source_newlines(widget, archived_source.as_deref())
                        .unwrap_or(1)
                        .saturating_add(1);
                    let layout = callout_block_layout(reserved_rows, available_width, line_height);
                    let geometry = callout_geometry(
                        TEXT_LEFT,
                        TEXT_TOP,
                        line_top,
                        line_height,
                        available_width,
                        layout,
                    );
                    let palette = callout_palette(callout.callout_type());
                    specs.extend(callout_text_specs(
                        callout.callout_type(),
                        callout.title(),
                        callout.fold(),
                        callout.body(),
                        geometry,
                        palette,
                    ));
                }
                WidgetKind::CustomEmbed => {
                    let Some(embed) = widget.custom_embed() else {
                        continue;
                    };
                    let geometry = custom_embed_geometry(
                        TEXT_LEFT,
                        TEXT_TOP,
                        line_top,
                        line_height,
                        available_width,
                    );
                    specs.push(custom_embed_text_spec(
                        embed.target(),
                        embed.path(),
                        embed.fragment(),
                        embed.display(),
                        geometry,
                    ));
                }
                _ => {}
            }
        }

        specs
    }

    fn caret_rectangles(&self) -> Vec<ScreenRect> {
        let show_caret = self.session.focused()
            && (self.session.composition().is_some()
                || self.session.selections().primary().is_caret());

        if show_caret {
            vec![ScreenRect::new(
                TEXT_LEFT + self.caret_xy.0,
                TEXT_TOP + self.caret_xy.1,
                CARET_WIDTH,
                self.caret_height,
                CARET_COLOR,
            )]
        } else {
            Vec::new()
        }
    }

    fn text_clip_rect(&self) -> ScreenRect {
        ScreenRect::new(
            TEXT_LEFT,
            TEXT_TOP,
            (self.surface_config.width as f32 - TEXT_LEFT * 2.0).max(1.0),
            (self.surface_config.height as f32 - TEXT_TOP * 2.0).max(1.0),
            [0.0; 4],
        )
    }

    fn update_accessibility_tree(&mut self) {
        let Some(selection) = accessibility_display_selection(&self.live_preview, &self.session)
        else {
            return;
        };
        let display_text = self.display_text.clone();
        let width = self.surface_config.width;
        let height = self.surface_config.height;
        let scale_factor = self.window.scale_factor();

        self.accessibility_adapter.update_if_active(|| {
            build_tree_update(
                &display_text,
                selection,
                width,
                height,
                scale_factor,
                TEXT_LEFT,
                TEXT_TOP,
            )
        });
    }

    fn handle_accessibility_action(&mut self, request: ActionRequest) {
        let Some(action) = translate_action(request, &self.display_text) else {
            return;
        };

        match action {
            EditorAccessibilityAction::Focus => {
                self.window.focus_window();
                self.window.set_ime_allowed(true);
            }
            EditorAccessibilityAction::SetSelection(selection) => {
                let Some(selection) =
                    accessibility_selection_to_source(&self.live_preview, &self.session, selection)
                else {
                    eprintln!("accessibility selection could not be mapped through live preview");
                    return;
                };
                match SelectionSet::new(vec![selection], 0) {
                    Ok(selection) => {
                        if let Err(error) = self.apply_input(EditorInput::SetSelection(selection)) {
                            eprintln!("accessibility selection input error: {error}");
                            return;
                        }
                        self.after_caret_action();
                    }
                    Err(error) => eprintln!("accessibility selection error: {error}"),
                }
            }
            EditorAccessibilityAction::ReplaceSelectedText(text) => {
                self.insert_text(&text);
            }
            EditorAccessibilityAction::SetValue(text) => {
                if self.display_text == self.session.document().text() {
                    self.replace_document_text(&text);
                } else {
                    eprintln!(
                        "accessibility SetValue ignored while live preview conceals canonical Markdown"
                    );
                }
            }
        }
    }

    fn replace_document_text(&mut self, text: &str) {
        let end = self.session.document().len().expect("document length");
        let selection = SelectionSet::new(
            vec![SelectionRange {
                anchor: Anchor::new(TextSize::ZERO, Affinity::Before),
                head: Anchor::new(end, Affinity::After),
            }],
            0,
        )
        .expect("full document selection");
        if let Err(error) = self.apply_input(EditorInput::SetSelection(selection)) {
            eprintln!("accessibility full selection input error: {error}");
            return;
        }
        self.insert_text(text);
    }

    fn apply_input(&mut self, input: EditorInput) -> Result<bool, mdedit_input::SessionError> {
        if let Some(capture) = self.trace_capture.as_mut() {
            capture.record(&input);
        }
        self.session.handle(input)
    }

    fn render(&mut self) -> Result<(), Box<dyn Error>> {
        host_phase!("asset_ready", {
            self.image_widgets.drain_ready(&self.device, &self.queue);
            self.math_widgets
                .drain_ready(&mut self.image_widgets, &self.device, &self.queue);
        });
        self.refresh_layout_with_widgets();
        host_phase!("accessibility", self.update_accessibility_tree());
        let render_widgets = host_phase!(
            "display_index",
            RenderWidgets::new(
                &self.live_preview,
                &self.session,
                &self.display_text,
                &self.text_buffer
            )
        );

        if self.viewport_dirty {
            self.viewport.update(
                &self.queue,
                Resolution {
                    width: self.surface_config.width,
                    height: self.surface_config.height,
                },
            );
            self.viewport_dirty = false;
        }

        let text_bounds = TextBounds {
            left: TEXT_LEFT as i32,
            top: TEXT_TOP as i32,
            right: self.surface_config.width as i32 - TEXT_LEFT as i32,
            bottom: self.surface_config.height as i32 - TEXT_TOP as i32,
        };

        let text_prepared = self.text_render_dirty;
        if text_prepared {
            let table_specs = host_phase!("table_specs", self.table_text_specs(&render_widgets));
            let table_buffers = host_phase!("table_buffers", {
                let mut table_buffers = Vec::with_capacity(table_specs.len());
                for spec in &table_specs {
                    let mut buffer = Buffer::new(
                        &mut self.font_system,
                        Metrics::new(TABLE_FONT_SIZE, TABLE_TEXT_LINE_HEIGHT),
                    );
                    buffer.set_size(
                        Some((spec.bounds.width - TABLE_CELL_PADDING * 2.0).max(1.0)),
                        Some(spec.bounds.height.max(1.0)),
                    );
                    buffer.set_wrap(Wrap::None);
                    let attrs = Attrs::new().family(Family::SansSerif);
                    buffer.set_text(
                        &spec.text,
                        &attrs,
                        Shaping::Advanced,
                        Some(table_text_alignment(spec.alignment)),
                    );
                    buffer.shape_until_scroll(&mut self.font_system, false);
                    table_buffers.push(buffer);
                }
                table_buffers
            });

            let card_specs = host_phase!("card_specs", self.card_text_specs(&render_widgets));
            let card_buffers = host_phase!("card_buffers", {
                let mut card_buffers = Vec::with_capacity(card_specs.len());
                for spec in &card_specs {
                    let mut buffer = Buffer::new(
                        &mut self.font_system,
                        Metrics::new(spec.font_size, spec.line_height),
                    );
                    buffer.set_size(
                        Some(spec.bounds.width.max(1.0)),
                        Some(spec.bounds.height.max(1.0)),
                    );
                    buffer.set_wrap(if spec.wrap { Wrap::Word } else { Wrap::None });
                    let attrs = Attrs::new().family(Family::SansSerif);
                    let alignment = match spec.role {
                        CardTextRole::CalloutFold => Align::Center,
                        CardTextRole::CalloutTitle
                        | CardTextRole::CalloutBody
                        | CardTextRole::EmbedLabel => Align::Left,
                    };
                    buffer.set_text(&spec.text, &attrs, Shaping::Advanced, Some(alignment));
                    buffer.shape_until_scroll(&mut self.font_system, false);
                    card_buffers.push(buffer);
                }
                card_buffers
            });

            let text_areas = host_phase!("text_areas", {
                let mut text_areas =
                    Vec::with_capacity(1 + table_buffers.len() + card_buffers.len());
                text_areas.push(TextArea {
                    buffer: &self.text_buffer,
                    left: TEXT_LEFT,
                    top: TEXT_TOP,
                    scale: 1.0,
                    bounds: text_bounds,
                    default_color: Color::rgb(210, 214, 220),
                    custom_glyphs: &[],
                });
                for (buffer, spec) in table_buffers.iter().zip(&table_specs) {
                    let left = spec.bounds.x + TABLE_CELL_PADDING;
                    let top = spec.bounds.y
                        + ((spec.bounds.height - TABLE_TEXT_LINE_HEIGHT) * 0.5).max(0.0);
                    text_areas.push(TextArea {
                        buffer,
                        left,
                        top,
                        scale: 1.0,
                        bounds: table_text_bounds(spec.bounds),
                        default_color: if spec.header {
                            Color::rgb(232, 234, 240)
                        } else {
                            Color::rgb(210, 214, 220)
                        },
                        custom_glyphs: &[],
                    });
                }
                for (buffer, spec) in card_buffers.iter().zip(&card_specs) {
                    text_areas.push(TextArea {
                        buffer,
                        left: spec.bounds.x,
                        top: spec.bounds.y,
                        scale: 1.0,
                        bounds: card_text_bounds(spec.bounds),
                        default_color: Color::rgb(spec.color[0], spec.color[1], spec.color[2]),
                        custom_glyphs: &[],
                    });
                }

                text_areas
            });
            host_phase!(
                "text_prepare",
                self.text_renderer.prepare(
                    &self.device,
                    &self.queue,
                    &mut self.font_system,
                    &mut self.atlas,
                    &self.viewport,
                    text_areas,
                    &mut self.swash_cache,
                )
            )?;
            self.text_render_dirty = false;
        }

        let selection_rects = host_phase!("selection_geometry", self.selection_rectangles());
        let widget_rects = host_phase!("widget_geometry", self.widget_rectangles(&render_widgets));
        let mut texture_draws =
            host_phase!("image_draws", self.image_draw_requests(&render_widgets));
        texture_draws.extend(host_phase!(
            "math_draws",
            self.math_draw_requests(&render_widgets)
        ));
        let image_batches = host_phase!(
            "image_batches",
            self.image_widgets.prepare(
                &self.device,
                &texture_draws,
                self.surface_config.width,
                self.surface_config.height,
            )
        );
        let caret_rects = host_phase!("caret_geometry", self.caret_rectangles());
        let clip = self.text_clip_rect();
        let (selection_batch, widget_batch, caret_batch) = host_phase!("rect_batches", {
            let selection_batch = self.rect_renderer.prepare(
                &self.device,
                &selection_rects,
                self.surface_config.width,
                self.surface_config.height,
                clip,
            );
            let widget_batch = self.rect_renderer.prepare(
                &self.device,
                &widget_rects,
                self.surface_config.width,
                self.surface_config.height,
                self.widget_clip_rect(),
            );
            let caret_batch = self.rect_renderer.prepare(
                &self.device,
                &caret_rects,
                self.surface_config.width,
                self.surface_config.height,
                clip,
            );
            (selection_batch, widget_batch, caret_batch)
        });

        let frame = match host_phase!("surface_acquire", self.surface.get_current_texture()) {
            wgpu::CurrentSurfaceTexture::Success(frame) => frame,
            wgpu::CurrentSurfaceTexture::Timeout | wgpu::CurrentSurfaceTexture::Occluded => {
                self.window.request_redraw();
                return Ok(());
            }
            wgpu::CurrentSurfaceTexture::Outdated | wgpu::CurrentSurfaceTexture::Suboptimal(_) => {
                self.surface.configure(&self.device, &self.surface_config);
                self.window.request_redraw();
                return Ok(());
            }
            wgpu::CurrentSurfaceTexture::Lost => {
                self.surface = self.instance.create_surface(self.window.clone())?;
                self.surface.configure(&self.device, &self.surface_config);
                self.window.request_redraw();
                return Ok(());
            }
            wgpu::CurrentSurfaceTexture::Validation => {
                return Err("wgpu surface validation error".into());
            }
        };

        let view = frame.texture.create_view(&TextureViewDescriptor::default());
        let mut encoder = self
            .device
            .create_command_encoder(&CommandEncoderDescriptor { label: None });

        {
            let mut pass = encoder.begin_render_pass(&RenderPassDescriptor {
                label: Some("mdedit selection background"),
                color_attachments: &[Some(RenderPassColorAttachment {
                    view: &view,
                    depth_slice: None,
                    resolve_target: None,
                    ops: Operations {
                        load: LoadOp::Clear(wgpu::Color {
                            r: 0.055,
                            g: 0.065,
                            b: 0.08,
                            a: 1.0,
                        }),
                        store: wgpu::StoreOp::Store,
                    },
                })],
                depth_stencil_attachment: None,
                timestamp_writes: None,
                occlusion_query_set: None,
                multiview_mask: None,
            });

            if let Some(batch) = selection_batch.as_ref() {
                self.rect_renderer.render(&mut pass, batch);
            }
            if let Some(batch) = widget_batch.as_ref() {
                self.rect_renderer.render(&mut pass, batch);
            }
        }

        if !image_batches.is_empty() {
            let mut pass = encoder.begin_render_pass(&RenderPassDescriptor {
                label: Some("mdedit images"),
                color_attachments: &[Some(RenderPassColorAttachment {
                    view: &view,
                    depth_slice: None,
                    resolve_target: None,
                    ops: Operations {
                        load: LoadOp::Load,
                        store: wgpu::StoreOp::Store,
                    },
                })],
                depth_stencil_attachment: None,
                timestamp_writes: None,
                occlusion_query_set: None,
                multiview_mask: None,
            });
            let clip_width = self
                .surface_config
                .width
                .saturating_sub((TEXT_LEFT * 2.0) as u32);
            let clip_height = self
                .surface_config
                .height
                .saturating_sub((TEXT_TOP * 2.0) as u32);
            if clip_width > 0 && clip_height > 0 {
                pass.set_scissor_rect(TEXT_LEFT as u32, TEXT_TOP as u32, clip_width, clip_height);
                self.image_widgets.render(&mut pass, &image_batches);
            }
        }

        {
            let mut pass = encoder.begin_render_pass(&RenderPassDescriptor {
                label: Some("mdedit text"),
                color_attachments: &[Some(RenderPassColorAttachment {
                    view: &view,
                    depth_slice: None,
                    resolve_target: None,
                    ops: Operations {
                        load: LoadOp::Load,
                        store: wgpu::StoreOp::Store,
                    },
                })],
                depth_stencil_attachment: None,
                timestamp_writes: None,
                occlusion_query_set: None,
                multiview_mask: None,
            });

            self.text_renderer
                .render(&self.atlas, &self.viewport, &mut pass)?;
        }

        if let Some(batch) = caret_batch.as_ref() {
            let mut pass = encoder.begin_render_pass(&RenderPassDescriptor {
                label: Some("mdedit caret"),
                color_attachments: &[Some(RenderPassColorAttachment {
                    view: &view,
                    depth_slice: None,
                    resolve_target: None,
                    ops: Operations {
                        load: LoadOp::Load,
                        store: wgpu::StoreOp::Store,
                    },
                })],
                depth_stencil_attachment: None,
                timestamp_writes: None,
                occlusion_query_set: None,
                multiview_mask: None,
            });
            self.rect_renderer.render(&mut pass, batch);
        }

        host_phase!("queue_submit", self.queue.submit(Some(encoder.finish())));
        host_phase!("present", self.queue.present(frame));
        #[cfg(feature = "native-host-profiling")]
        native_profile::presented(self);
        if text_prepared {
            self.atlas.trim();
        }
        Ok(())
    }

    fn begin_latency_probe(&mut self, key: Key<&str>) {
        if !self.latency_trace_enabled {
            return;
        }

        let label = match key {
            Key::Named(NamedKey::ArrowLeft) => "arrow-left",
            Key::Named(NamedKey::ArrowRight) => "arrow-right",
            Key::Named(NamedKey::ArrowUp) => "arrow-up",
            Key::Named(NamedKey::ArrowDown) => "arrow-down",
            _ => return,
        };

        self.latency_probe = Some(LatencyProbe {
            label,
            input_received: Instant::now(),
            input_handled: None,
            redraw_received: None,
        });
    }

    fn mark_latency_input_handled(&mut self) {
        if let Some(probe) = self.latency_probe.as_mut() {
            probe.input_handled = Some(Instant::now());
        }
    }

    fn mark_latency_redraw_received(&mut self) {
        if let Some(probe) = self.latency_probe.as_mut() {
            probe.redraw_received = Some(Instant::now());
        }
    }

    fn finish_latency_probe(&mut self) {
        let Some(probe) = self.latency_probe.take() else {
            return;
        };

        let presented = Instant::now();
        let handled = probe.input_handled.unwrap_or(probe.input_received);
        let redraw = probe.redraw_received.unwrap_or(handled);
        eprintln!(
            "[mdedit-latency] {} handle={:.3}ms redraw_wait={:.3}ms render_present={:.3}ms total={:.3}ms",
            probe.label,
            duration_ms(handled.duration_since(probe.input_received)),
            duration_ms(redraw.duration_since(handled)),
            duration_ms(presented.duration_since(redraw)),
            duration_ms(presented.duration_since(probe.input_received)),
        );
    }

    fn request_redraw(&self) {
        self.window.request_redraw();
    }
}

impl Drop for WindowState {
    fn drop(&mut self) {
        self.prepare_for_window_teardown();
    }
}

#[derive(Clone, Copy, Debug)]
struct ImeViewportAnchor {
    scroll: Scroll,
}

#[derive(Clone, Copy, Debug)]
struct LatencyProbe {
    label: &'static str,
    input_received: Instant,
    input_handled: Option<Instant>,
    redraw_received: Option<Instant>,
}

#[cfg(target_os = "macos")]
#[derive(Clone, Debug)]
enum ImeTransition {
    Enabled,
    Preedit(String),
    Commit(String),
    Disabled,
}

#[cfg(target_os = "macos")]
impl ImeTransition {
    fn from_event(event: &Ime) -> Self {
        match event {
            Ime::Enabled => Self::Enabled,
            Ime::Preedit(text, _) => Self::Preedit(text.clone()),
            Ime::Commit(text) => Self::Commit(text.clone()),
            Ime::Disabled => Self::Disabled,
        }
    }
}

#[cfg(any(target_os = "macos", test))]
#[derive(Default)]
struct DeferredCompositionText {
    text: String,
}

#[cfg(any(target_os = "macos", test))]
impl DeferredCompositionText {
    fn capture(&mut self, text: Option<&str>) -> bool {
        let Some(text) = text.filter(|value| !value.chars().all(char::is_control)) else {
            return false;
        };
        self.text.push_str(text);
        true
    }

    fn observe_preedit(&mut self, previous: Option<&str>, next: &str) {
        if !next.is_empty() && previous != Some(next) {
            self.clear();
        }
    }

    fn take_after_commit(&mut self, committed: &str) -> Option<String> {
        if self.text.is_empty() {
            return None;
        }

        let pending = std::mem::take(&mut self.text);
        if committed.ends_with(&pending) {
            None
        } else {
            Some(pending)
        }
    }

    fn clear(&mut self) {
        self.text.clear();
    }
}

fn duration_ms(duration: std::time::Duration) -> f64 {
    duration.as_secs_f64() * 1_000.0
}

fn accessibility_display_selection(
    live_preview: &LivePreviewState,
    session: &EditorSession,
) -> Option<SelectionRange> {
    let primary = session.selections().primary();
    let anchor = live_preview.source_anchor_to_display(session, primary.anchor)?;
    let head = live_preview.source_anchor_to_display(session, primary.head)?;

    Some(SelectionRange {
        anchor: Anchor::new(
            TextSize::try_from_usize(anchor).ok()?,
            primary.anchor.affinity,
        ),
        head: Anchor::new(TextSize::try_from_usize(head).ok()?, primary.head.affinity),
    })
}

fn accessibility_selection_to_source(
    live_preview: &LivePreviewState,
    session: &EditorSession,
    selection: SelectionRange,
) -> Option<SelectionRange> {
    let anchor = live_preview.display_to_source_anchor(
        session,
        selection.anchor.offset.to_usize(),
        selection.anchor.affinity,
    )?;
    let head = live_preview.display_to_source_anchor(
        session,
        selection.head.offset.to_usize(),
        selection.head.affinity,
    )?;

    Some(SelectionRange { anchor, head })
}

fn env_flag(name: &str) -> bool {
    env::var(name).is_ok_and(|value| {
        matches!(
            value.trim().to_ascii_lowercase().as_str(),
            "1" | "true" | "yes" | "on"
        )
    })
}

fn rebuild_buffer_text(
    buffer: &mut Buffer,
    display_text: &str,
    preedit_range: Option<&Range<usize>>,
    normal: &Attrs<'_>,
    preedit: &Attrs<'_>,
) {
    // Initialize shaping state, then use the editor's LF-based line parser in
    // both paths. CRLF must remain one ending, including after a synthetic LF.
    buffer.set_text(display_text, normal, Shaping::Advanced, None);
    ensure_buffer_lines_match_display_text(buffer, display_text, normal);
    let updated =
        update_buffer_lines_in_place(buffer, display_text, preedit_range, normal, preedit);
    debug_assert!(updated);
}

// Matching complete blocks first lets slice equality compare long stretches
// of ordinary text without a per-byte branch. Byte boundaries need not be
// scalar boundaries; only the LF-aligned result is sliced as UTF-8.
fn shared_edge<const FROM_END: bool>(left: &[u8], right: &[u8], limit: usize) -> usize {
    let limit = limit.min(left.len()).min(right.len());
    let mut matched = 0;
    for step in [64, 1] {
        while matched + step <= limit {
            let range = |len: usize| {
                let start = if FROM_END {
                    len - matched - step
                } else {
                    matched
                };
                start..start + step
            };
            if left[range(left.len())] != right[range(right.len())] {
                break;
            }
            matched += step;
        }
    }
    matched
}

/// Reuse the exact LF-delimited rows shared by the previous and next displays.
/// Only the fixed normal style plus an optional preedit span are used here. Both
/// spans are dirty, including commit/cancel when the text did not change. We
/// still compare bytes, but avoid per-row style construction and buffer calls
/// for the untouched prefix and suffix. A row-count change uses the full path.
fn sync_changed_display_lines(
    buffer: &mut Buffer,
    previous: &str,
    previous_preedit: Option<&Range<usize>>,
    current: &str,
    current_preedit: Option<&Range<usize>>,
    normal: &Attrs<'_>,
    preedit: &Attrs<'_>,
) -> Option<Range<usize>> {
    // There is no row reuse on a single (possibly very long) line.
    // Keep the original split/check/update path, with no edge comparisons.
    if buffer.lines.len() == 1 {
        return update_buffer_lines_in_place(buffer, current, current_preedit, normal, preedit)
            .then_some(0..1);
    }

    let lf_count = |bytes: &[u8]| bytes.iter().filter(|&&b| b == b'\n').count();
    let bytes = current.as_bytes();
    let max_prefix = previous_preedit
        .map_or(previous.len(), |r| r.start)
        .min(current_preedit.map_or(current.len(), |r| r.start));
    let prefix = shared_edge::<false>(previous.as_bytes(), bytes, max_prefix);
    // The shared complete line count and the row-count guard together
    // visit the bytes just once, even when editing near the end.
    let first = lf_count(&bytes[..prefix]);
    if first + lf_count(&bytes[prefix..]) + 1 != buffer.lines.len() {
        return None;
    }

    let tail_len = |len: usize, span: Option<&Range<usize>>| {
        len.saturating_sub(span.map_or(prefix, |range| range.end.max(prefix)))
    };
    let max_suffix =
        tail_len(previous.len(), previous_preedit).min(tail_len(current.len(), current_preedit));
    let suffix = shared_edge::<true>(previous.as_bytes(), bytes, max_suffix);

    // A byte match can end inside a Unicode scalar or between CR and LF.
    // Slice str only at row boundaries, with a terminating LF excluded.
    let start = bytes[..prefix]
        .iter()
        .rposition(|&b| b == b'\n')
        .map_or(0, |i| i + 1);
    let tail = current.len() - suffix;
    let end = bytes[tail..]
        .iter()
        .position(|&b| b == b'\n')
        .map_or(current.len(), |i| tail + i);
    let last = write_display_rows(
        buffer,
        current[start..end].split('\n'),
        first,
        start,
        current_preedit,
        normal,
        preedit,
    );
    Some(first..last)
}

fn update_buffer_lines_in_place(
    buffer: &mut Buffer,
    display_text: &str,
    preedit_range: Option<&Range<usize>>,
    normal: &Attrs<'_>,
    preedit: &Attrs<'_>,
) -> bool {
    let lines = display_text.split('\n').collect::<Vec<_>>();
    if lines.len() != buffer.lines.len() {
        return false;
    }
    write_display_rows(
        buffer,
        lines.into_iter(),
        0,
        0,
        preedit_range,
        normal,
        preedit,
    );
    true
}

fn write_display_rows<'a>(
    buffer: &mut Buffer,
    rows: impl Iterator<Item = &'a str>,
    mut line_i: usize,
    mut line_start: usize,
    preedit_range: Option<&Range<usize>>,
    normal: &Attrs<'_>,
    preedit: &Attrs<'_>,
) -> usize {
    for text in rows {
        let (text, ending) = if line_i + 1 < buffer.lines.len() {
            text.strip_suffix('\r')
                .map_or((text, LineEnding::Lf), |text| (text, LineEnding::CrLf))
        } else {
            (text, LineEnding::None)
        };
        let line_end = line_start + text.len();

        let mut attrs_list = AttrsList::new(normal);
        if let Some(range) = preedit_range {
            let start = range.start.max(line_start);
            let end = range.end.min(line_end);
            if start < end {
                attrs_list.add_span((start - line_start)..(end - line_start), preedit);
            }
        }

        buffer.lines[line_i].set_text(text, ending, attrs_list);
        line_start = line_end + ending.as_str().len();
        line_i += 1;
    }

    line_i
}

fn ensure_buffer_lines_match_display_text(
    buffer: &mut Buffer,
    display_text: &str,
    attrs: &Attrs<'_>,
) {
    // Cursor byte offsets count LF boundaries. Reserve exactly those rows,
    // including the final empty row, before populating text and endings.
    let expected_lines = display_text.bytes().filter(|byte| *byte == b'\n').count() + 1;
    buffer.lines.resize_with(expected_lines, || {
        BufferLine::new(
            String::new(),
            LineEnding::None,
            AttrsList::new(attrs),
            Shaping::Advanced,
        )
    });
}

fn selection_intersects_source_line(line_i: usize, start: CosmicCursor, end: CosmicCursor) -> bool {
    let first = start.line.min(end.line);
    let last = start.line.max(end.line);
    (first..=last).contains(&line_i)
}

fn history_action_should_follow_caret(before: &SelectionSet, after: &SelectionSet) -> bool {
    before != after
}

fn history_viewport_anchor(
    before: &SelectionSet,
    after: &SelectionSet,
    scroll: Scroll,
) -> Option<ImeViewportAnchor> {
    (!history_action_should_follow_caret(before, after)).then_some(ImeViewportAnchor { scroll })
}

fn follow_layout_caret(
    buffer: &mut Buffer,
    fonts: &mut FontSystem,
    cursor: CosmicCursor,
    display_len: usize,
) {
    let caret_is_visible = buffer.cursor_position(&cursor).is_some();
    if !caret_is_visible {
        if cursor.line < buffer.lines.len() {
            buffer.shape_until_cursor(fonts, cursor, false);
        } else {
            eprintln!(
                "[mdedit-ime-lab] invalid display cursor line={} buffer_lines={} display_len={}; preserving visible scroll",
                cursor.line,
                buffer.lines.len(),
                display_len,
            );
        }
    }
}

fn visible_caret_geometry(buffer: &Buffer, cursor: CosmicCursor) -> Option<(f32, f32, f32)> {
    buffer.layout_runs().find_map(|run| {
        run.cursor_position(&cursor)
            .map(|x| (x, run.line_top, run.line_height))
    })
}

/// In the old two-layout route the provisional pass followed the caret and
/// the final widget pass restored the viewport. If that hid the caret, the
/// native IME area retained its first coordinates. Replay just this rare
/// lookup in isolation, never exposing the provisional rows or scroll.
struct ProvisionalCaret {
    text: String,
    cursor: CosmicCursor,
    scroll: Scroll,
}

impl ProvisionalCaret {
    fn capture(buffer: &Buffer, text: &str, offset: usize) -> Self {
        let mut scroll = buffer.scroll();
        let mut cursor = display_offset_to_cursor(text, offset);
        // Every ordinary LF row has at least one fixed-height line, even
        // when wrapped. Include a viewport of context at both ends for
        // scroll clamping and two partly visible lines. Keep the whole
        // interval if the edit moves the caret far from the viewport.
        let height = buffer.size().1.unwrap_or(f32::INFINITY);
        let rows =
            ((height + scroll.vertical.abs()) / buffer.metrics().line_height).ceil() as usize;
        let context = rows.saturating_add(2);
        let first = scroll.line.min(cursor.line).saturating_sub(context);
        let last = scroll.line.max(cursor.line).saturating_add(context);
        let mut pivot = offset.min(text.len());
        while !text.is_char_boundary(pivot) {
            pivot -= 1;
        }
        let start = text[..pivot]
            .rmatch_indices('\n')
            .nth(cursor.line - first)
            .map_or(0, |(i, _)| i + 1);
        let end = text[pivot..]
            .match_indices('\n')
            .nth(last - cursor.line)
            .map_or(text.len(), |(i, _)| pivot + i + 1);
        scroll.line -= first;
        cursor.line -= first;
        Self {
            text: text[start..end].to_owned(),
            cursor,
            scroll,
        }
    }

    fn geometry(&self, shown: &Buffer, fonts: &mut FontSystem) -> Option<(f32, f32, f32)> {
        let mut buffer = Buffer::new(fonts, shown.metrics());
        let (width, height) = shown.size();
        buffer.set_size(width, height);
        buffer.set_wrap(shown.wrap());
        let normal = Attrs::new()
            .family(Family::SansSerif)
            .color(Color::rgb(210, 214, 220));
        rebuild_buffer_text(&mut buffer, &self.text, None, &normal, &normal);
        buffer.set_scroll(self.scroll);
        buffer.shape_until_scroll(fonts, false);
        follow_layout_caret(&mut buffer, fonts, self.cursor, self.text.len());
        visible_caret_geometry(&buffer, self.cursor)
    }
}

/// Edits shift absolute widget source ranges. Do not publish the intermediate
/// display that drops virtual rows and then immediately restores them. Keep
/// same-revision reflow (including async dimensions), manual scrolling and
/// history with unchanged selection on their original paths.
fn stage_widget_projection(
    preview: &mut LivePreviewState,
    session: &EditorSession,
    ime_anchor: Option<ImeViewportAnchor>,
    follow_caret: bool,
) -> bool {
    // Preserve the original Phase 8 capture protocol and stage counters.
    #[cfg(feature = "native-host-profiling")]
    if ime_anchor.is_none() && native_profile::capture_mapping_enabled() {
        return false;
    }
    if (ime_anchor.is_none() && (!follow_caret || session.composition().is_some()))
        || !preview.has_prior_revision_reservations(session)
    {
        return false;
    }
    let _native_scope = host_scope!("layout_refresh");
    if let Err(error) = host_phase!("live_refresh", preview.refresh(session)) {
        // Both caches have been invalidated. On IME the widget pass clears
        // stale ranges; ordinary actions retry via their original route.
        eprintln!("[mdedit-ime-lab] live preview projection error: {error}");
        return ime_anchor.is_some();
    }
    true
}

fn layout_viewport_anchor(
    staged: bool,
    ime: Option<ImeViewportAnchor>,
    history: Option<ImeViewportAnchor>,
    widget: Option<ImeViewportAnchor>,
) -> Option<ImeViewportAnchor> {
    // The old second pass restored scroll_before after consuming pending IME and
    // history anchors. Keep that precedence only when both passes coalesce.
    if staged {
        widget.or(ime).or(history)
    } else {
        ime.or(history).or(widget)
    }
}

fn widget_reservation_viewport_anchor(
    scroll: Scroll,
    reservations_changed: bool,
) -> Option<ImeViewportAnchor> {
    reservations_changed.then_some(ImeViewportAnchor { scroll })
}

fn restore_viewport_anchor(
    buffer: &mut Buffer,
    font_system: &mut FontSystem,
    anchor: ImeViewportAnchor,
    ensure_caret_visible: &mut bool,
) -> bool {
    *ensure_caret_visible = false;
    if buffer.scroll() == anchor.scroll {
        return false;
    }
    buffer.set_scroll(anchor.scroll);
    buffer.shape_until_scroll(font_system, false);
    true
}

fn shortcut_character(key: Key<&str>, physical_key: &PhysicalKey) -> Option<char> {
    if let Key::Character(character) = key {
        let mut chars = character.chars();
        if let Some(character) = chars.next().map(|character| character.to_ascii_lowercase())
            && chars.next().is_none()
            && matches!(character, 'a' | 'c' | 'v' | 'x' | 'y' | 'z')
        {
            return Some(character);
        }
    }

    match physical_key {
        PhysicalKey::Code(KeyCode::KeyA) => Some('a'),
        PhysicalKey::Code(KeyCode::KeyC) => Some('c'),
        PhysicalKey::Code(KeyCode::KeyV) => Some('v'),
        PhysicalKey::Code(KeyCode::KeyX) => Some('x'),
        PhysicalKey::Code(KeyCode::KeyY) => Some('y'),
        PhysicalKey::Code(KeyCode::KeyZ) => Some('z'),
        _ => None,
    }
}

fn choose_present_mode(supported: &[PresentMode]) -> PresentMode {
    let requested = env::var("MDEDIT_PRESENT_MODE").ok();
    let Some(requested) = requested.as_deref() else {
        return PresentMode::Fifo;
    };

    let normalized = requested.trim().to_ascii_lowercase();
    let requested_mode = match normalized.as_str() {
        "fifo" => PresentMode::Fifo,
        "auto-vsync" | "autovsync" => PresentMode::AutoVsync,
        "auto-no-vsync" | "autonovsync" => PresentMode::AutoNoVsync,
        "mailbox" => PresentMode::Mailbox,
        "immediate" => PresentMode::Immediate,
        other => {
            eprintln!("[mdedit-ime-lab] unknown MDEDIT_PRESENT_MODE={other:?}; using Fifo");
            return PresentMode::Fifo;
        }
    };

    match requested_mode {
        PresentMode::Mailbox | PresentMode::Immediate | PresentMode::FifoRelaxed
            if !supported.contains(&requested_mode) =>
        {
            eprintln!(
                "[mdedit-ime-lab] requested present mode {requested_mode:?} is unsupported; using AutoNoVsync"
            );
            PresentMode::AutoNoVsync
        }
        _ => requested_mode,
    }
}

#[derive(Clone, Copy, Debug)]
struct VisualCaretCell {
    left: f32,
    right: f32,
    left_cursor: CosmicCursor,
    right_cursor: CosmicCursor,
}

fn vertical_target_cursor(
    buffer: &mut Buffer,
    font_system: &mut FontSystem,
    cursor: CosmicCursor,
    preferred_x: f32,
    current_top: f32,
    current_height: f32,
    direction: i32,
) -> Option<CosmicCursor> {
    let target_y = current_top + current_height * 0.5 + direction as f32 * current_height.max(1.0);

    if let Some(target) = buffer.hit(preferred_x, target_y)
        && !same_logical_cursor(target, cursor)
    {
        return Some(target);
    }

    // hit() only sees the currently laid-out viewport. At the first/last
    // visible line it can return the current cursor again even though the
    // document has more lines. Fall back to cosmic-text's layout-aware
    // Up/Down motion so navigation can cross the viewport boundary.
    let motion = if direction < 0 {
        CosmicMotion::Up
    } else {
        CosmicMotion::Down
    };
    buffer
        .cursor_motion(font_system, cursor, None, motion)
        .map(|(target, _)| target)
        .filter(|target| !same_logical_cursor(*target, cursor))
}

fn image_base_dir() -> std::path::PathBuf {
    env::var_os("MDEDIT_IMAGE_BASE_DIR").map_or_else(
        || std::path::PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("fixtures"),
        std::path::PathBuf::from,
    )
}

fn image_ready_delay() -> Duration {
    const MAX_ACCEPTANCE_DELAY_MS: u64 = 30_000;

    let Some(raw) = env::var_os("MDEDIT_IMAGE_READY_DELAY_MS") else {
        return Duration::ZERO;
    };
    let Some(raw) = raw.to_str() else {
        eprintln!("[mdedit-ime-lab] MDEDIT_IMAGE_READY_DELAY_MS is not valid Unicode; ignoring");
        return Duration::ZERO;
    };

    match raw.trim().parse::<u64>() {
        Ok(milliseconds) => Duration::from_millis(milliseconds.min(MAX_ACCEPTANCE_DELAY_MS)),
        Err(error) => {
            eprintln!(
                "[mdedit-ime-lab] invalid MDEDIT_IMAGE_READY_DELAY_MS={raw:?}: {error}; ignoring"
            );
            Duration::ZERO
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq)]
struct ImageBlockLayout {
    width: f32,
    height: f32,
    rows: usize,
}

fn image_block_layout(
    intrinsic_width: u32,
    intrinsic_height: u32,
    available_width: f32,
    line_height: f32,
) -> ImageBlockLayout {
    let intrinsic_width = intrinsic_width.max(1) as f32;
    let intrinsic_height = intrinsic_height.max(1) as f32;
    let aspect = intrinsic_width / intrinsic_height;
    let max_width = available_width.min(IMAGE_BLOCK_MAX_WIDTH).max(line_height);
    let mut width = intrinsic_width.min(max_width);
    let mut height = width / aspect.max(f32::EPSILON);

    if height > IMAGE_BLOCK_MAX_HEIGHT {
        height = IMAGE_BLOCK_MAX_HEIGHT;
        width = (height * aspect).min(max_width);
    }

    let reserved_height = height + IMAGE_BLOCK_PADDING * 2.0;
    let rows = (reserved_height / line_height.max(1.0)).ceil().max(1.0) as usize;

    ImageBlockLayout {
        width: width.max(1.0),
        height: height.max(1.0),
        rows,
    }
}

fn image_block_rect(
    anchor_x: f32,
    line_top: f32,
    line_height: f32,
    layout: ImageBlockLayout,
) -> ScreenRect {
    let reserved_height = layout.rows as f32 * line_height;
    let x = TEXT_LEFT + anchor_x;
    let y = TEXT_TOP + line_top + (reserved_height - layout.height) * 0.5;
    ScreenRect::new(x, y, layout.width, layout.height, [1.0; 4])
}

#[derive(Clone, Copy, Debug, PartialEq)]
struct MathBlockLayout {
    width: f32,
    height: f32,
    rows: usize,
}

fn math_block_layout(
    intrinsic_width: u32,
    intrinsic_height: u32,
    available_width: f32,
    line_height: f32,
) -> MathBlockLayout {
    let intrinsic_width = intrinsic_width.max(1) as f32;
    let intrinsic_height = intrinsic_height.max(1) as f32;
    let max_width = available_width.min(MATH_BLOCK_MAX_WIDTH).max(line_height);

    let initial_scale = (MATH_BLOCK_MIN_HEIGHT / intrinsic_height).max(1.0);
    let mut width = intrinsic_width * initial_scale;
    let mut height = intrinsic_height * initial_scale;

    if width > max_width {
        let scale = max_width / width;
        width *= scale;
        height *= scale;
    }
    if height > MATH_BLOCK_MAX_HEIGHT {
        let scale = MATH_BLOCK_MAX_HEIGHT / height;
        width *= scale;
        height *= scale;
    }

    let reserved_height = height + MATH_BLOCK_PADDING * 2.0;
    let rows = (reserved_height / line_height.max(1.0)).ceil().max(1.0) as usize;

    MathBlockLayout {
        width: width.max(1.0),
        height: height.max(1.0),
        rows,
    }
}

fn math_block_rect(
    line_top: f32,
    line_height: f32,
    available_width: f32,
    layout: MathBlockLayout,
) -> ScreenRect {
    let reserved_height = layout.rows as f32 * line_height;
    let x = TEXT_LEFT + ((available_width - layout.width) * 0.5).max(0.0);
    let y = TEXT_TOP + line_top + (reserved_height - layout.height) * 0.5;
    ScreenRect::new(x, y, layout.width, layout.height, [1.0; 4])
}

#[derive(Clone, Copy, Debug, PartialEq)]
struct TableBlockLayout {
    width: f32,
    height: f32,
    rows: usize,
    columns: usize,
    visual_rows: usize,
}

#[derive(Clone, Copy, Debug)]
struct TableCellLayout<'a> {
    text: &'a str,
    bounds: ScreenRect,
    alignment: SyntaxTableAlignment,
    header: bool,
}

#[derive(Clone, Debug)]
struct TableTextSpec {
    text: String,
    bounds: ScreenRect,
    alignment: SyntaxTableAlignment,
    header: bool,
}

fn reservation_source_snapshot(session: &EditorSession) -> String {
    #[cfg(feature = "native-host-profiling")]
    let mut work = native_profile::WorkScope::new(native_profile::WorkKind::ReservationSource, 0);
    let text = session.document().text();
    #[cfg(feature = "native-host-profiling")]
    work.set_units(text.len() as u64);
    text
}

// Keep the earlier native archive protocol's source reads and counters when
// capturing its mapping witness. Normal rendering uses the payload's cached
// exact source-line count for both reservations and visible geometry.
fn preserve_widget_source_profile() -> bool {
    #[cfg(feature = "native-host-profiling")]
    if native_profile::capture_mapping_enabled() {
        return true;
    }
    false
}

fn widget_source_newlines(
    widget: &ProjectedWidget,
    archived_source: Option<&str>,
) -> Option<usize> {
    if let Some(source) = archived_source {
        source_range_newline_count(source, widget.source_range())
    } else {
        widget.source_newline_count()
    }
}

fn table_block_layout(
    columns: usize,
    visual_rows: usize,
    available_width: f32,
    line_height: f32,
) -> TableBlockLayout {
    let columns = columns.max(1);
    let visual_rows = visual_rows.max(1);
    let line_height = line_height.max(1.0);
    let width = available_width.min(TABLE_BLOCK_MAX_WIDTH).max(line_height);
    let height = line_height * visual_rows as f32;

    TableBlockLayout {
        width,
        height,
        rows: visual_rows,
        columns,
        visual_rows,
    }
}

fn table_block_rect(
    line_top: f32,
    line_height: f32,
    available_width: f32,
    layout: TableBlockLayout,
) -> ScreenRect {
    let reserved_height = layout.rows as f32 * line_height.max(1.0);
    let x = TEXT_LEFT + ((available_width - layout.width) * 0.5).max(0.0);
    let y = TEXT_TOP + line_top + (reserved_height - layout.height) * 0.5;
    ScreenRect::new(x, y, layout.width, layout.height, [1.0; 4])
}

fn table_cell_rect(
    block: ScreenRect,
    layout: TableBlockLayout,
    row: usize,
    column: usize,
) -> Option<ScreenRect> {
    if row >= layout.visual_rows || column >= layout.columns {
        return None;
    }

    let cell_width = block.width / layout.columns as f32;
    let cell_height = block.height / layout.visual_rows as f32;
    let x = block.x + cell_width * column as f32;
    let y = block.y + cell_height * row as f32;
    let width = if column + 1 == layout.columns {
        block.x + block.width - x
    } else {
        cell_width
    };
    let height = if row + 1 == layout.visual_rows {
        block.y + block.height - y
    } else {
        cell_height
    };

    Some(ScreenRect::new(x, y, width, height, [0.0; 4]))
}

fn table_cell_layouts<'a>(
    table: &'a TableWidgetData,
    block: ScreenRect,
    layout: TableBlockLayout,
) -> Vec<TableCellLayout<'a>> {
    let mut cells = Vec::new();
    let mut visual_row = 0;

    if !table.header().is_empty() {
        for (column, text) in table.header().iter().enumerate().take(layout.columns) {
            let Some(bounds) = table_cell_rect(block, layout, visual_row, column) else {
                continue;
            };
            cells.push(TableCellLayout {
                text,
                bounds,
                alignment: table
                    .alignments()
                    .get(column)
                    .copied()
                    .unwrap_or(SyntaxTableAlignment::None),
                header: true,
            });
        }
        visual_row += 1;
    }

    for row in table.rows() {
        if visual_row >= layout.visual_rows {
            break;
        }
        for (column, text) in row.iter().enumerate().take(layout.columns) {
            let Some(bounds) = table_cell_rect(block, layout, visual_row, column) else {
                continue;
            };
            cells.push(TableCellLayout {
                text,
                bounds,
                alignment: table
                    .alignments()
                    .get(column)
                    .copied()
                    .unwrap_or(SyntaxTableAlignment::None),
                header: false,
            });
        }
        visual_row += 1;
    }

    cells
}

const fn table_text_alignment(alignment: SyntaxTableAlignment) -> Align {
    match alignment {
        SyntaxTableAlignment::None | SyntaxTableAlignment::Left => Align::Left,
        SyntaxTableAlignment::Center => Align::Center,
        SyntaxTableAlignment::Right => Align::Right,
    }
}

fn table_text_bounds(bounds: ScreenRect) -> TextBounds {
    TextBounds {
        left: (bounds.x + TABLE_CELL_PADDING).floor() as i32,
        top: bounds.y.floor() as i32,
        right: (bounds.x + bounds.width - TABLE_CELL_PADDING).ceil() as i32,
        bottom: (bounds.y + bounds.height).ceil() as i32,
    }
}

fn card_text_bounds(bounds: ScreenRect) -> TextBounds {
    TextBounds {
        left: bounds.x.floor() as i32,
        top: bounds.y.floor() as i32,
        right: (bounds.x + bounds.width).ceil() as i32,
        bottom: (bounds.y + bounds.height).ceil() as i32,
    }
}

fn table_dimensions(table: &TableWidgetData) -> (usize, usize) {
    let columns = table
        .rows()
        .iter()
        .map(Vec::len)
        .chain(std::iter::once(table.header().len()))
        .chain(std::iter::once(table.alignments().len()))
        .max()
        .unwrap_or(1)
        .max(1);
    let visual_rows = usize::from(!table.header().is_empty()) + table.rows().len();
    (columns, visual_rows.max(1))
}

fn append_table_rects(output: &mut Vec<ScreenRect>, block: ScreenRect, layout: TableBlockLayout) {
    if let Some(header) = table_cell_rect(block, layout, 0, 0) {
        output.push(ScreenRect::new(
            block.x,
            block.y,
            block.width,
            header.height,
            TABLE_HEADER_COLOR,
        ));
    }

    let b = TABLE_GRID_THICKNESS;
    output.extend([
        ScreenRect::new(block.x, block.y, block.width, b, TABLE_GRID_COLOR),
        ScreenRect::new(
            block.x,
            block.y + block.height - b,
            block.width,
            b,
            TABLE_GRID_COLOR,
        ),
        ScreenRect::new(block.x, block.y, b, block.height, TABLE_GRID_COLOR),
        ScreenRect::new(
            block.x + block.width - b,
            block.y,
            b,
            block.height,
            TABLE_GRID_COLOR,
        ),
    ]);

    for column in 1..layout.columns {
        let Some(cell) = table_cell_rect(block, layout, 0, column) else {
            continue;
        };
        output.push(ScreenRect::new(
            cell.x,
            block.y,
            b,
            block.height,
            TABLE_GRID_COLOR,
        ));
    }

    for row in 1..layout.visual_rows {
        let Some(cell) = table_cell_rect(block, layout, row, 0) else {
            continue;
        };
        output.push(ScreenRect::new(
            block.x,
            cell.y,
            block.width,
            b,
            TABLE_GRID_COLOR,
        ));
    }
}

fn math_placeholder_rect(anchor_x: f32, line_top: f32, line_height: f32) -> ScreenRect {
    let height = (line_height - 6.0).clamp(8.0, line_height.max(8.0));
    ScreenRect::new(
        TEXT_LEFT + anchor_x,
        TEXT_TOP + line_top + (line_height - height) * 0.5,
        MATH_PLACEHOLDER_WIDTH,
        height,
        IMAGE_PLACEHOLDER_COLOR,
    )
}

fn image_placeholder_rect(anchor_x: f32, line_top: f32, line_height: f32) -> ScreenRect {
    let height = (line_height - 6.0).clamp(8.0, line_height.max(8.0));
    ScreenRect::new(
        TEXT_LEFT + anchor_x,
        TEXT_TOP + line_top + (line_height - height) * 0.5,
        IMAGE_PLACEHOLDER_WIDTH,
        height,
        IMAGE_PLACEHOLDER_COLOR,
    )
}

fn append_image_placeholder_rects(
    output: &mut Vec<ScreenRect>,
    bounds: ScreenRect,
    accent: [f32; 4],
) {
    let border = 1.5;
    output.extend([
        ScreenRect::new(bounds.x, bounds.y, bounds.width, border, accent),
        ScreenRect::new(
            bounds.x,
            bounds.y + bounds.height - border,
            bounds.width,
            border,
            accent,
        ),
        ScreenRect::new(bounds.x, bounds.y, border, bounds.height, accent),
        ScreenRect::new(
            bounds.x + bounds.width - border,
            bounds.y,
            border,
            bounds.height,
            accent,
        ),
        ScreenRect::new(
            bounds.x + 6.0,
            bounds.y + bounds.height * 0.55,
            (bounds.width - 12.0).max(1.0),
            2.0,
            accent,
        ),
    ]);
}

fn task_checkbox_rect(anchor_x: f32, line_top: f32, line_height: f32) -> ScreenRect {
    let x = (TEXT_LEFT + anchor_x - TASK_CHECKBOX_SIZE - TASK_CHECKBOX_GAP).max(2.0);
    let y = TEXT_TOP + line_top + (line_height - TASK_CHECKBOX_SIZE) * 0.5;
    ScreenRect::new(
        x,
        y,
        TASK_CHECKBOX_SIZE,
        TASK_CHECKBOX_SIZE,
        TASK_CHECKBOX_COLOR,
    )
}

fn task_checkbox_hit_rect(visual: ScreenRect) -> ScreenRect {
    let left = (visual.x - TASK_CHECKBOX_HIT_PADDING).max(0.0);
    let top = (visual.y - TASK_CHECKBOX_HIT_PADDING).max(0.0);
    let right = visual.x + visual.width + TASK_CHECKBOX_HIT_PADDING;
    let bottom = visual.y + visual.height + TASK_CHECKBOX_HIT_PADDING;
    ScreenRect::new(
        left,
        top,
        (right - left).max(visual.width),
        (bottom - top).max(visual.height),
        [0.0; 4],
    )
}

fn append_task_checkbox_rects(output: &mut Vec<ScreenRect>, bounds: ScreenRect, checked: bool) {
    let b = TASK_CHECKBOX_BORDER;
    output.extend([
        ScreenRect::new(bounds.x, bounds.y, bounds.width, b, TASK_CHECKBOX_COLOR),
        ScreenRect::new(
            bounds.x,
            bounds.y + bounds.height - b,
            bounds.width,
            b,
            TASK_CHECKBOX_COLOR,
        ),
        ScreenRect::new(bounds.x, bounds.y, b, bounds.height, TASK_CHECKBOX_COLOR),
        ScreenRect::new(
            bounds.x + bounds.width - b,
            bounds.y,
            b,
            bounds.height,
            TASK_CHECKBOX_COLOR,
        ),
    ]);

    if checked {
        let inset = 3.5;
        output.push(ScreenRect::new(
            bounds.x + inset,
            bounds.y + inset,
            (bounds.width - inset * 2.0).max(1.0),
            (bounds.height - inset * 2.0).max(1.0),
            TASK_CHECKBOX_CHECKED_COLOR,
        ));
    }
}

fn point_in_rect(x: f32, y: f32, rect: ScreenRect) -> bool {
    x >= rect.x && x <= rect.x + rect.width && y >= rect.y && y <= rect.y + rect.height
}

fn widget_action_at_pointer(
    regions: impl IntoIterator<Item = (ProjectedWidget, ScreenRect)>,
    pointer_x: f32,
    pointer_y: f32,
) -> Option<WidgetAction> {
    regions
        .into_iter()
        .find(|(_, rect)| point_in_rect(pointer_x, pointer_y, *rect))
        .and_then(|(widget, _)| widget.primary_action())
}

fn visual_horizontal_target(
    buffer: &mut Buffer,
    font_system: &mut FontSystem,
    cursor: CosmicCursor,
    direction: i32,
) -> Option<CosmicCursor> {
    let target = buffer.layout_runs().find_map(|run| {
        let current_x = run.cursor_position(&cursor)?;
        let mut cells = Vec::with_capacity(run.glyphs.len());

        for glyph in run.glyphs {
            let cluster = &run.text[glyph.start..glyph.end];
            let grapheme_count = cluster.grapheme_indices(true).count().max(1);
            let cell_width = glyph.w / grapheme_count as f32;

            for (ordinal, (relative_start, grapheme)) in cluster.grapheme_indices(true).enumerate()
            {
                let start = glyph.start + relative_start;
                let end = start + grapheme.len();
                let left = glyph.x + cell_width * ordinal as f32;
                let right = left + cell_width;

                let (left_cursor, right_cursor) = if glyph.level.is_rtl() {
                    (
                        CosmicCursor::new_with_affinity(run.line_i, end, glyphon::Affinity::Before),
                        CosmicCursor::new_with_affinity(
                            run.line_i,
                            start,
                            glyphon::Affinity::After,
                        ),
                    )
                } else {
                    (
                        CosmicCursor::new_with_affinity(
                            run.line_i,
                            start,
                            glyphon::Affinity::After,
                        ),
                        CosmicCursor::new_with_affinity(run.line_i, end, glyphon::Affinity::Before),
                    )
                };

                cells.push(VisualCaretCell {
                    left,
                    right,
                    left_cursor,
                    right_cursor,
                });
            }
        }

        visual_neighbor(&cells, current_x, cursor, direction)
    });

    if target.is_some() {
        return target;
    }

    let motion = if direction < 0 {
        CosmicMotion::Left
    } else {
        CosmicMotion::Right
    };
    buffer
        .cursor_motion(font_system, cursor, None, motion)
        .map(|(cursor, _)| cursor)
}

fn visual_neighbor(
    cells: &[VisualCaretCell],
    current_x: f32,
    cursor: CosmicCursor,
    direction: i32,
) -> Option<CosmicCursor> {
    const EPSILON: f32 = 0.01;

    let mut best: Option<(f32, f32, CosmicCursor)> = None;

    for cell in cells {
        let (eligible, distance, span, near_cursor, far_cursor) = if direction < 0 {
            (
                cell.left < current_x - EPSILON,
                (current_x - cell.right).max(0.0),
                (current_x - cell.left).abs(),
                cell.right_cursor,
                cell.left_cursor,
            )
        } else {
            (
                cell.right > current_x + EPSILON,
                (cell.left - current_x).max(0.0),
                (cell.right - current_x).abs(),
                cell.left_cursor,
                cell.right_cursor,
            )
        };

        if !eligible {
            continue;
        }

        // Affinity only selects which shaped run owns a cursor at a shared
        // logical boundary. Moving Left/Right must not consume a key press just
        // to flip affinity at the same byte offset; skip directly to the far
        // edge of the adjacent visual cell in that case.
        let candidate = if same_logical_cursor(near_cursor, cursor) {
            far_cursor
        } else {
            near_cursor
        };
        if same_logical_cursor(candidate, cursor) {
            continue;
        }

        let is_better = best.is_none_or(|(best_distance, best_span, _)| {
            distance < best_distance - EPSILON
                || ((distance - best_distance).abs() <= EPSILON && span < best_span)
        });
        if is_better {
            best = Some((distance, span, candidate));
        }
    }

    best.map(|(_, _, cursor)| cursor)
}

fn apply_platform_backend_default(_descriptor: &mut InstanceDescriptor) {
    #[cfg(target_os = "windows")]
    {
        _descriptor.backends = wgpu::Backends::DX12;
    }
}

fn same_logical_cursor(left: CosmicCursor, right: CosmicCursor) -> bool {
    left.line == right.line && left.index == right.index
}

#[cfg(test)]
fn display_anchor_to_cursor(text: &str, anchor: Anchor) -> CosmicCursor {
    let cursor = display_offset_to_cursor(text, anchor.offset.to_usize());
    CosmicCursor::new_with_affinity(
        cursor.line,
        cursor.index,
        match anchor.affinity {
            Affinity::Before => glyphon::Affinity::Before,
            Affinity::After => glyphon::Affinity::After,
        },
    )
}

fn cosmic_to_core_affinity(affinity: glyphon::Affinity) -> Affinity {
    match affinity {
        glyphon::Affinity::Before => Affinity::Before,
        glyphon::Affinity::After => Affinity::After,
    }
}

fn measure_layout_position(
    buffer: &mut Buffer,
    font_system: &mut FontSystem,
    text: &str,
    display_offset: usize,
) -> Option<LayoutPosition> {
    if display_offset > text.len() || !text.is_char_boundary(display_offset) {
        return None;
    }

    let cursor = display_offset_to_cursor(text, display_offset);
    if cursor.line >= buffer.lines.len() {
        return None;
    }

    buffer.shape_until_scroll(font_system, false);
    buffer.layout_runs().find_map(|run| {
        run.cursor_position(&cursor)
            .and_then(|inline| LayoutPosition::new(inline, run.line_top))
    })
}

/// Anchors are valid only for this layout, scroll position and IME overlay.
/// All five paint passes share the same source-ordered slice and coordinates.
struct RenderWidgets<'a> {
    widgets: &'a [ProjectedWidget],
    anchors: Vec<Option<(f32, f32, f32)>>,
    #[cfg(feature = "native-host-profiling")]
    witness: Option<WidgetCursorLookup>,
    #[cfg(test)]
    map_calls: usize,
}

impl<'a> RenderWidgets<'a> {
    fn new(
        live: &'a LivePreviewState,
        session: &EditorSession,
        display: &str,
        buffer: &Buffer,
    ) -> Self {
        let widgets = live.widgets(session);
        let lookup = WidgetCursorLookup::for_render(display, !widgets.is_empty());
        // Native archive capture requires a complete cursor/geometry witness
        // and the original per-pass work counters, including offscreen rows.
        #[cfg(feature = "native-host-profiling")]
        if native_profile::capture_mapping_enabled() {
            return Self {
                widgets,
                anchors: Vec::new(),
                witness: Some(lookup),
                #[cfg(test)]
                map_calls: 0,
            };
        }

        #[cfg(test)]
        let map_calls = std::cell::Cell::new(0usize);
        let cursor_for = |widget: &ProjectedWidget| {
            #[cfg(test)]
            map_calls.set(map_calls.get() + 1);
            let offset = live.source_anchor_to_display(
                session,
                Anchor::new(widget.source_range().start(), Affinity::Before),
            )?;
            Some(lookup.cursor(display, offset))
        };
        let range = visible_widget_range(
            widgets.len(),
            buffer.layout_runs().map(|run| run.line_i),
            |i| cursor_for(&widgets[i]).map(|cursor| cursor.line),
        );
        let widgets = &widgets[range];
        let anchors = widgets
            .iter()
            .map(|widget| anchor_geometry_for_cursor(buffer, cursor_for(widget)?))
            .collect();
        Self {
            widgets,
            anchors,
            #[cfg(feature = "native-host-profiling")]
            witness: None,
            #[cfg(test)]
            map_calls: map_calls.get(),
        }
    }
}

/// Only a logical line produced by layout_runs() can pass the original
/// geometry test. Use whole lines, not y or x estimates: wrapping, partial
/// rows and bidi runs still use the first matching run exactly as before.
fn visible_widget_range(
    count: usize,
    mut lines: impl Iterator<Item = usize>,
    mut line_at: impl FnMut(usize) -> Option<usize>,
) -> Range<usize> {
    if count == 0 {
        return 0..0;
    }
    let Some(first) = lines.next() else {
        return 0..0;
    };
    // With a handful of widgets two binary searches can cost as much
    // as mapping the entire slice. Still share each geometry across passes.
    if count <= 8 {
        return 0..count;
    }
    let (first, last) = lines.fold((first, first), |(min, max), line| {
        (min.min(line), max.max(line))
    });

    // Projection sorts widgets by source start. Mapping with a fixed Before
    // affinity, snapping down to grapheme stops, inserting reservation rows
    // and replacing a composition range all preserve nondecreasing line order.
    // Keep all equal endpoints. Unmappable probes fall back to the full scan.
    let mut partition = |line: usize, inclusive: bool| {
        let (mut lo, mut hi) = (0, count);
        while lo < hi {
            let mid = lo + (hi - lo) / 2;
            let at = line_at(mid)?;
            if at < line || (inclusive && at == line) {
                lo = mid + 1;
            } else {
                hi = mid;
            }
        }
        Some(lo)
    };
    match (partition(first, false), partition(last, true)) {
        (Some(start), Some(end)) if start <= end => start..end,
        _ => 0..count,
    }
}

fn anchor_geometry_for_cursor(buffer: &Buffer, cursor: CosmicCursor) -> Option<(f32, f32, f32)> {
    buffer.layout_runs().find_map(|run| {
        (run.line_i == cursor.line).then(|| {
            (
                run.cursor_position(&cursor).unwrap_or(0.0),
                run.line_top,
                run.line_height,
            )
        })
    })
}

/// A single render owns this lookup. Input/hit-testing retains the legacy wrapper.
enum WidgetCursorLookup {
    Legacy,
    Indexed(display_lines::DisplayLineIndex),
}
impl WidgetCursorLookup {
    fn for_render(text: &str, has_widgets: bool) -> Self {
        if !has_widgets {
            return Self::Legacy;
        }
        #[cfg(feature = "native-host-profiling")]
        if native_profile::legacy_preparation() {
            return Self::Legacy;
        }
        Self::Indexed(display_lines::DisplayLineIndex::new(text))
    }
    fn cursor(&self, text: &str, offset: usize) -> CosmicCursor {
        match self {
            Self::Legacy => display_offset_to_cursor(text, offset),
            Self::Indexed(index) => index.cursor(offset),
        }
    }
    #[cfg(feature = "native-host-profiling")]
    fn cursor_with_work(&self, text: &str, offset: usize) -> (CosmicCursor, u64) {
        match self {
            Self::Legacy => (
                display_offset_to_cursor(text, offset),
                offset.min(text.len()) as u64,
            ),
            Self::Indexed(index) => index.cursor_with_work(offset),
        }
    }
}
fn display_offset_to_cursor(text: &str, offset: usize) -> CosmicCursor {
    let offset = offset.min(text.len());
    let mut line = 0usize;
    let mut line_start = 0usize;

    for (index, byte) in text.as_bytes()[..offset].iter().enumerate() {
        if *byte == b'\n' {
            line += 1;
            line_start = index + 1;
        }
    }

    CosmicCursor::new(line, offset.saturating_sub(line_start))
}

/// Diagnostic reference walks sorted byte offsets once, independently of the
/// selected lookup and without a shared line-start table. Original order remains.
#[cfg(feature = "native-host-profiling")]
fn mapping_reference_cursors(text: &str, offsets: &[Option<usize>]) -> Vec<Option<CosmicCursor>> {
    let mut sorted = offsets
        .iter()
        .enumerate()
        .filter_map(|(id, offset)| offset.map(|offset| (offset.min(text.len()), id)))
        .collect::<Vec<_>>();
    sorted.sort_unstable();
    let mut output = vec![None; offsets.len()];
    let (mut position, mut line, mut line_start) = (0, 0, 0);
    for (offset, id) in sorted {
        while position < offset {
            if text.as_bytes()[position] == b'\n' {
                line += 1;
                line_start = position + 1;
            }
            position += 1;
        }
        output[id] = Some(CosmicCursor::new(line, offset - line_start));
    }
    output
}

fn cursor_to_display_offset(text: &str, cursor: CosmicCursor) -> Option<usize> {
    let mut line = 0usize;

    if cursor.line == 0 {
        return Some(cursor.index.min(text.len()));
    }

    for (index, byte) in text.as_bytes().iter().enumerate() {
        if *byte == b'\n' {
            line += 1;
            if line == cursor.line {
                let line_start = index + 1;
                let offset = line_start.checked_add(cursor.index)?;
                return Some(offset.min(text.len()));
            }
        }
    }

    None
}

#[cfg(test)]
mod tests {
    #[cfg(feature = "native-host-profiling")]
    #[test]
    fn streaming_widget_reference_preserves_unordered_crlf_unicode_byte_offsets() {
        let offsets = [
            Some(11),
            Some(8),
            None,
            Some(0),
            Some(100),
            Some(9),
            Some(4),
        ];
        let actual = super::mapping_reference_cursors("한🙂\r\nx\n", &offsets)
            .into_iter()
            .map(|c| c.map(|c| (c.line, c.index)))
            .collect::<Vec<_>>();
        assert_eq!(
            actual,
            [
                Some((2, 0)),
                Some((0, 8)),
                None,
                Some((0, 0)),
                Some((2, 0)),
                Some((1, 0)),
                Some((0, 4))
            ]
        );
    }
    use super::*;

    fn cursor(index: usize, affinity: glyphon::Affinity) -> CosmicCursor {
        CosmicCursor::new_with_affinity(0, index, affinity)
    }

    #[test]
    fn visible_widget_range_includes_wrapped_edges_and_bounds_probe_count() {
        // Model 21,550 sorted anchors, two per logical line. Soft-wrapping
        // repeats a line number, and identical anchors must stay in order.
        let mut probes = 0;
        let range = visible_widget_range(21_550, [202, 202, 203, 204, 204].into_iter(), |i| {
            probes += 1;
            Some(i / 2)
        });
        assert_eq!(range, 404..410);
        assert!(probes <= 32, "{probes} probes for six candidate widgets");
        assert_eq!(visible_widget_range(40, [9, 7, 8].into_iter(), Some), 7..10);
        assert_eq!(
            visible_widget_range(40, [7].into_iter(), |_| Some(7)),
            0..40
        );
        assert_eq!(
            visible_widget_range(1, [7].into_iter(), |_| panic!("tiny frames need no probes")),
            0..1
        );
        let probes = |_| None;
        assert_eq!(visible_widget_range(40, [7].into_iter(), probes), 0..40);
        assert_eq!(visible_widget_range(40, std::iter::empty(), probes), 0..0);
    }

    #[test]
    fn render_widget_frame_matches_full_scan_across_scroll_wrap_preedit_and_reservations() {
        let stanza = concat!(
            "- [ ] العربية 한글 🙂 long wrapped text and **bold**\r\n\r\n",
            "![a](a) ![b](b)\r\n\r\n",
            "|a|b|\r\n|-|-|\r\n|1|2|\r\n\r\n",
            "> [!note] 메모\r\n> 본문\r\n\r\n",
            "![[embedded]]\r\n\r\n$$\r\nx^2\r\n$$\r\n\r\n---\r\n\r\n",
        );
        let source = format!("start\r\n\r\n{}end", stanza.repeat(6));
        let mut session = EditorSession::new(&source).unwrap();
        let mut live = LivePreviewState::new();
        live.refresh(&session).unwrap();
        let mut font_system = FontSystem::new();
        let mut buffer = Buffer::new(&mut font_system, Metrics::new(FONT_SIZE, LINE_HEIGHT));
        buffer.set_size(Some(142.0), Some(LINE_HEIGHT * 4.25));
        let normal = Attrs::new().family(Family::SansSerif);

        for extra in [0, 3] {
            if extra != 0 {
                let reservations = live
                    .widgets(&session)
                    .iter()
                    .filter(|w| {
                        matches!(
                            w.kind(),
                            WidgetKind::Image
                                | WidgetKind::Table
                                | WidgetKind::DisplayMath
                                | WidgetKind::Callout
                        )
                    })
                    .map(|w| WidgetBlockReservation::new(w.source_range(), extra))
                    .collect();
                assert!(live.set_widget_reservations(reservations));
                session.handle(EditorInput::ImeEnabled).unwrap();
                session
                    .handle(EditorInput::ImePreedit {
                        text: "한🙂\n가".into(),
                        selection: None,
                    })
                    .unwrap();
                live.refresh(&session).unwrap();
            }
            let display = live.display_text().unwrap();
            let widgets = live.widgets(&session);
            assert!(widgets.len() >= 30);
            buffer.set_text(display, &normal, Shaping::Advanced, None);
            ensure_buffer_lines_match_display_text(&mut buffer, display, &normal);
            // Independent reference: original byte scan and first matching
            // layout run, including x=0 when the matching wrap has no glyph.
            let cursors = widgets
                .iter()
                .map(|widget| {
                    live.source_anchor_to_display(
                        &session,
                        Anchor::new(widget.source_range().start(), Affinity::Before),
                    )
                    .map(|offset| display_offset_to_cursor(display, offset))
                })
                .collect::<Vec<_>>();
            assert!(cursors.iter().flatten().map(|c| c.line).is_sorted());
            let mut seen = 0;
            for line in (0..buffer.lines.len()).step_by(2) {
                buffer.set_scroll(Scroll {
                    line,
                    vertical: LINE_HEIGHT * 0.4,
                    horizontal: 0.0,
                });
                buffer.shape_until_scroll(&mut font_system, false);
                let before = buffer.scroll();
                let expected = widgets
                    .iter()
                    .zip(&cursors)
                    .filter_map(|(widget, cursor)| {
                        let cursor = cursor.as_ref()?;
                        buffer.layout_runs().find_map(|run| {
                            (run.line_i == cursor.line).then(|| {
                                (
                                    widget.source_range(),
                                    (
                                        run.cursor_position(cursor).unwrap_or(0.0),
                                        run.line_top,
                                        run.line_height,
                                    ),
                                )
                            })
                        })
                    })
                    .collect::<Vec<_>>();
                let frame = RenderWidgets::new(&live, &session, display, &buffer);
                assert!(frame.widgets.len() < widgets.len());
                assert!(
                    frame.map_calls
                        <= frame.widgets.len() + 2 * (widgets.len().ilog2() as usize + 1)
                );
                let actual = frame
                    .widgets
                    .iter()
                    .zip(&frame.anchors)
                    .filter_map(|(w, anchor)| Some((w.source_range(), (*anchor)?)))
                    .collect::<Vec<_>>();
                assert_eq!(actual, expected, "extra={extra}, line={line}");
                assert_eq!(buffer.scroll(), before);
                seen += actual.len();
            }
            assert!(seen > 0);
        }
    }

    #[test]
    fn live_preview_acceptance_fixture_is_opt_in_and_markdown_rich() {
        assert_eq!(initial_document(false), DEFAULT_IME_DOCUMENT);

        let fixture = initial_document(true);
        assert_eq!(fixture, LIVE_PREVIEW_ACCEPTANCE_DOCUMENT);
        let normalized = fixture.replace("\r\n", "\n");
        assert!(normalized.contains("**strong text**"));
        assert!(normalized.contains("**outer *inner* tail**"));
        assert!(normalized.contains("Setext heading\n--------------"));
        assert!(normalized.contains("> > Nested block quote"));
        assert!(normalized.contains("한글"));
        assert!(normalized.contains("日本語"));
        assert!(normalized.contains("中文"));
    }

    #[test]
    fn accessibility_selection_maps_across_concealed_markdown_boundaries() {
        let mut session = EditorSession::new("**bold** tail").unwrap();
        session.set_caret(Anchor::new(TextSize::new(13), Affinity::After));

        let mut live_preview = LivePreviewState::new();
        live_preview.refresh(&session).unwrap();
        assert_eq!(live_preview.display_text(), Some("bold tail"));

        let projected = SelectionRange {
            anchor: Anchor::new(TextSize::new(0), Affinity::After),
            head: Anchor::new(TextSize::new(4), Affinity::Before),
        };
        let source = accessibility_selection_to_source(&live_preview, &session, projected).unwrap();

        assert_eq!(
            source.anchor,
            Anchor::new(TextSize::new(2), Affinity::After)
        );
        assert_eq!(source.head, Anchor::new(TextSize::new(6), Affinity::Before));
    }

    #[test]
    fn accessibility_caret_uses_projected_display_offset() {
        let mut session = EditorSession::new("**bold** tail").unwrap();
        session.set_caret(Anchor::new(TextSize::new(13), Affinity::After));

        let mut live_preview = LivePreviewState::new();
        live_preview.refresh(&session).unwrap();

        let projected = accessibility_display_selection(&live_preview, &session).unwrap();
        assert!(projected.is_caret());
        assert_eq!(
            projected.head.offset,
            TextSize::new("bold tail".len() as u32)
        );
    }

    #[test]
    fn shared_edges_match_byte_reference_across_block_boundaries() {
        let source = "한🙂\r\n".repeat(20);
        let original = source.as_bytes();
        for index in 0..original.len() {
            let mut changed = original.to_vec();
            changed[index] ^= 1;
            for limit in [0, 1, 63, 64, 65, 128, original.len(), usize::MAX] {
                assert_eq!(
                    shared_edge::<false>(original, &changed, limit),
                    index.min(limit)
                );
                assert_eq!(
                    shared_edge::<true>(original, &changed, limit),
                    (original.len() - 1 - index).min(limit)
                );
            }
            let left = &original[..index];
            let right = &original[index..];
            assert_eq!(shared_edge::<false>(original, left, usize::MAX), left.len());
            assert_eq!(
                shared_edge::<true>(original, right, usize::MAX),
                right.len()
            );
        }
    }

    #[test]
    fn changed_display_rows_match_full_sync_across_text_and_attribute_changes() {
        let mut fonts = FontSystem::new();
        let mut buffer = Buffer::new(&mut fonts, Metrics::new(FONT_SIZE, LINE_HEIGHT));
        let mut expected = Buffer::new(&mut fonts, Metrics::new(FONT_SIZE, LINE_HEIGHT));
        let normal = Attrs::new().family(Family::SansSerif);
        let preedit = normal.clone().color(Color::rgb(255, 214, 102));
        let displays = [
            ("", None),
            ("가", None),
            ("각", Some(0..3)),
            ("한\n", None),
            ("\n한", Some(1..4)),
            ("한\r\n", Some(0..3)),
            ("한\r\n", None),
            ("한\r", None),
            ("한\r\n🙂\nxyz", Some(0..3)),
            ("한\r\n🙂\nxyz", Some(5..9)),
            ("한\r\n🙂\nxyz", Some(5..13)),
            ("한\r\n🙂\nxyz", None),
            ("한\r\n🙂\nxyz", Some(11..11)),
            ("한\n\r\nxyz", None),
            ("한\n🙂\r\nxyz", Some(4..8)),
            ("👨‍👩‍👧\r\n🙂\nxyz", Some(0..18)),
            ("a\nb\nc\n", Some(2..5)),
            ("\n\n\n", None),
        ];
        for (previous, previous_range) in &displays {
            for (current, current_range) in &displays {
                rebuild_buffer_text(
                    &mut buffer,
                    previous,
                    previous_range.as_ref(),
                    &normal,
                    &preedit,
                );
                let expected_rows = current.split('\n').count();
                let same_rows = expected_rows == buffer.lines.len();
                let touched = sync_changed_display_lines(
                    &mut buffer,
                    previous,
                    previous_range.as_ref(),
                    current,
                    current_range.as_ref(),
                    &normal,
                    &preedit,
                );
                assert_eq!(touched.is_some(), same_rows);
                // Ineligible edits must leave the old buffer intact for the fallback.
                let (reference, range) = if same_rows {
                    (current, current_range)
                } else {
                    (previous, previous_range)
                };
                rebuild_buffer_text(&mut expected, reference, range.as_ref(), &normal, &preedit);
                assert_eq!(buffer.lines.len(), expected.lines.len());
                for (actual, expected) in buffer.lines.iter().zip(&expected.lines) {
                    assert_eq!(actual.text(), expected.text());
                    assert_eq!(actual.ending(), expected.ending());
                    assert_eq!(actual.attrs_list(), expected.attrs_list());
                }
            }
        }
    }

    #[test]
    fn local_edit_touches_only_its_row_and_preserves_viewport() {
        let mut font_system = FontSystem::new();
        let mut buffer = Buffer::new(&mut font_system, Metrics::new(FONT_SIZE, LINE_HEIGHT));
        buffer.set_size(Some(420.0), Some(LINE_HEIGHT * 4.0));
        let normal = Attrs::new().family(Family::SansSerif);
        let preedit = normal.clone().color(Color::rgb(255, 214, 102));
        let before = "line\n".repeat(2_000) + "Korean:\r\n" + &"tail\n".repeat(2_000);
        rebuild_buffer_text(&mut buffer, &before, None, &normal, &preedit);
        buffer.set_scroll(Scroll::new(1998, 0.0, 0.0));
        buffer.shape_until_scroll(&mut font_system, false);
        let scroll = buffer.scroll();
        let after = before.replace("Korean:", "Korean:한");
        let start = after.find('한').unwrap();
        let active = start..start + '한'.len_utf8();
        for (old, old_range, new, range) in [
            (&before, None, &after, Some(&active)),
            (&after, Some(&active), &after, None),
            (&after, None, &before, None),
        ] {
            assert_eq!(
                sync_changed_display_lines(
                    &mut buffer,
                    old,
                    old_range,
                    new,
                    range,
                    &normal,
                    &preedit
                ),
                Some(2000..2001),
            );
            assert_eq!(buffer.lines[2000].ending(), LineEnding::CrLf);
            let expected = if range.is_some() {
                preedit.color_opt
            } else {
                normal.color_opt
            };
            assert_eq!(
                buffer.lines[2000].attrs_list().get_span(7).color_opt,
                expected
            );
            buffer.shape_until_scroll(&mut font_system, false);
            assert_eq!(buffer.scroll(), scroll);
        }
    }

    #[test]
    fn ime_line_update_does_not_reset_buffer_scroll() {
        let mut font_system = FontSystem::new();
        let mut buffer = Buffer::new(&mut font_system, Metrics::new(FONT_SIZE, LINE_HEIGHT));
        buffer.set_size(Some(420.0), Some(LINE_HEIGHT * 4.0));
        let normal = Attrs::new().family(Family::SansSerif);
        let preedit = normal.clone().color(Color::rgb(255, 214, 102));
        let source = (0..40)
            .map(|index| format!("line {index:02}"))
            .collect::<Vec<_>>()
            .join("\n");

        buffer.set_text(&source, &normal, Shaping::Advanced, None);
        let mut scroll = buffer.scroll();
        scroll.line = 20;
        buffer.set_scroll(scroll);
        buffer.shape_until_scroll(&mut font_system, false);
        let stable = buffer.scroll();

        let mut with_preedit = source.clone();
        let insert = with_preedit.find("line 22").unwrap() + "line 22".len();
        with_preedit.insert(insert, '가');
        let range = insert..insert + "가".len();

        assert!(update_buffer_lines_in_place(
            &mut buffer,
            &with_preedit,
            Some(&range),
            &normal,
            &preedit,
        ));
        assert_eq!(buffer.scroll(), stable);

        buffer.shape_until_scroll(&mut font_system, false);
        assert_eq!(buffer.scroll(), stable);
    }

    #[test]
    fn crlf_ime_update_keeps_line_endings_out_of_shaped_text() {
        let mut font_system = FontSystem::new();
        let mut buffer = Buffer::new(&mut font_system, Metrics::new(FONT_SIZE, LINE_HEIGHT));
        let normal = Attrs::new().family(Family::SansSerif);
        let preedit = normal.clone().color(Color::rgb(255, 214, 102));
        buffer.set_text("before\r\nKorean:\r\n", &normal, Shaping::Advanced, None);
        ensure_buffer_lines_match_display_text(&mut buffer, "before\r\nKorean:\r\n", &normal);

        assert!(update_buffer_lines_in_place(
            &mut buffer,
            "before\r\nKorean:한\r\n",
            Some(&(15..18)),
            &normal,
            &preedit,
        ));
        assert_eq!(
            buffer
                .lines
                .iter()
                .map(BufferLine::text)
                .collect::<Vec<_>>(),
            vec!["before", "Korean:한", ""],
        );
        assert_eq!(buffer.lines[0].ending(), LineEnding::CrLf);
        assert_eq!(buffer.lines[1].ending(), LineEnding::CrLf);
        assert_eq!(buffer.lines[2].ending(), LineEnding::None);
        assert_eq!(
            buffer.lines[1].attrs_list().get_span(7).color_opt,
            preedit.color_opt
        );
        assert_eq!(
            buffer.lines[1].attrs_list().get_span(6).color_opt,
            normal.color_opt
        );
    }

    #[test]
    fn crlf_empty_widget_row_hit_does_not_skip_its_line_ending() {
        let mut font_system = FontSystem::new();
        let mut buffer = Buffer::new(&mut font_system, Metrics::new(FONT_SIZE, LINE_HEIGHT));
        buffer.set_size(Some(600.0), Some(400.0));
        let normal = Attrs::new().family(Family::SansSerif);
        let source = "above\r\n\r\nbelow";
        buffer.set_text(source, &normal, Shaping::Advanced, None);
        assert!(update_buffer_lines_in_place(
            &mut buffer,
            source,
            None,
            &normal,
            &normal
        ));
        buffer.shape_until_scroll(&mut font_system, false);

        let hit = buffer.hit(100.0, LINE_HEIGHT * 1.5).expect("empty row hit");
        assert_eq!(cursor_to_display_offset(source, hit), Some(7));
    }

    #[test]
    fn crlf_preedit_rebuild_preserves_rows_attributes_and_visible_content() {
        for (display, preedit_range, endings) in [
            (
                "above\nKorean:한\nbelow\n",
                13..16,
                [LineEnding::Lf, LineEnding::Lf, LineEnding::Lf],
            ),
            (
                "above\r\nKorean:한\r\nbelow\r\n",
                14..17,
                [LineEnding::CrLf, LineEnding::CrLf, LineEnding::CrLf],
            ),
            (
                "above\r\nKorean:한\nbelow\r\n",
                14..17,
                [LineEnding::CrLf, LineEnding::Lf, LineEnding::CrLf],
            ),
        ] {
            let mut font_system = FontSystem::new();
            let mut buffer = Buffer::new(&mut font_system, Metrics::new(FONT_SIZE, LINE_HEIGHT));
            buffer.set_size(Some(600.0), Some(LINE_HEIGHT * 2.0));
            let normal = Attrs::new().family(Family::SansSerif);
            let preedit = normal.clone().color(Color::rgb(255, 214, 102));
            buffer.set_text("above\nbelow", &normal, Shaping::Advanced, None);
            assert!(!update_buffer_lines_in_place(
                &mut buffer,
                display,
                Some(&preedit_range),
                &normal,
                &preedit
            ));

            rebuild_buffer_text(
                &mut buffer,
                display,
                Some(&preedit_range),
                &normal,
                &preedit,
            );
            assert_eq!(
                buffer
                    .lines
                    .iter()
                    .map(BufferLine::text)
                    .collect::<Vec<_>>(),
                vec!["above", "Korean:한", "below", ""],
                "rebuilding preedit must keep one buffer row per source line",
            );
            for (line, ending) in buffer.lines.iter().zip(endings) {
                assert_eq!(line.ending(), ending);
            }
            assert_eq!(
                buffer.lines[1].attrs_list().get_span(7).color_opt,
                preedit.color_opt
            );
            buffer.set_scroll(Scroll::new(1, 0.0, 0.0));
            buffer.shape_until_scroll(&mut font_system, false);
            assert_eq!(buffer.layout_runs().next().unwrap().text, "Korean:한");
        }
    }

    #[test]
    fn fallback_keeps_lf_then_empty_crlf_row_distinct() {
        let mut font_system = FontSystem::new();
        let mut buffer = Buffer::new(&mut font_system, Metrics::new(FONT_SIZE, LINE_HEIGHT));
        let normal = Attrs::new().family(Family::SansSerif);
        let preedit = normal.clone().color(Color::rgb(255, 214, 102));

        rebuild_buffer_text(
            &mut buffer,
            "above\n\r\n한글",
            Some(&(8..11)),
            &normal,
            &preedit,
        );

        assert_eq!(buffer.lines[0].ending(), LineEnding::Lf);
        assert_eq!(buffer.lines[1].text(), "");
        assert_eq!(buffer.lines[1].ending(), LineEnding::CrLf);
        assert_eq!(buffer.lines[2].text(), "한글");
        assert_eq!(
            buffer.lines[2].attrs_list().get_span(0).color_opt,
            preedit.color_opt,
        );
        assert_eq!(
            buffer.lines[2].attrs_list().get_span(3).color_opt,
            normal.color_opt,
        );
    }

    #[test]
    fn layout_measurement_does_not_scroll_to_offscreen_anchor() {
        let mut font_system = FontSystem::new();
        let mut buffer = Buffer::new(&mut font_system, Metrics::new(FONT_SIZE, LINE_HEIGHT));
        buffer.set_size(Some(420.0), Some(LINE_HEIGHT * 4.0));
        let attrs = Attrs::new().family(Family::SansSerif);
        let source = (0..40)
            .map(|index| format!("line {index:02}"))
            .collect::<Vec<_>>()
            .join("\n");

        buffer.set_text(&source, &attrs, Shaping::Advanced, None);
        let mut scroll = buffer.scroll();
        scroll.line = 20;
        buffer.set_scroll(scroll);
        buffer.shape_until_scroll(&mut font_system, false);
        let stable = buffer.scroll();

        let offset = source.find("line 02").unwrap();
        assert!(measure_layout_position(&mut buffer, &mut font_system, &source, offset).is_none());
        assert_eq!(buffer.scroll(), stable);
    }

    #[test]
    fn vertical_navigation_crosses_the_visible_viewport_boundary() {
        let mut font_system = FontSystem::new();
        let mut buffer = Buffer::new(&mut font_system, Metrics::new(FONT_SIZE, LINE_HEIGHT));
        buffer.set_size(Some(420.0), Some(LINE_HEIGHT * 4.0));
        let attrs = Attrs::new().family(Family::SansSerif);
        let source = (0..30)
            .map(|index| format!("line {index:02}"))
            .collect::<Vec<_>>()
            .join("\n");
        buffer.set_text(&source, &attrs, Shaping::Advanced, None);

        let mut scroll = buffer.scroll();
        scroll.line = 10;
        buffer.set_scroll(scroll);
        buffer.shape_until_scroll(&mut font_system, false);

        let cursor = CosmicCursor::new(10, 0);
        let (x, top, height) = buffer
            .layout_runs()
            .find_map(|run| {
                run.cursor_position(&cursor)
                    .map(|x| (x, run.line_top, run.line_height))
            })
            .expect("line 10 should be visible");
        assert!(top.abs() < 0.01);

        let target =
            vertical_target_cursor(&mut buffer, &mut font_system, cursor, x, top, height, -1)
                .expect("up should reach the preceding offscreen line");
        assert_eq!(target.line, 9);
    }

    #[test]
    fn horizontal_visual_navigation_crosses_newline() {
        let mut font_system = FontSystem::new();
        let mut buffer = Buffer::new(&mut font_system, Metrics::new(FONT_SIZE, LINE_HEIGHT));
        let attrs = Attrs::new().family(Family::SansSerif);
        buffer.set_text("abc\ndef", &attrs, Shaping::Advanced, None);
        buffer.shape_until_scroll(&mut font_system, false);

        let cursor = CosmicCursor::new(0, 3);
        let target = visual_horizontal_target(&mut buffer, &mut font_system, cursor, 1).unwrap();

        assert_eq!(target.line, 1);
        assert_eq!(target.index, 0);
    }

    #[test]
    fn table_cell_layouts_keep_payload_text_alignment_and_header_role() {
        let source = concat!(
            "before\n\n",
            "| Name | Score |\n",
            "| :--- | ---: |\n",
            "| Ada | 42 |\n",
            "\nafter\n",
        );
        let mut session = EditorSession::new(source).unwrap();
        session.set_caret(Anchor::new(TextSize::ZERO, Affinity::Before));
        let mut live_preview = LivePreviewState::new();
        live_preview.refresh(&session).unwrap();
        let table = live_preview
            .widgets(&session)
            .iter()
            .find_map(ProjectedWidget::table)
            .expect("table payload");

        let layout = table_block_layout(2, 2, 600.0, LINE_HEIGHT);
        let block = table_block_rect(0.0, LINE_HEIGHT, 600.0, layout);
        let cells = table_cell_layouts(table, block, layout);

        assert_eq!(cells.len(), 4);
        assert_eq!(
            cells.iter().map(|cell| cell.text).collect::<Vec<_>>(),
            vec!["Name", "Score", "Ada", "42"]
        );
        assert_eq!(
            cells.iter().map(|cell| cell.alignment).collect::<Vec<_>>(),
            vec![
                mdedit_markdown::SyntaxTableAlignment::Left,
                mdedit_markdown::SyntaxTableAlignment::Right,
                mdedit_markdown::SyntaxTableAlignment::Left,
                mdedit_markdown::SyntaxTableAlignment::Right,
            ]
        );
        assert!(cells[0].header);
        assert!(cells[1].header);
        assert!(!cells[2].header);
        assert!(cells[2].bounds.y > cells[0].bounds.y);
    }

    #[test]
    fn table_reservation_matches_concealed_source_line_breaks() {
        let source = concat!(
            "before\n\n",
            "| Name | Score |\n",
            "| :--- | ---: |\n",
            "| Ada | 42 |\n",
            "| Bob | 7 |\n",
            "\nafter",
        );
        let mut session = EditorSession::new(source).unwrap();
        session.set_caret(Anchor::new(
            TextSize::try_from_usize(source.len()).unwrap(),
            Affinity::After,
        ));
        let mut live_preview = LivePreviewState::new();
        live_preview.refresh(&session).unwrap();
        let widget = live_preview
            .widgets(&session)
            .iter()
            .find(|widget| widget.kind() == WidgetKind::Table)
            .expect("inactive table widget");

        assert_eq!(
            source_range_newline_count(source, widget.source_range()),
            Some(4),
            "inactive table must reserve every concealed source newline so reveal/conceal keeps the same vertical footprint",
        );
    }

    #[test]
    fn table_block_layout_reserves_one_visual_row_per_table_row() {
        let layout = table_block_layout(3, 4, 640.0, LINE_HEIGHT);

        assert_eq!(layout.columns, 3);
        assert_eq!(layout.visual_rows, 4);
        assert_eq!(layout.rows, 4);
        assert!((layout.height - LINE_HEIGHT * 4.0).abs() < 0.01);
        assert!(layout.width <= 640.0);
        assert!(layout.width <= TABLE_BLOCK_MAX_WIDTH);
    }

    #[test]
    fn table_cell_geometry_partitions_block_without_overlap() {
        let layout = table_block_layout(3, 3, 600.0, LINE_HEIGHT);
        let block = table_block_rect(0.0, LINE_HEIGHT, 600.0, layout);
        let first = table_cell_rect(block, layout, 0, 0).expect("first cell");
        let second = table_cell_rect(block, layout, 0, 1).expect("second cell");
        let last = table_cell_rect(block, layout, 2, 2).expect("last cell");

        assert!((first.x + first.width - second.x).abs() < 0.01);
        assert!((first.width - second.width).abs() < 0.01);
        assert!(last.x + last.width <= block.x + block.width + 0.01);
        assert!(last.y + last.height <= block.y + block.height + 0.01);
        assert!(table_cell_rect(block, layout, 3, 0).is_none());
        assert!(table_cell_rect(block, layout, 0, 3).is_none());
    }

    #[test]
    fn math_block_layout_scales_small_render_for_legibility_and_reserves_rows() {
        let layout = math_block_layout(120, 20, 640.0, LINE_HEIGHT);
        let rect = math_block_rect(0.0, LINE_HEIGHT, 640.0, layout);

        assert!(layout.height >= MATH_BLOCK_MIN_HEIGHT - 0.01);
        assert!(layout.rows >= 2);
        assert!(layout.width <= MATH_BLOCK_MAX_WIDTH);
        assert!(rect.x >= TEXT_LEFT);
        assert!(rect.y >= TEXT_TOP);
    }

    #[test]
    fn math_block_layout_caps_large_render() {
        let layout = math_block_layout(3000, 1000, 640.0, LINE_HEIGHT);

        assert!(layout.width <= 640.0);
        assert!(layout.height <= MATH_BLOCK_MAX_HEIGHT);
        assert!(layout.rows >= 1);
    }

    #[test]
    fn math_placeholder_stays_within_one_text_row() {
        let rect = math_placeholder_rect(0.0, 0.0, LINE_HEIGHT);

        assert!(rect.height < LINE_HEIGHT);
        assert_eq!(rect.width, MATH_PLACEHOLDER_WIDTH);
    }

    #[test]
    fn image_block_layout_reserves_multiple_rows_and_preserves_aspect_ratio() {
        let layout = image_block_layout(200, 100, 640.0, LINE_HEIGHT);
        let rect = image_block_rect(0.0, 0.0, LINE_HEIGHT, layout);

        assert!(layout.rows >= 4);
        assert!(layout.height > LINE_HEIGHT);
        assert!(layout.height <= IMAGE_BLOCK_MAX_HEIGHT);
        assert!(layout.width <= IMAGE_BLOCK_MAX_WIDTH);
        assert!((rect.width / rect.height - 2.0).abs() < 0.01);
        assert!(rect.x >= TEXT_LEFT);
        assert!(rect.y >= TEXT_TOP);
        assert!(rect.y + rect.height <= TEXT_TOP + layout.rows as f32 * LINE_HEIGHT);
    }

    #[test]
    fn small_fixture_image_still_reserves_enough_rows_for_native_height() {
        let layout = image_block_layout(96, 48, 640.0, LINE_HEIGHT);

        assert_eq!(layout.width, 96.0);
        assert_eq!(layout.height, 48.0);
        assert_eq!(layout.rows, 3);
    }

    #[test]
    fn image_placeholder_uses_one_text_row_until_decode_completes() {
        let rect = image_placeholder_rect(0.0, 0.0, LINE_HEIGHT);
        assert!(rect.height < LINE_HEIGHT);
        assert_eq!(rect.width, IMAGE_PLACEHOLDER_WIDTH);

        let mut pieces = Vec::new();
        append_image_placeholder_rects(&mut pieces, rect, IMAGE_LOADING_COLOR);
        assert_eq!(pieces.len(), 5);
    }

    #[test]
    fn block_widget_newlines_match_canonical_ranges_across_revision_and_history() {
        for (line_end, final_newline) in [("\n", ""), ("\r\n", "\r\n")] {
            let mut source = [
                "Plain word",
                "",
                "| \u{b9d0} | B |",
                "| - | - |",
                "| 1 | 2 |",
                "",
                "> [!note]- Title",
                "> \u{6f22}\u{5b57} body",
                ">",
                "> Second line\u{2028}not a source line break",
            ]
            .join(line_end);
            source.push_str(final_newline);
            let mut session = EditorSession::new(&source).unwrap();
            session.set_caret(Anchor::new(
                TextSize::try_from_usize("Plain ".len()).unwrap(),
                Affinity::After,
            ));
            let mut preview = LivePreviewState::new();
            preview.refresh(&session).unwrap();

            let counts = |preview: &LivePreviewState, session: &EditorSession| {
                let source = session.document().text();
                let widgets = preview
                    .widgets(session)
                    .iter()
                    .filter(|widget| {
                        matches!(widget.kind(), WidgetKind::Table | WidgetKind::Callout)
                    })
                    .map(|widget| {
                        let expected = source_range_newline_count(&source, widget.source_range());
                        assert_eq!(widget_source_newlines(widget, None), expected);
                        assert_eq!(widget_source_newlines(widget, Some(&source)), expected);
                        assert_eq!(widget_source_newlines(widget, Some("")), None);
                        (
                            widget.kind(),
                            widget.source_range().start(),
                            expected.unwrap(),
                        )
                    })
                    .collect::<Vec<_>>();
                assert_eq!(widgets.len(), 2);
                widgets
            };
            let original = counts(&preview, &session);
            session
                .handle(EditorInput::InsertText("\u{d55c}".to_owned()))
                .unwrap();
            preview.refresh(&session).unwrap();
            let shifted = counts(&preview, &session);
            for ((old_kind, old_start, old_count), (kind, start, count)) in
                original.iter().zip(&shifted)
            {
                assert_eq!(old_kind, kind);
                assert_eq!(old_count, count);
                assert_eq!(old_start.get() + 3, start.get());
            }
            session.handle(EditorInput::Undo).unwrap();
            preview.refresh(&session).unwrap();
            assert_eq!(counts(&preview, &session), original);
            session.handle(EditorInput::Redo).unwrap();
            preview.refresh(&session).unwrap();
            assert_eq!(counts(&preview, &session), shifted);
        }
    }

    #[test]
    fn task_checkbox_click_padding_toggles_and_round_trips_history() {
        let source = "- [ ] unchecked task\n";
        let mut session = EditorSession::new(source).unwrap();
        session.set_caret(Anchor::new(
            TextSize::try_from_usize(source.len()).unwrap(),
            Affinity::After,
        ));
        let mut live_preview = LivePreviewState::new();
        live_preview.refresh(&session).unwrap();
        let widget = live_preview
            .widgets(&session)
            .iter()
            .find(|widget| widget.kind() == WidgetKind::TaskCheckbox)
            .expect("task checkbox widget")
            .clone();

        let visual = task_checkbox_rect(0.0, 0.0, LINE_HEIGHT);
        let hit = task_checkbox_hit_rect(visual);
        let click_x = visual.x - 3.0;
        let click_y = visual.y + visual.height * 0.5;

        assert!(!point_in_rect(click_x, click_y, visual));
        assert!(point_in_rect(click_x, click_y, hit));
        let action = widget_action_at_pointer(vec![(widget, hit)], click_x, click_y)
            .expect("padded checkbox target must resolve a widget action");
        let WidgetAction::SetTaskChecked {
            marker_range,
            checked,
        } = action;
        assert!(checked);

        session
            .handle(EditorInput::WidgetReplace {
                range: marker_range,
                text: action.replacement_text().to_owned(),
            })
            .unwrap();
        assert_eq!(session.document().text(), "- [x] unchecked task\n");

        session.handle(EditorInput::Undo).unwrap();
        assert_eq!(session.document().text(), source);
        session.handle(EditorInput::Redo).unwrap();
        assert_eq!(session.document().text(), "- [x] unchecked task\n");
    }

    #[test]
    fn task_checkbox_geometry_stays_in_the_left_gutter_and_is_hittable() {
        let rect = task_checkbox_rect(0.0, 0.0, LINE_HEIGHT);

        assert!(rect.x < TEXT_LEFT);
        assert!(rect.y >= TEXT_TOP);
        assert!(point_in_rect(
            rect.x + rect.width * 0.5,
            rect.y + rect.height * 0.5,
            rect
        ));
        assert!(!point_in_rect(rect.x + rect.width + 1.0, rect.y, rect));

        let mut unchecked = Vec::new();
        append_task_checkbox_rects(&mut unchecked, rect, false);
        assert_eq!(unchecked.len(), 4);

        let mut checked = Vec::new();
        append_task_checkbox_rects(&mut checked, rect, true);
        assert_eq!(checked.len(), 5);
    }

    #[test]
    fn empty_widget_row_has_layout_run_for_native_geometry() {
        let mut font_system = FontSystem::new();
        let mut buffer = Buffer::new(&mut font_system, Metrics::new(FONT_SIZE, LINE_HEIGHT));
        let attrs = Attrs::new().family(Family::SansSerif);
        let display = "above\n\n\n\nbelow\n";

        buffer.set_text(display, &attrs, Shaping::Advanced, None);
        buffer.shape_until_scroll(&mut font_system, false);

        let rule_row = display_offset_to_cursor(display, "above\n\n".len()).line;
        let run = buffer
            .layout_runs()
            .find(|run| run.line_i == rule_row)
            .expect("empty widget row should retain layout geometry");

        assert!(run.line_height > 0.0);
    }

    fn reserve_fixture_widgets(
        preview: &mut LivePreviewState,
        session: &EditorSession,
        image_rows: usize,
        from_source: bool,
    ) -> bool {
        let source = from_source.then(|| session.document().text());
        let reservations = preview
            .widgets(session)
            .iter()
            .filter_map(|widget| {
                let range = widget.source_range();
                let rows = if widget.table().is_some() || widget.callout().is_some() {
                    widget_source_newlines(widget, source.as_deref())?
                } else {
                    widget.image()?;
                    image_rows
                };
                (rows > 0).then(|| {
                    WidgetBlockReservation::new(range, u16::try_from(rows).unwrap_or(u16::MAX))
                })
            })
            .collect::<Vec<_>>();
        assert_eq!(reservations.len(), 2 + usize::from(image_rows > 0));
        preview.set_widget_reservations(reservations)
    }

    #[test]
    fn ordinary_edits_publish_only_final_reserved_rows() {
        let source = concat!(
            "Intro\r\n\r\nPlain **bold** 한글🙂\r\n\r\n",
            "> [!note] Title\r\n> body\r\n\r\n",
            "| A | B |\r\n| - | - |\r\n| 1 | 2 |\r\n\r\n",
            "![alt](local.png)\r\n\r\ntail\r\n",
        );
        let mut session = EditorSession::new(source).unwrap();
        session.set_caret(Anchor::new(
            TextSize::try_from_usize(source.find("**bold**").unwrap()).unwrap(),
            Affinity::After,
        ));
        let mut fonts = FontSystem::new();
        let attrs = Attrs::new().family(Family::SansSerif);
        let mut legacy = LivePreviewState::new();
        let mut candidate = LivePreviewState::new();
        for (index, preview) in [&mut legacy, &mut candidate].into_iter().enumerate() {
            preview.refresh(&session).unwrap();
            assert!(reserve_fixture_widgets(preview, &session, 3, index == 0));
            preview.refresh(&session).unwrap();
        }

        for (name, edit, rebuilds) in [
            ("type", EditorInput::InsertText("x".into()), 0),
            ("delete", EditorInput::Delete(DeleteDirection::Backward), 0),
            ("paste", EditorInput::InsertText("日中\r\ncopy".into()), 1),
            ("undo", EditorInput::Undo, 1),
            ("redo", EditorInput::Redo, 1),
            (
                "long paste",
                EditorInput::InsertText("여러 줄 wrapped text 日中\r\n".repeat(24)),
                2,
            ),
        ] {
            let before = session.selections().clone();
            session.handle(edit).unwrap();
            assert!(history_action_should_follow_caret(
                &before,
                session.selections()
            ));
            let mut counts = [0, 0];
            let mut results = Vec::new();
            for (index, state) in [&mut legacy, &mut candidate].into_iter().enumerate() {
                assert!(state.widgets(&session).is_empty(), "stale widgets");
                let mut text = state.display_text().unwrap().to_owned();
                let mut buffer = Buffer::new(&mut fonts, Metrics::new(FONT_SIZE, LINE_HEIGHT));
                buffer.set_size(Some(420.0), Some(LINE_HEIGHT * 5.0));
                buffer.set_wrap(Wrap::Word);
                rebuild_buffer_text(&mut buffer, &text, None, &attrs, &attrs);
                let scroll = Scroll::new(1, 4.0, 0.0);
                buffer.set_scroll(scroll);
                buffer.shape_until_scroll(&mut fonts, false);

                let mut publish =
                    |state: &mut LivePreviewState, anchor: Option<ImeViewportAnchor>| {
                        state.refresh(&session).unwrap();
                        let next = state.display_text().unwrap();
                        if sync_changed_display_lines(
                            &mut buffer,
                            &text,
                            None,
                            next,
                            None,
                            &attrs,
                            &attrs,
                        )
                        .is_none()
                        {
                            counts[index] += 1;
                            rebuild_buffer_text(&mut buffer, next, None, &attrs, &attrs);
                            buffer.set_scroll(scroll);
                        }
                        next.clone_into(&mut text);
                        buffer.shape_until_scroll(&mut fonts, false);
                        let cursor = display_offset_to_cursor(
                            next,
                            state.display_caret_offset(&session).unwrap(),
                        );
                        let mut follow = true;
                        if let Some(anchor) = anchor {
                            restore_viewport_anchor(&mut buffer, &mut fonts, anchor, &mut follow);
                        }
                        if follow && buffer.cursor_position(&cursor).is_none() {
                            buffer.shape_until_cursor(&mut fonts, cursor, false);
                        }
                        buffer.layout_runs().find_map(|run| {
                            run.cursor_position(&cursor)
                                .map(|x| (x, run.line_top, run.line_height))
                        })
                    };
                let staged = index == 1 && stage_widget_projection(state, &session, None, true);
                let mut old_geometry = None;
                if !staged {
                    old_geometry = publish(state, None);
                }
                let provisional = staged.then(|| {
                    (
                        state.display_text().unwrap().to_owned(),
                        state.display_caret_offset(&session).unwrap(),
                    )
                });
                assert!(reserve_fixture_widgets(state, &session, 3, index == 0));
                let anchor = layout_viewport_anchor(
                    staged,
                    None,
                    None,
                    widget_reservation_viewport_anchor(scroll, true),
                );
                let final_geometry = publish(state, anchor);
                assert_eq!(final_geometry.is_none(), name == "long paste");
                let geometry = final_geometry
                    .or(old_geometry)
                    .or_else(|| {
                        let (text, offset) = provisional?;
                        counts[index] += 1;
                        ProvisionalCaret::capture(&buffer, &text, offset)
                            .geometry(&buffer, &mut fonts)
                    })
                    .unwrap();
                assert_eq!(buffer.scroll(), scroll);
                results.push((geometry, buffer));
            }
            assert_eq!(counts, [2, rebuilds], "{name}");
            assert_eq!(candidate.display_text(), legacy.display_text());
            assert_eq!(candidate.widgets(&session), legacy.widgets(&session));
            assert_eq!(
                candidate.display_caret_offset(&session),
                legacy.display_caret_offset(&session)
            );
            assert_eq!(
                accessibility_display_selection(&candidate, &session),
                accessibility_display_selection(&legacy, &session)
            );
            let [(old_caret, old), (new_caret, new)] = results.as_slice() else {
                unreachable!()
            };
            assert_eq!(old_caret, new_caret);
            assert_eq!(old.lines.len(), new.lines.len());
            for (a, b) in old.lines.iter().zip(&new.lines) {
                assert_eq!(a.text(), b.text());
                assert_eq!(a.ending(), b.ending());
                assert_eq!(a.attrs_list(), b.attrs_list());
            }
        }
    }

    #[test]
    fn provisional_geometry_matches_full_buffer_across_wrapping_and_scroll_clamps() {
        let text = "short\r\n\nlong wrapped 句子 text long words 한글🙂 repeated words here\r\n"
            .repeat(100);
        let mut fonts = FontSystem::new();
        let attrs = Attrs::new().family(Family::SansSerif);
        let mut buffer = Buffer::new(&mut fonts, Metrics::new(FONT_SIZE, LINE_HEIGHT));
        buffer.set_size(Some(106.0), Some(LINE_HEIGHT * 4.25));
        buffer.set_wrap(Wrap::Word);
        rebuild_buffer_text(&mut buffer, &text, None, &attrs, &attrs);
        for (row, offset) in text
            .match_indices("🙂")
            .enumerate()
            .map(|(i, (n, _))| (i * 3, n))
        {
            for line in [row.saturating_sub(12), row, row + 2, row + 12] {
                let scroll = Scroll::new(line, 7.0, 0.0);
                buffer.set_scroll(scroll);
                let provisional = ProvisionalCaret::capture(&buffer, &text, offset);
                assert!(provisional.text.len() < text.len() / 4);
                buffer.shape_until_scroll(&mut fonts, false);
                let cursor = display_offset_to_cursor(&text, offset);
                follow_layout_caret(&mut buffer, &mut fonts, cursor, text.len());
                let expected = visible_caret_geometry(&buffer, cursor);
                assert_eq!(
                    provisional.geometry(&buffer, &mut fonts),
                    expected,
                    "line={line} row={row}"
                );
            }
        }
    }

    #[test]
    fn ordinary_staging_requires_changed_revision_reservations_and_caret_follow() {
        let source = "![alt](img.png)\n\ntail";
        let mut session = EditorSession::new(source).unwrap();
        let mut state = LivePreviewState::new();
        session.set_caret(Anchor::new(
            TextSize::try_from_usize(source.len()).unwrap(),
            Affinity::After,
        ));
        state.refresh(&session).unwrap();
        session.handle(EditorInput::InsertText("a".into())).unwrap();
        assert!(!stage_widget_projection(&mut state, &session, None, true));
        state.refresh(&session).unwrap();
        let range = state.widgets(&session)[0].source_range();
        let reserve = || vec![WidgetBlockReservation::new(range, 3)];
        // An asynchronous image completing does not change source revision.
        assert!(state.set_widget_reservations(reserve()));
        assert!(!stage_widget_projection(&mut state, &session, None, true));
        state.refresh(&session).unwrap();
        session.handle(EditorInput::InsertText("b".into())).unwrap();
        // Manual scrolling or history with preserved selection has no caret follow.
        assert!(!stage_widget_projection(&mut state, &session, None, false));
        assert!(stage_widget_projection(&mut state, &session, None, true));
        assert!(!state.set_widget_reservations(reserve()));
        assert!(!state.refresh(&session).unwrap().changed());
        assert!(state.display_text().unwrap().ends_with("tailab"));
        assert!(layout_viewport_anchor(true, None, None, None).is_none());
        assert!(!stage_widget_projection(&mut state, &session, None, true));
    }

    #[test]
    fn ime_commit_before_reserved_widgets_publishes_only_final_rows() {
        let source = concat!(
            "# Heading\r\n\r\nPlain **bold** 한글🙂\r\n\r\n",
            "> [!note] Title\r\n> body\r\n\r\n",
            "| A | B |\r\n| - | - |\r\n| 1 | 2 |\r\n\r\n",
            "![alt](local.png)\r\n\r\ntail\r\n",
        );
        let mut session = EditorSession::new(source).unwrap();
        let offset = source.find("**bold**").unwrap();
        session.set_caret(Anchor::new(
            TextSize::try_from_usize(offset).unwrap(),
            Affinity::After,
        ));
        session.handle(EditorInput::ImeEnabled).unwrap();
        session
            .handle(EditorInput::ImePreedit {
                text: "한".into(),
                selection: Some(3..3),
            })
            .unwrap();

        let mut fonts = FontSystem::new();
        let normal = Attrs::new().family(Family::SansSerif);
        let preedit = normal.clone().color(Color::rgb(255, 214, 102));
        let mut original = LivePreviewState::new();
        let mut staged = LivePreviewState::new();
        for state in [&mut original, &mut staged] {
            state.refresh(&session).unwrap();
            assert!(reserve_fixture_widgets(state, &session, 0, false));
            state.refresh(&session).unwrap();
        }
        let mut buffer = Buffer::new(&mut fonts, Metrics::new(FONT_SIZE, LINE_HEIGHT));
        buffer.set_size(Some(420.0), Some(LINE_HEIGHT * 3.0));
        let display = staged.display_text().unwrap().to_owned();
        let range = staged.preedit_range();
        rebuild_buffer_text(&mut buffer, &display, range.as_ref(), &normal, &preedit);
        // Near the bottom, the legacy provisional display must clamp the scroll.
        let scroll = Scroll::new(buffer.lines.len() - 4, 4.0, 0.0);
        buffer.set_scroll(scroll);
        buffer.shape_until_scroll(&mut fonts, false);
        assert_eq!(buffer.scroll(), scroll);
        session.handle(EditorInput::ImeCommit("한".into())).unwrap();

        let mut counts = [0, 0];
        for (index, state) in [&mut original, &mut staged].into_iter().enumerate() {
            let mut text = display.clone();
            let mut span = range.clone();
            let mut publish = |state: &mut LivePreviewState| {
                state.refresh(&session).unwrap();
                let next = state.display_text().unwrap();
                let next_span = state.preedit_range();
                if sync_changed_display_lines(
                    &mut buffer,
                    &text,
                    span.as_ref(),
                    next,
                    next_span.as_ref(),
                    &normal,
                    &preedit,
                )
                .is_none()
                {
                    counts[index] += 1;
                    rebuild_buffer_text(&mut buffer, next, next_span.as_ref(), &normal, &preedit);
                    buffer.set_scroll(scroll);
                }
                next.clone_into(&mut text);
                span = next_span;
                buffer.shape_until_scroll(&mut fonts, false);
                buffer.scroll()
            };
            let deferred = index == 1
                && stage_widget_projection(
                    state,
                    &session,
                    Some(ImeViewportAnchor { scroll }),
                    false,
                );
            if !deferred {
                assert_ne!(publish(state), scroll);
            }
            assert!(reserve_fixture_widgets(state, &session, 0, false));
            publish(state);
            let anchor = layout_viewport_anchor(
                deferred,
                deferred.then_some(ImeViewportAnchor {
                    scroll: Scroll::default(),
                }),
                None,
                widget_reservation_viewport_anchor(scroll, true),
            )
            .unwrap();
            let mut follow_caret = true;
            restore_viewport_anchor(&mut buffer, &mut fonts, anchor, &mut follow_caret);
            assert!(!follow_caret);
            assert_eq!(buffer.scroll(), scroll);
            if index == 0 {
                rebuild_buffer_text(&mut buffer, &display, range.as_ref(), &normal, &preedit);
                buffer.set_scroll(scroll);
            }
        }
        assert_eq!(counts, [2, 0]);
        assert_eq!(staged.display_text(), original.display_text());
        assert_eq!(staged.preedit_range(), None);
        assert_eq!(
            accessibility_display_selection(&staged, &session),
            accessibility_display_selection(&original, &session)
        );
        assert_eq!(staged.widgets(&session), original.widgets(&session));
        for widget in original.widgets(&session) {
            let anchor = Anchor::new(widget.source_range().start(), Affinity::Before);
            assert_eq!(
                staged.source_anchor_to_display(&session, anchor),
                original.source_anchor_to_display(&session, anchor)
            );
        }
        let mut expected = Buffer::new(&mut fonts, Metrics::new(FONT_SIZE, LINE_HEIGHT));
        rebuild_buffer_text(
            &mut expected,
            original.display_text().unwrap(),
            None,
            &normal,
            &preedit,
        );
        assert_eq!(buffer.lines.len(), expected.lines.len());
        for (line, reference) in buffer.lines.iter().zip(&expected.lines) {
            assert_eq!(line.text(), reference.text());
            assert_eq!(line.ending(), reference.ending());
            assert_eq!(line.attrs_list(), reference.attrs_list());
        }

        // The IME window uses only visible layout runs. Compare a fresh full
        // layout at both the preserved manual scroll and the edited row.
        let cursor = display_offset_to_cursor(
            staged.display_text().unwrap(),
            staged.display_caret_offset(&session).unwrap(),
        );
        let caret = |buffer: &Buffer| {
            buffer.layout_runs().find_map(|run| {
                run.cursor_position(&cursor)
                    .map(|x| (x, run.line_top, run.line_height))
            })
        };
        expected.set_size(Some(420.0), Some(LINE_HEIGHT * 3.0));
        for position in [scroll, Scroll::new(1, 0.0, 0.0)] {
            for current in [&mut expected, &mut buffer] {
                current.set_scroll(position);
                current.shape_until_scroll(&mut fonts, false);
            }
            assert_eq!(caret(&buffer), caret(&expected));
            assert_eq!(caret(&buffer).is_none(), position == scroll);
        }

        // Late image dimensions, Undo and Redo must still update normally.
        let rows = image_block_layout(128, 96, 420.0, LINE_HEIGHT)
            .rows
            .saturating_sub(1);
        for input in [
            EditorInput::ImeDisabled,
            EditorInput::Undo,
            EditorInput::Redo,
        ] {
            session.handle(input).unwrap();
            for state in [&mut original, &mut staged] {
                assert!(!stage_widget_projection(state, &session, None, false));
                state.refresh(&session).unwrap();
                assert!(reserve_fixture_widgets(state, &session, rows, false));
                state.refresh(&session).unwrap();
            }
            assert_eq!(staged.display_text(), original.display_text());
            assert_eq!(
                staged.display_caret_offset(&session),
                original.display_caret_offset(&session)
            );
            assert_eq!(staged.widgets(&session), original.widgets(&session));
        }
    }

    #[test]
    fn ime_staging_preserves_preedit_and_edits_after_the_last_widget() {
        let source = "![alt](img.png)\n\ntail";
        let mut session = EditorSession::new(source).unwrap();
        session.set_caret(Anchor::new(
            TextSize::try_from_usize(source.len()).unwrap(),
            Affinity::After,
        ));
        let mut state = LivePreviewState::new();
        state.refresh(&session).unwrap();
        let range = state.widgets(&session)[0].source_range();
        let reserve = || vec![WidgetBlockReservation::new(range, 2)];
        state.set_widget_reservations(reserve());
        state.refresh(&session).unwrap();
        let ime = Some(ImeViewportAnchor {
            scroll: Scroll::new(1, 2.0, 0.0),
        });
        let widget = widget_reservation_viewport_anchor(Scroll::default(), true);
        assert_eq!(
            layout_viewport_anchor(false, ime, None, widget)
                .unwrap()
                .scroll,
            Scroll::new(1, 2.0, 0.0)
        );
        session
            .handle(EditorInput::ImePreedit {
                text: "ㅁ".into(),
                selection: None,
            })
            .unwrap();
        assert!(!stage_widget_projection(&mut state, &session, ime, false));
        state.refresh(&session).unwrap();
        session.handle(EditorInput::ImeCommit("마".into())).unwrap();
        assert!(!stage_widget_projection(&mut state, &session, None, false));
        assert!(stage_widget_projection(&mut state, &session, ime, false));
        assert!(!state.set_widget_reservations(reserve()));
        assert!(!state.refresh(&session).unwrap().changed());
        assert!(state.display_text().unwrap().ends_with("tail마"));
        assert_eq!(state.preedit_range(), None);
        assert_eq!(
            state.display_caret_offset(&session),
            Some(state.display_text().unwrap().len())
        );
    }

    #[test]
    fn first_widget_reservation_transition_restores_pre_transition_scroll() {
        let before = Scroll::new(101, 21.0, 0.0);
        let transient = Scroll::new(98, 21.0, 0.0);

        let anchor = widget_reservation_viewport_anchor(before, true)
            .expect("reservation transition must preserve the pre-transition viewport");

        assert_ne!(transient, before);
        assert_eq!(anchor.scroll, before);
        assert!(widget_reservation_viewport_anchor(before, false).is_none());
    }

    #[test]
    fn ime_viewport_anchor_keeps_exact_scroll_across_temporary_relayout() {
        let anchor = ImeViewportAnchor {
            scroll: Scroll::new(12, 4.0, 0.0),
        };
        let transient_scroll = Scroll::new(2, 93.0, 0.0);

        assert_ne!(transient_scroll, anchor.scroll);
        assert_eq!(anchor.scroll.line, 12);
        assert_eq!(anchor.scroll.vertical, 4.0);
    }

    #[test]
    fn visible_caret_is_not_force_scrolled_after_display_relayout() {
        let mut font_system = FontSystem::new();
        let mut buffer = Buffer::new(&mut font_system, Metrics::new(FONT_SIZE, LINE_HEIGHT));
        buffer.set_size(Some(420.0), Some(LINE_HEIGHT * 4.0));
        let attrs = Attrs::new().family(Family::SansSerif);
        let source = (0..40)
            .map(|index| format!("line {index:02}"))
            .collect::<Vec<_>>()
            .join("\n");

        buffer.set_text(&source, &attrs, Shaping::Advanced, None);
        let mut scroll = buffer.scroll();
        scroll.line = 20;
        scroll.vertical = 0.0;
        buffer.set_scroll(scroll);
        buffer.shape_until_scroll(&mut font_system, false);
        let stable_scroll = buffer.scroll();

        let changed = source.replace("line 20", "line 20 한");
        buffer.set_text(&changed, &attrs, Shaping::Advanced, None);
        buffer.set_scroll(stable_scroll);
        buffer.shape_until_scroll(&mut font_system, false);

        let caret_offset = changed.find("line 20 한").unwrap() + "line 20 한".len();
        let caret = display_offset_to_cursor(&changed, caret_offset);
        assert!(buffer.cursor_position(&caret).is_some());
        assert_eq!(buffer.scroll(), stable_scroll);
    }

    #[test]
    fn deferred_composition_text_survives_commit_but_not_preedit_consumption() {
        let mut deferred = DeferredCompositionText::default();
        assert!(deferred.capture(Some("*")));
        deferred.observe_preedit(Some("가"), "");
        assert_eq!(deferred.take_after_commit("가"), Some("*".to_owned()));

        assert!(deferred.capture(Some("*")));
        deferred.observe_preedit(Some("가"), "가*");
        assert_eq!(deferred.take_after_commit("가*"), None);
    }

    #[test]
    fn commit_that_already_contains_deferred_text_does_not_duplicate_it() {
        let mut deferred = DeferredCompositionText::default();
        assert!(deferred.capture(Some("*")));
        assert_eq!(deferred.take_after_commit("가*"), None);
    }

    #[test]
    fn trailing_newline_gets_explicit_empty_buffer_line() {
        let mut font_system = FontSystem::new();
        let mut buffer = Buffer::new(&mut font_system, Metrics::new(FONT_SIZE, LINE_HEIGHT));
        let attrs = Attrs::new().family(Family::SansSerif);

        buffer.set_rich_text([("abc\n", attrs.clone())], &attrs, Shaping::Advanced, None);
        assert_eq!(buffer.lines.len(), 1);

        ensure_buffer_lines_match_display_text(&mut buffer, "abc\n", &attrs);

        assert_eq!(buffer.lines.len(), 2);
        assert_eq!(buffer.lines[1].text(), "");
        let cursor = display_offset_to_cursor("abc\n", 4);
        assert_eq!(cursor.line, 1);
        assert_eq!(cursor.index, 0);

        buffer.shape_until_cursor(&mut font_system, cursor, false);
    }

    #[test]
    fn empty_japanese_preedit_on_trailing_line_has_valid_buffer_cursor() {
        let source = "line\n";
        let mut font_system = FontSystem::new();
        let mut buffer = Buffer::new(&mut font_system, Metrics::new(FONT_SIZE, LINE_HEIGHT));
        let attrs = Attrs::new().family(Family::SansSerif);

        buffer.set_rich_text([(source, attrs.clone())], &attrs, Shaping::Advanced, None);
        assert_eq!(buffer.lines.len(), 1);
        ensure_buffer_lines_match_display_text(&mut buffer, source, &attrs);

        let cursor = display_offset_to_cursor(source, source.len());
        assert!(cursor.line < buffer.lines.len());
        buffer.shape_until_cursor(&mut font_system, cursor, false);
    }

    #[test]
    fn visual_neighbor_moves_between_adjacent_ltr_cells_without_pixel_scanning() {
        let c0 = cursor(0, glyphon::Affinity::After);
        let c1 = cursor(1, glyphon::Affinity::Before);
        let c1_after = cursor(1, glyphon::Affinity::After);
        let c2 = cursor(2, glyphon::Affinity::Before);
        let cells = [
            VisualCaretCell {
                left: 0.0,
                right: 10.0,
                left_cursor: c0,
                right_cursor: c1,
            },
            VisualCaretCell {
                left: 10.0,
                right: 20.0,
                left_cursor: c1_after,
                right_cursor: c2,
            },
        ];

        assert_eq!(visual_neighbor(&cells, 0.0, c0, 1), Some(c1));
        assert_eq!(visual_neighbor(&cells, 20.0, c2, -1), Some(c1_after));
    }

    #[test]
    fn visual_neighbor_does_not_consume_a_press_on_affinity_only_ltr_boundary() {
        let c0 = cursor(0, glyphon::Affinity::After);
        let c1_before = cursor(1, glyphon::Affinity::Before);
        let c1_after = cursor(1, glyphon::Affinity::After);
        let c2 = cursor(2, glyphon::Affinity::Before);
        let cells = [
            VisualCaretCell {
                left: 0.0,
                right: 10.0,
                left_cursor: c0,
                right_cursor: c1_before,
            },
            VisualCaretCell {
                left: 10.0,
                right: 20.0,
                left_cursor: c1_after,
                right_cursor: c2,
            },
        ];

        assert_eq!(
            visual_neighbor(&cells, 10.0, c1_before, 1),
            Some(c2),
            "Right must move to the next visible grapheme, not only flip affinity",
        );
        assert_eq!(
            visual_neighbor(&cells, 10.0, c1_after, -1),
            Some(c0),
            "Left must move to the previous visible grapheme, not only flip affinity",
        );
    }

    #[test]
    fn visual_neighbor_preserves_same_x_bidi_boundary_transition() {
        let left_start = cursor(0, glyphon::Affinity::After);
        let left_end = cursor(1, glyphon::Affinity::Before);
        let right_start = cursor(4, glyphon::Affinity::After);
        let right_end = cursor(3, glyphon::Affinity::Before);
        let cells = [
            VisualCaretCell {
                left: 0.0,
                right: 10.0,
                left_cursor: left_start,
                right_cursor: left_end,
            },
            VisualCaretCell {
                left: 10.0,
                right: 20.0,
                left_cursor: right_start,
                right_cursor: right_end,
            },
        ];

        assert_eq!(
            visual_neighbor(&cells, 10.0, left_end, 1),
            Some(right_start)
        );
        assert_eq!(
            visual_neighbor(&cells, 10.0, right_start, -1),
            Some(left_end)
        );
    }

    #[test]
    fn selection_highlight_skips_unrelated_source_lines() {
        let start = CosmicCursor::new(2, 3);
        let end = CosmicCursor::new(2, 6);

        assert!(!selection_intersects_source_line(0, start, end));
        assert!(!selection_intersects_source_line(1, start, end));
        assert!(selection_intersects_source_line(2, start, end));
        assert!(!selection_intersects_source_line(3, start, end));
    }

    #[test]
    fn selection_highlight_includes_only_lines_between_multiline_endpoints() {
        let start = CosmicCursor::new(2, 3);
        let end = CosmicCursor::new(4, 6);

        assert!(!selection_intersects_source_line(1, start, end));
        assert!(selection_intersects_source_line(2, start, end));
        assert!(selection_intersects_source_line(3, start, end));
        assert!(selection_intersects_source_line(4, start, end));
        assert!(!selection_intersects_source_line(5, start, end));
    }

    #[test]
    fn checkbox_undo_restores_exact_manual_scroll_after_relayout() {
        let mut session = EditorSession::new("- [ ] task\n").unwrap();
        session.set_caret(Anchor::new(TextSize::ZERO, Affinity::Before));
        let marker = TextRange::new(TextSize::new(2), TextSize::new(5)).unwrap();

        session
            .handle(EditorInput::WidgetReplace {
                range: marker,
                text: "[x]".to_owned(),
            })
            .unwrap();
        let before_undo = session.selections().clone();
        session.handle(EditorInput::Undo).unwrap();
        assert_eq!(session.document().text(), "- [ ] task\n");
        assert_eq!(session.selections(), &before_undo);

        let mut font_system = FontSystem::new();
        let mut buffer = Buffer::new(&mut font_system, Metrics::new(FONT_SIZE, LINE_HEIGHT));
        buffer.set_size(Some(420.0), Some(LINE_HEIGHT * 4.0));
        let attrs = Attrs::new().family(Family::SansSerif);
        let text = (0..100)
            .map(|index| format!("line {index:02}"))
            .collect::<Vec<_>>()
            .join("\n");
        buffer.set_text(&text, &attrs, Shaping::Advanced, None);

        buffer.set_scroll(Scroll::new(64, 21.0, 0.0));
        buffer.shape_until_scroll(&mut font_system, false);
        let stable = buffer.scroll();
        assert!(stable.line > 0);

        let anchor =
            history_viewport_anchor(&before_undo, session.selections(), stable).expect("preserve");
        buffer.set_scroll(Scroll::new(0, 0.0, 0.0));
        buffer.shape_until_scroll(&mut font_system, false);
        assert_ne!(buffer.scroll(), stable);

        let mut follow_caret = true;
        restore_viewport_anchor(&mut buffer, &mut font_system, anchor, &mut follow_caret);
        assert!(!follow_caret);
        assert_eq!(buffer.scroll(), stable);
    }

    #[test]
    fn history_with_unchanged_selection_preserves_manual_viewport() {
        let selection = SelectionSet::caret(Anchor::new(TextSize::ZERO, Affinity::Before));

        assert!(
            !history_action_should_follow_caret(&selection, &selection),
            "widget undo/redo must not scroll back to an unrelated caret when selection is unchanged",
        );
    }

    #[test]
    fn history_with_restored_selection_follows_caret() {
        let before = SelectionSet::caret(Anchor::new(TextSize::new(12), Affinity::After));
        let after = SelectionSet::caret(Anchor::new(TextSize::new(4), Affinity::After));

        assert!(
            history_action_should_follow_caret(&before, &after),
            "ordinary history that restores a different selection should keep caret-follow behavior",
        );
    }

    #[test]
    fn shortcut_uses_physical_latin_key_under_non_latin_input_source() {
        assert_eq!(
            shortcut_character(Key::Character("ㅋ"), &PhysicalKey::Code(KeyCode::KeyZ),),
            Some('z'),
        );
        assert_eq!(
            shortcut_character(Key::Character("ㅁ"), &PhysicalKey::Code(KeyCode::KeyA),),
            Some('a'),
        );
        assert_eq!(
            shortcut_character(Key::Character("z"), &PhysicalKey::Code(KeyCode::KeyW),),
            Some('z'),
            "Latin logical layouts must take precedence over the physical fallback",
        );
    }

    #[test]
    fn selection_highlight_endpoints_keep_ordered_affinity() {
        let text = "가나다";
        let start = Anchor::new(TextSize::new(3), Affinity::Before);
        let end = Anchor::new(TextSize::new(6), Affinity::After);

        let start_cursor = display_anchor_to_cursor(text, start);
        let end_cursor = display_anchor_to_cursor(text, end);

        assert_eq!(start_cursor.affinity, glyphon::Affinity::Before);
        assert_eq!(end_cursor.affinity, glyphon::Affinity::After);
    }

    #[cfg(target_os = "windows")]
    #[test]
    fn windows_defaults_wgpu_to_dx12_before_environment_override() {
        let mut descriptor = InstanceDescriptor::new_without_display_handle();
        apply_platform_backend_default(&mut descriptor);
        assert_eq!(descriptor.backends, wgpu::Backends::DX12);
    }
}
