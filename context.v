module imgui

// Context lifecycle, frames and global state. The host (host.c.v) does all of this for
// a window; these are for custom hosts and headless use.

// version is the Dear ImGui version string, e.g. '1.92.8'.
pub fn version() string {
	return vstring(C.igGetVersion())
}

// check_version asks Dear ImGui to verify that the sizes of its core structs, as V's C
// compiler sees them (cimgui.h), match the compiled library. It aborts with a message
// on a mismatch, like IMGUI_CHECKVERSION().
pub fn check_version() bool {
	return C.igDebugCheckVersionAndDataLayout(C.igGetVersion(), sizeof(C.ImGuiIO), sizeof(C.ImGuiStyle),
		sizeof(C.ImVec2_c), sizeof(C.ImVec4_c), sizeof(C.ImDrawVert), sizeof(u16))
}

@[params]
pub struct CreateContextCfg {
pub:
	// shared_font_atlas is a font atlas that several contexts use (FontAtlas.share());
	// nil: the context creates its own, io().Fonts.
	shared_font_atlas &C.ImFontAtlas = unsafe { nil }
}

// create_context creates a Dear ImGui context and makes it current. With
// cfg.shared_font_atlas, Dear ImGui deletes that atlas when the last context that uses it
// is destroyed.
pub fn create_context(cfg CreateContextCfg) &C.ImGuiContext {
	check_version()
	return C.igCreateContext(cfg.shared_font_atlas)
}

// destroy_context destroys `ctx` (nil: the current context).
pub fn destroy_context(ctx &C.ImGuiContext) {
	C.igDestroyContext(ctx)
}

// io returns the current context's ImGuiIO.
pub fn io() &C.ImGuiIO {
	return C.igGetIO_Nil()
}

// platform_io returns the current context's ImGuiPlatformIO.
pub fn platform_io() &C.ImGuiPlatformIO {
	return C.igGetPlatformIO_Nil()
}

// style returns the current style, for changing sizes and colours.
pub fn style() &C.ImGuiStyle {
	return C.igGetStyle()
}

// new_frame starts a frame (after the backends' NewFrame).
pub fn new_frame() {
	C.igNewFrame()
}

// end_frame ends a frame without rendering (render() calls it).
pub fn end_frame() {
	C.igEndFrame()
}

// render ends the frame and builds the draw data.
pub fn render() {
	C.igRender()
}

// draw_data returns the draw data built by the last render().
pub fn draw_data() &C.ImDrawData {
	return C.igGetDrawData()
}

// frame_count is the number of frames since the context was created.
pub fn frame_count() int {
	return C.igGetFrameCount()
}

// time is the time in seconds as Dear ImGui sees it (sum of io.DeltaTime).
pub fn time() f64 {
	return C.igGetTime()
}

pub enum Theme {
	dark
	light
	classic
}

// set_theme applies one of Dear ImGui's built-in colour themes.
pub fn set_theme(t Theme) {
	match t {
		.dark { C.igStyleColorsDark(unsafe { nil }) }
		.light { C.igStyleColorsLight(unsafe { nil }) }
		.classic { C.igStyleColorsClassic(unsafe { nil }) }
	}
}

// style_color returns the style colour `idx`.
pub fn style_color(idx Col) Vec4 {
	return Vec4.from_c(*C.igGetStyleColorVec4(idx))
}

// color_u32 returns the style colour `idx` packed as ImU32, with alpha multiplied.
pub fn color_u32(idx Col, alpha_mul f32) u32 {
	return C.igGetColorU32_Col(idx, alpha_mul)
}

// show_demo_window shows Dear ImGui's demo window (closes it by setting `open`).
pub fn show_demo_window(open &bool) {
	C.igShowDemoWindow(open)
}

// show_metrics_window shows Dear ImGui's metrics/debugger window.
pub fn show_metrics_window(open &bool) {
	C.igShowMetricsWindow(open)
}

// set_ini_filename sets where window positions are saved; '' disables the ini file.
// The string must stay alive while the context uses it (literals and app-owned
// strings do).
pub fn set_ini_filename(path string) {
	mut i := io()
	i.IniFilename = opt_cstr(path)
}

// NullBackend is Dear ImGui's null renderer: it accepts font textures without drawing
// anything. Use it to run frames without a window (tests, tools).
pub struct NullBackend {}

// NullBackend.init sets the renderer flags of the current context (including
// RendererHasTextures, so the 1.92 dynamic font atlas works).
pub fn NullBackend.init() NullBackend {
	C.ImGui_ImplNullRender_Init()
	return NullBackend{}
}

// render processes the frame's texture requests; call it after render().
pub fn (n NullBackend) render() {
	C.ImGui_ImplNullRender_RenderDrawData(draw_data())
}

// shutdown clears the backend flags again.
pub fn (n NullBackend) shutdown() {
	C.ImGui_ImplNullRender_Shutdown()
}
