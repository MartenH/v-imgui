// Package testing (`import imgui.testing`) runs Dear ImGui frames without a window, for
// the tests of v-imgui and of programs that use it.
//
// A Harness owns a Dear ImGui context with the null renderer (it accepts the 1.92
// dynamic font atlas textures, so fonts work without a GPU). Input is queued through
// ImGuiIO's event queue, exactly as a platform backend does, and is seen by the next
// frame. Inside a frame, `h.record(name)` remembers the rectangle of the last item, so
// a test can click it or check the layout:
//
//	mut h := testing.Harness.new()
//	defer { h.free() }
//	mut clicks := &Count{}
//	ui := fn [mut clicks] (mut h testing.Harness) {
//		if imgui.button('OK') { clicks.n++ }
//		h.record('ok')
//		imgui.button('Cancel')
//		h.record('cancel')
//	}
//	h.frame(ui)                // lays out the buttons
//	h.click_item('ok', ui)     // three frames: move, press, release
//	assert clicks.n == 1
//	assert h.overlaps() == []  // no two recorded items overlap
//	assert h.clipped() == []   // every recorded item is fully visible
module testing

import imgui

// UiFn draws the content of one frame. With HarnessCfg.window (the default) it is
// called inside a window that covers the display.
pub type UiFn = fn (mut h Harness)

// HarnessCfg holds the options of Harness.new().
@[params]
pub struct HarnessCfg {
pub:
	display_size imgui.Vec2 = imgui.Vec2{800, 600}
	delta_time   f32        = f32(1.0 / 60.0) // seconds per frame
	config_flags imgui.ConfigFlags
	// freetype makes the font atlas rasterise with FreeType, as the host does.
	freetype bool
	// macos_behaviors sets io.ConfigMacOSXBehaviors, which Dear ImGui turns on by default
	// when it runs on macOS (Cmd instead of Ctrl for shortcuts and multi-selection, Alt to
	// move by words, ...). It is off by default, so that a test's injected input means
	// the same on every platform; turn it on to test the macOS behaviour.
	macos_behaviors bool
	// window wraps the ui of every frame in a window named window_name at (0, 0), of
	// size window_size (0: the display size), so widgets can be drawn directly.
	window       bool   = true
	window_name  string = 'testing'
	window_size  imgui.Vec2
	window_flags imgui.WindowFlags = imgui.WindowFlags.no_title_bar | .no_resize | .no_move | .no_collapse | .no_saved_settings
}

// ItemRect is an item's rectangle in screen coordinates, with the clip rectangle it
// was drawn in.
pub struct ItemRect {
pub:
	name     string
	id       u32 // ImGuiID of the item (0 for items without one, like text)
	min      imgui.Vec2
	max      imgui.Vec2
	clip_min imgui.Vec2
	clip_max imgui.Vec2
	frame    int // imgui.frame_count() when it was recorded
}

// size is max - min.
pub fn (r ItemRect) size() imgui.Vec2 {
	return r.max - r.min
}

// center is the middle of the rectangle, where click_item() clicks.
pub fn (r ItemRect) center() imgui.Vec2 {
	return imgui.vec2((r.min.x + r.max.x) / 2, (r.min.y + r.max.y) / 2)
}

// contains reports whether `p` is inside the rectangle (min inclusive, max exclusive).
pub fn (r ItemRect) contains(p imgui.Vec2) bool {
	return p.x >= r.min.x && p.y >= r.min.y && p.x < r.max.x && p.y < r.max.y
}

// overlaps reports whether the two rectangles share an area (touching edges do not).
pub fn (r ItemRect) overlaps(o ItemRect) bool {
	return r.min.x < o.max.x && o.min.x < r.max.x && r.min.y < o.max.y && o.min.y < r.max.y
}

// clipped reports whether part of the item is outside its clip rectangle, i.e. not
// fully visible.
pub fn (r ItemRect) clipped() bool {
	return r.min.x < r.clip_min.x || r.min.y < r.clip_min.y || r.max.x > r.clip_max.x
		|| r.max.y > r.clip_max.y
}

// last_item returns the rectangle, id and clip rectangle of the last item drawn. Call
// it inside a frame.
pub fn last_item() ItemRect {
	dl := C.igGetWindowDrawList()
	return ItemRect{
		id:       C.igGetItemID()
		min:      imgui.item_rect_min()
		max:      imgui.item_rect_max()
		clip_min: imgui.Vec2.from_c(C.ImDrawList_GetClipRectMin(dl))
		clip_max: imgui.Vec2.from_c(C.ImDrawList_GetClipRectMax(dl))
		frame:    imgui.frame_count()
	}
}

// Harness is a headless Dear ImGui context. Create it with Harness.new() and free it
// with free(); one harness at a time is current (frame() makes it current).
@[heap]
pub struct Harness {
pub:
	cfg HarnessCfg
mut:
	ctx   &C.ImGuiContext = unsafe { nil }
	nb    imgui.NullBackend
	items map[string]ItemRect
	order []string
}

// Harness.new creates a context with the null renderer and makes it current. The ini
// file is disabled.
pub fn Harness.new(cfg HarnessCfg) &Harness {
	mut h := &Harness{
		cfg: cfg
	}
	h.ctx = imgui.create_context()
	// CreateContext keeps an existing current context current
	imgui.set_current_context(h.ctx)
	mut io := imgui.io()
	io.DisplaySize = cfg.display_size.c()
	io.DeltaTime = cfg.delta_time
	io.IniFilename = unsafe { nil }
	io.ConfigFlags = io.ConfigFlags | cfg.config_flags
	io.ConfigMacOSXBehaviors = cfg.macos_behaviors
	h.nb = imgui.NullBackend.init()
	if cfg.freetype {
		imgui.use_freetype()
	}
	return h
}

// free shuts the null renderer down and destroys the context.
pub fn (mut h Harness) free() {
	if h.ctx == unsafe { nil } {
		return
	}
	imgui.set_current_context(h.ctx)
	h.nb.shutdown()
	imgui.destroy_context(ctx: h.ctx)
	h.ctx = unsafe { nil }
}

// frame runs one complete frame: new_frame, `ui` (inside the test window, see
// HarnessCfg.window), render, and the null renderer.
pub fn (mut h Harness) frame(ui UiFn) {
	imgui.set_current_context(h.ctx)
	mut io := imgui.io()
	io.DeltaTime = h.cfg.delta_time
	io.DisplaySize = h.cfg.display_size.c()
	imgui.new_frame()
	if h.cfg.window {
		size := if h.cfg.window_size.x > 0 && h.cfg.window_size.y > 0 {
			h.cfg.window_size
		} else {
			h.cfg.display_size
		}
		imgui.set_next_window_pos(imgui.vec2(0, 0), cond: .always)
		imgui.set_next_window_size(size, cond: .always)
		imgui.begin(h.cfg.window_name, flags: h.cfg.window_flags)
		ui(mut h)
		imgui.end()
	} else {
		ui(mut h)
	}
	imgui.render()
	h.nb.render()
}

// run runs `n` frames.
pub fn (mut h Harness) run(n int, ui UiFn) {
	for _ in 0 .. n {
		h.frame(ui)
	}
}

// record saves the rectangle of the last item under `name` (replacing an earlier one)
// and returns it. Call it inside a frame, right after the item.
pub fn (mut h Harness) record(name string) ItemRect {
	r := ItemRect{
		...last_item()
		name: name
	}
	if name !in h.items {
		h.order << name
	}
	h.items[name] = r
	return r
}

// item returns the rectangle recorded under `name`; it panics when there is none.
pub fn (h &Harness) item(name string) ItemRect {
	return h.items[name] or { panic('imgui.testing: no item `${name}` was recorded') }
}

// has_item reports whether an item was recorded under `name`.
pub fn (h &Harness) has_item(name string) bool {
	return name in h.items
}

// item_names returns the names recorded so far, in the order of their first record.
pub fn (h &Harness) item_names() []string {
	return h.order.clone()
}

// forget drops every recorded item.
pub fn (mut h Harness) forget() {
	h.items.clear()
	h.order.clear()
}

// overlaps returns 'a/b' for every pair of the named items (default: all recorded
// items) whose rectangles overlap; [] when none do.
pub fn (h &Harness) overlaps(names ...string) []string {
	list := if names.len > 0 { names } else { h.order }
	mut out := []string{}
	for i, a in list {
		for b in list[i + 1..] {
			if h.item(a).overlaps(h.item(b)) {
				out << '${a}/${b}'
			}
		}
	}
	return out
}

// clipped returns the named items (default: all recorded items) that are not fully
// inside their clip rectangle; [] when all are visible.
pub fn (h &Harness) clipped(names ...string) []string {
	list := if names.len > 0 { names } else { h.order }
	return list.filter(h.item(it).clipped())
}

// ---- input: queued now, seen by the next frame

// mouse_move moves the mouse to `pos` (screen coordinates).
pub fn (mut h Harness) mouse_move(pos imgui.Vec2) {
	imgui.io().add_mouse_pos_event(pos.x, pos.y)
}

// mouse_down presses mouse button `button`.
pub fn (mut h Harness) mouse_down(button imgui.MouseButton) {
	imgui.io().add_mouse_button_event(button, true)
}

// mouse_up releases mouse button `button`.
pub fn (mut h Harness) mouse_up(button imgui.MouseButton) {
	imgui.io().add_mouse_button_event(button, false)
}

// mouse_wheel turns the wheel: `delta.y` > 0 scrolls up, `delta.x` > 0 left.
pub fn (mut h Harness) mouse_wheel(delta imgui.Vec2) {
	imgui.io().add_mouse_wheel_event(delta.x, delta.y)
}

// key_down presses `key` (a modifier such as .mod_ctrl works too).
pub fn (mut h Harness) key_down(key imgui.Key) {
	imgui.io().add_key_event(key, true)
}

// key_up releases `key`.
pub fn (mut h Harness) key_up(key imgui.Key) {
	imgui.io().add_key_event(key, false)
}

// input_chars types the UTF-8 text `s` into the focused text field. It is passed as
// characters, never as a format string.
pub fn (mut h Harness) input_chars(s string) {
	imgui.io().add_input_characters_utf8(s)
}

// ---- interactions: queue input and run the frames it takes

// ClickCfg holds the options of click(), click_item() and double_click().
@[params]
pub struct ClickCfg {
pub:
	button imgui.MouseButton = .left
}

// click moves the mouse to `pos`, presses and releases the button, with a frame after
// each step (3 frames). Dear ImGui reports a button's click on the release frame.
pub fn (mut h Harness) click(pos imgui.Vec2, ui UiFn, cfg ClickCfg) {
	h.mouse_move(pos)
	h.frame(ui)
	h.mouse_down(cfg.button)
	h.frame(ui)
	h.mouse_up(cfg.button)
	h.frame(ui)
}

// click_item clicks the center of the item recorded as `name`.
pub fn (mut h Harness) click_item(name string, ui UiFn, cfg ClickCfg) {
	h.click(h.item(name).center(), ui, cfg)
}

// double_click clicks twice at `pos` (5 frames, well within the double-click time).
pub fn (mut h Harness) double_click(pos imgui.Vec2, ui UiFn, cfg ClickCfg) {
	h.click(pos, ui, cfg)
	h.mouse_down(cfg.button)
	h.frame(ui)
	h.mouse_up(cfg.button)
	h.frame(ui)
}

// DragCfg holds the options of drag().
@[params]
pub struct DragCfg {
pub:
	button imgui.MouseButton = .left
	steps  int               = 5 // mouse moves (one frame each) between press and release
}

// drag presses the button at `from`, moves to `to` in `steps` frames and releases it.
pub fn (mut h Harness) drag(from imgui.Vec2, to imgui.Vec2, ui UiFn, cfg DragCfg) {
	h.mouse_move(from)
	h.frame(ui)
	h.mouse_down(cfg.button)
	h.frame(ui)
	steps := if cfg.steps > 0 { cfg.steps } else { 1 }
	for i in 1 .. steps + 1 {
		t := f32(i) / f32(steps)
		h.mouse_move(imgui.vec2(from.x + (to.x - from.x) * t, from.y + (to.y - from.y) * t))
		h.frame(ui)
	}
	h.mouse_up(cfg.button)
	h.frame(ui)
}

// wheel moves the mouse to `pos` and turns the wheel by `delta` (one frame).
pub fn (mut h Harness) wheel(pos imgui.Vec2, delta imgui.Vec2, ui UiFn) {
	h.mouse_move(pos)
	h.mouse_wheel(delta)
	h.frame(ui)
}

// press presses and releases a key chord, e.g. imgui.chord(.mod_ctrl, .s) or
// imgui.chord(.enter): modifiers and key down, a frame, all up, a frame.
pub fn (mut h Harness) press(key_chord i32, ui UiFn) {
	mods := chord_mods(key_chord)
	key := unsafe { imgui.Key(key_chord & ~i32(imgui.Key.mod_mask)) }
	for m in mods {
		h.key_down(m)
	}
	if key != .none {
		h.key_down(key)
	}
	h.frame(ui)
	if key != .none {
		h.key_up(key)
	}
	for m in mods {
		h.key_up(m)
	}
	h.frame(ui)
}

fn chord_mods(key_chord i32) []imgui.Key {
	mut out := []imgui.Key{}
	for m in [imgui.Key.mod_ctrl, .mod_shift, .mod_alt, .mod_super] {
		if key_chord & i32(m) != 0 {
			out << m
		}
	}
	return out
}

// type_text types `s` into the focused text field (one frame).
pub fn (mut h Harness) type_text(s string, ui UiFn) {
	h.input_chars(s)
	h.frame(ui)
}
