// Tests of the color_style group: colour widgets and conversions (color.v), style colours,
// variables, Style and the style editor (style.v), and the tool windows (tool_window.v).
module main

import math
import imgui
import imgui.testing

fn near(a f32, b f32) bool {
	return math.abs(a - b) < 0.01
}

fn near4(a imgui.Vec4, b imgui.Vec4) bool {
	return near(a.x, b.x) && near(a.y, b.y) && near(a.z, b.z) && near(a.w, b.w)
}

// hover_find moves the mouse over the points from `from` to `to` (row by row, `step`
// apart), one frame each, until Dear ImGui reports the item `id` as hovered.
fn hover_find(mut h testing.Harness, id u32, ui testing.UiFn, from imgui.Vec2, to imgui.Vec2, step f32) ?imgui.Vec2 {
	mut y := from.y
	for y <= to.y {
		mut x := from.x
		for x <= to.x {
			p := imgui.vec2(x, y)
			h.mouse_move(p)
			h.frame(ui)
			if C.igGetHoveredID() == id {
				return p
			}
			x += step
		}
		y += step
	}
	return none
}

// ---- color.v

struct Rgb {
mut:
	col     [3]f32
	changed int
}

fn test_color_edit3_drag_changes_red() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Rgb{
		col: [f32(0.2), 0.5, 0.5]!
	}
	ui := fn [mut p] (mut h testing.Harness) {
		if imgui.color_edit3('rgb', &p.col) {
			p.changed++
		}
		h.record('rgb')
	}
	h.frame(ui)
	r := h.item('rgb')
	from := imgui.vec2(r.min.x + 15, r.center().y)
	h.drag(from, from + imgui.vec2(40, 0), ui)
	assert p.changed > 0
	assert p.col[0] > 0.3
	assert near(p.col[1], 0.5) && near(p.col[2], 0.5)
}

struct Edit3Sizes {
mut:
	col   [3]f32
	plain imgui.Vec2
	bare  imgui.Vec2
}

fn test_color_edit3_flags_reach_imgui() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Edit3Sizes{
		col: [f32(0.2), 0.5, 0.5]!
	}
	h.frame(fn [mut p] (mut h testing.Harness) {
		imgui.color_edit3('plain', &p.col)
		p.plain = imgui.item_rect_size()
		imgui.color_edit3('bare', &p.col, flags: .no_inputs | .no_label)
		p.bare = imgui.item_rect_size()
	})
	// without inputs and label only the colour square is left: the frame height square
	assert p.bare == imgui.vec2(13 + 2 * 3, 13 + 2 * 3)
	assert p.plain.x > 100
}

fn test_set_color_edit_options_switches_to_hsv() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Rgb{
		col: [f32(1), 0, 0]!
	}
	ui := fn [mut p] (mut h testing.Harness) {
		if imgui.color_edit3('hsv', &p.col, flags: .no_label) {
			p.changed++
		}
		h.record('hsv')
	}
	h.frame(fn (mut h testing.Harness) {
		imgui.set_color_edit_options(.display_hsv | .uint8)
	})
	h.frame(ui)
	r := h.item('hsv')
	from := imgui.vec2(r.min.x + 15, r.center().y)
	// the first input is now the hue: dragging it right turns red to orange/yellow
	h.drag(from, from + imgui.vec2(40, 0), ui)
	assert p.changed > 0
	assert near(p.col[0], 1)
	assert p.col[1] > 0.1
	assert near(p.col[2], 0)
}

fn test_set_color_edit_options_resets_unset_groups() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Rgb{
		col: [f32(0.2), 0.5, 0.5]!
	}
	ui := fn [mut p] (mut h testing.Harness) {
		if imgui.color_edit3('opt', &p.col, flags: .no_label) {
			p.changed++
		}
		h.record('opt')
	}
	// the display group is not set by the second call: it goes back to RGB, the default
	h.frame(fn (mut h testing.Harness) {
		imgui.set_color_edit_options(.display_hsv | .uint8)
	})
	h.frame(fn (mut h testing.Harness) {
		imgui.set_color_edit_options(.float)
	})
	h.frame(ui)
	r := h.item('opt')
	from := imgui.vec2(r.min.x + 15, r.center().y)
	// the first input is red again (as a float): dragging it only changes red
	h.drag(from, from + imgui.vec2(80, 0), ui)
	assert p.changed > 0
	assert p.col[0] > 0.3
	assert near(p.col[1], 0.5) && near(p.col[2], 0.5)
}

fn test_color_picker3_click_picks_saturation_value() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Rgb{
		col: [f32(1), 0, 0]!
	}
	ui := fn [mut p] (mut h testing.Harness) {
		imgui.push_item_width(200)
		if imgui.color_picker3('pick3', &p.col, flags: .no_side_preview) {
			p.changed++
		}
		h.record('pick3')
		imgui.pop_item_width()
	}
	h.frame(ui)
	r := h.item('pick3')
	// top left of the saturation/value square: saturation 0, value 1 (white)
	h.click(r.min + imgui.vec2(2, 2), ui)
	assert p.changed > 0
	assert p.col[0] > 0.95 && p.col[1] > 0.95 && p.col[2] > 0.95
}

struct Pick3Widths {
mut:
	col     [3]f32
	preview f32
	none    f32
}

fn test_color_picker3_no_side_preview_is_narrower() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Pick3Widths{
		col: [f32(1), 0, 0]!
	}
	h.frame(fn [mut p] (mut h testing.Harness) {
		imgui.push_item_width(200)
		imgui.color_picker3('preview', &p.col, flags: .no_label | .no_inputs)
		p.preview = imgui.item_rect_size().x
		imgui.color_picker3('none', &p.col, flags: .no_label | .no_inputs | .no_side_preview)
		p.none = imgui.item_rect_size().x
		imgui.pop_item_width()
	})
	// the side preview is a 3 frame heights wide swatch to the right of the bars
	assert p.none == 200
	assert p.preview == 200 + 4 + 3 * (13 + 2 * 3)
}

struct Rgba {
mut:
	col     imgui.Vec4
	changed int
	id      u32
}

fn test_color_picker4_alpha_bar_and_ref_col() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	original := imgui.Vec4{0, 0, 1, 0.5}
	mut p := &Rgba{
		col: imgui.Vec4{1, 0, 0, 1}
	}
	ui := fn [mut p, original] (mut h testing.Harness) {
		imgui.push_item_width(200)
		if imgui.color_picker4('pick4', &p.col, flags: .alpha_bar | .no_label, ref_col: original) {
			p.changed++
		}
		h.record('pick4')
		imgui.pop_item_width()
		// the id of the 'Original' swatch, inside the picker's id scope
		C.igPushID_Str(c'pick4')
		p.id = C.igGetID_Str(c'##original')
		C.igPopID()
	}
	h.frame(ui)
	r := h.item('pick4')
	// the saturation/value square sets the colour
	h.click(r.min + imgui.vec2(2, 2), ui)
	assert p.changed == 1
	assert p.col.y > 0.95 && p.col.w == 1
	// the side preview (right) shows the original colour: clicking it reverts to it
	pos := hover_find(mut h, p.id, ui, imgui.vec2(r.max.x - 8, r.min.y), imgui.vec2(r.max.x - 8,
		r.max.y), 3) or { panic('no Original swatch in the picker') }
	h.click(pos, ui)
	assert p.changed == 2
	assert near4(p.col, original)
	// with alpha_bar the item width (200) holds the square (200 - 2 * (19 + 4) = 154), the
	// hue bar at 158 and the alpha bar at 181, each 19 wide; the bottom of the alpha bar
	// is alpha 0 (without alpha_bar, x 190 would be the bottom of the hue bar)
	h.click(r.min + imgui.vec2(190, 153), ui)
	assert p.changed == 3
	assert p.col.w < 0.02
	assert near(p.col.x, original.x) && near(p.col.y, original.y) && near(p.col.z, original.z)
	// without ref_col there is no such swatch
	ui2 := fn [mut p] (mut h testing.Harness) {
		imgui.color_picker4('pick4', &p.col, flags: .alpha_bar | .no_label)
		h.record('pick4')
	}
	h.frame(ui2)
	assert hover_find(mut h, p.id, ui2, imgui.vec2(r.max.x - 8, r.min.y), imgui.vec2(r.max.x - 8,
		r.max.y), 3) == none
}

struct Clicks {
mut:
	n int
}

fn test_color_button_size_and_click() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut c := &Clicks{}
	ui := fn [mut c] (mut h testing.Harness) {
		if imgui.color_button('swatch##1', imgui.rgba(0, 128, 255, 255), size: imgui.vec2(40, 30)) {
			c.n++
		}
		h.record('sized')
		imgui.color_button('swatch##2', imgui.rgba(255, 0, 0, 255), flags: .no_tooltip | .no_border)
		h.record('default')
	}
	h.frame(ui)
	assert h.item('sized').size() == imgui.vec2(40, 30)
	// default size: a square of the frame height (font size + 2 * frame padding)
	d := h.item('default').size()
	assert d.x == d.y && d.x == 13 + 2 * 3
	h.click_item('sized', ui)
	assert c.n == 1
	assert h.overlaps() == []

	// hovering shows a tooltip after a short delay, except with ColorEditFlags.no_tooltip
	h.mouse_move(h.item('default').center())
	h.run(30, ui)
	assert C.igGetHoveredID() != 0
	assert !tooltip_active()
	h.mouse_move(h.item('sized').center())
	h.run(30, ui)
	assert tooltip_active()
}

// tooltip_active reports whether Dear ImGui showed a tooltip window in the last frame.
fn tooltip_active() bool {
	w := C.igFindWindowByName(c'##Tooltip_00')
	return w != unsafe { nil } && w.Active
}

struct Conv {
mut:
	done bool
}

fn test_color_conversions() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut c := &Conv{}
	h.frame(fn [mut c] (mut h testing.Harness) {
		// ImU32 is 0xAABBGGRR
		assert near4(imgui.color_convert_u32_to_float4(0xFF0000FF), imgui.Vec4{1, 0, 0, 1})
		assert near4(imgui.color_convert_u32_to_float4(0x80FF0000), imgui.Vec4{0, 0, 1, 0.502})
		col := imgui.rgba(12, 200, 99, 7)
		assert imgui.color_convert_u32_to_float4(col.u32()).u32() == col.u32()

		h0, s0, v0 := imgui.color_convert_rgb_to_hsv(1, 0, 0)
		assert near(h0, 0) && near(s0, 1) && near(v0, 1)
		h1, s1, v1 := imgui.color_convert_rgb_to_hsv(0, 0.5, 0.5)
		assert near(h1, 0.5) && near(s1, 1) && near(v1, 0.5)
		r, g, b := imgui.color_convert_hsv_to_rgb(1.0 / 3.0, 1, 1)
		assert near(r, 0) && near(g, 1) && near(b, 0)
		r2, g2, b2 := imgui.color_convert_hsv_to_rgb(h1, s1, v1)
		assert near(r2, 0) && near(g2, 0.5) && near(b2, 0.5)

		assert near4(imgui.hsv(0, 1, 1), imgui.Vec4{1, 0, 0, 1})
		assert near4(imgui.hsv(2.0 / 3.0, 1, 0.5, a: 0.25), imgui.Vec4{0, 0, 0.5, 0.25})
		mut v := imgui.Vec4{0.3, 0.3, 0.3, 0.7}
		v.set_hsv(1.0 / 3.0, 1, 1)
		assert near4(v, imgui.Vec4{0, 1, 0, 1})
		v.set_hsv(0, 0, 0.5, a: 0.5)
		assert near4(v, imgui.Vec4{0.5, 0.5, 0.5, 0.5})
		c.done = true
	})
	assert c.done
}

// ---- style.v

struct StyleProbe {
mut:
	pad_x   imgui.Vec2
	pad_y   imgui.Vec2
	w0      f32
	w1      f32
	h0      f32
	h1      f32
	button  imgui.Vec4
	opaque  u32
	half    u32
	u32_1   u32
	u32_mul u32
	u32_a   u32
}

fn test_push_style_variants_and_color_u32() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &StyleProbe{}
	h.frame(fn [mut p] (mut h testing.Harness) {
		imgui.button('b')
		p.w0 = imgui.item_rect_size().x
		p.h0 = imgui.item_rect_size().y
		imgui.push_style_var_x(.frame_padding, 11)
		p.pad_x = imgui.Vec2.from_c(imgui.style().FramePadding)
		imgui.button('b')
		p.w1 = imgui.item_rect_size().x
		imgui.pop_style_var()
		imgui.push_style_var_y(.frame_padding, 9)
		p.pad_y = imgui.Vec2.from_c(imgui.style().FramePadding)
		imgui.button('b')
		p.h1 = imgui.item_rect_size().y
		imgui.pop_style_var()

		imgui.push_style_color_u32(.button, 0xFF00FF00)
		p.button = imgui.style_color(.button)
		imgui.pop_style_color()

		red := imgui.Vec4{1, 0, 0, 1}
		p.opaque = imgui.color_u32_vec4(red)
		p.u32_1 = imgui.color_u32_u32(0xFF0000FF)
		p.u32_mul = imgui.color_u32_u32(0xFF0000FF, alpha_mul: 0.5)
		imgui.push_style_var(.alpha, 0.5)
		p.half = imgui.color_u32_vec4(red)
		p.u32_a = imgui.color_u32_u32(0xFF0000FF)
		imgui.pop_style_var()
	})
	// FramePadding is (4, 3) by default: only the pushed component changes
	assert p.pad_x == imgui.vec2(11, 3)
	assert p.pad_y == imgui.vec2(4, 9)
	assert p.w1 - p.w0 == 2 * (11 - 4)
	assert p.h1 - p.h0 == 2 * (9 - 3)
	assert imgui.Vec2.from_c(imgui.style().FramePadding) == imgui.vec2(4, 3)

	assert near4(p.button, imgui.Vec4{0, 1, 0, 1})
	assert p.opaque == 0xFF0000FF
	assert p.half == 0x800000FF // the style's global alpha is applied
	assert p.u32_1 == 0xFF0000FF
	assert p.u32_mul == 0x7F0000FF
	assert p.u32_a == 0x7F0000FF
}

fn test_style_color_name() {
	mut h := testing.Harness.new(window: false)
	defer {
		h.free()
	}
	assert imgui.style_color_name(.text) == 'Text'
	assert imgui.style_color_name(.window_bg) == 'WindowBg'
	assert imgui.style_color_name(.nav_cursor) == 'NavCursor'
	h.frame(fn (mut h testing.Harness) {
		assert imgui.style_color_name(.button_hovered) == 'ButtonHovered'
	})
}

fn test_style_new_save_restore_free() {
	mut def := imgui.Style.new()
	// the default style: dark colours, default sizes
	assert def.raw() != unsafe { nil }
	assert def.raw().Alpha == 1
	assert imgui.Vec2.from_c(def.raw().FramePadding) == imgui.vec2(4, 3)
	assert def.raw().Colors[int(imgui.Col.window_bg)].x < 0.1

	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	imgui.set_theme(.light)
	light_bg := imgui.style_color(.window_bg)
	assert light_bg.x > 0.8
	mut saved := imgui.Style.from_current()
	assert near4(imgui.Vec4.from_c(saved.raw().Colors[int(imgui.Col.window_bg)]), light_bg)

	// change the current style, then restore it
	imgui.set_theme(.dark)
	imgui.style().FrameRounding = 6
	h.frame(fn (mut h testing.Harness) {
		imgui.button('x')
	})
	assert imgui.style_color(.window_bg).x < 0.1
	saved.restore()
	assert near4(imgui.style_color(.window_bg), light_bg)
	assert imgui.style().FrameRounding == 0

	// save copies the current style into an existing Style
	imgui.style().FrameRounding = 4
	saved.save()
	assert saved.raw().FrameRounding == 4
	def.restore()
	assert imgui.style().FrameRounding == 0
	assert imgui.style_color(.window_bg).x < 0.1
	h.frame(fn (mut h testing.Harness) {
		imgui.button('x')
	})

	saved.free()
	saved.free()
	def.free()
}

struct EditorProbe {
mut:
	save_id   u32
	revert_id u32
	y_before  f32
	y_after   f32
}

fn test_show_style_editor_save_and_revert_ref() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut r := imgui.Style.new()
	defer {
		r.free()
	}
	mut p := &EditorProbe{}
	ui := fn [mut p, r] (mut h testing.Harness) {
		p.save_id = C.igGetID_Str(c'Save Ref')
		p.revert_id = C.igGetID_Str(c'Revert Ref')
		p.y_before = C.igGetCursorPosY()
		imgui.show_style_editor(ref: r.raw())
		p.y_after = C.igGetCursorPosY()
	}
	h.frame(ui)
	assert p.y_after - p.y_before > 200

	// 'Save Ref' copies the current style into the reference
	imgui.style().FrameRounding = 5
	save := hover_find(mut h, p.save_id, ui, imgui.vec2(20, 0), imgui.vec2(20, 590), 4) or {
		panic('no Save Ref button')
	}
	h.click(save, ui)
	assert r.raw().FrameRounding == 5

	// 'Revert Ref' copies the reference into the current style
	imgui.style().FrameRounding = 9
	revert := hover_find(mut h, p.revert_id, ui, imgui.vec2(save.x, save.y), imgui.vec2(400,
		save.y), 4) or { panic('no Revert Ref button') }
	h.click(revert, ui)
	assert imgui.style().FrameRounding == 5

	// without a reference style the editor keeps its own
	h.frame(fn (mut h testing.Harness) {
		imgui.show_style_editor()
	})
}

struct Selector {
mut:
	changed int
}

fn test_show_style_selector_applies_theme() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	assert imgui.style_color(.window_bg).x < 0.1
	mut s := &Selector{}
	ui := fn [mut s] (mut h testing.Harness) {
		if imgui.show_style_selector('Theme') {
			s.changed++
		}
		h.record('theme')
	}
	h.frame(ui)
	r := h.item('theme')
	h.click(imgui.vec2(r.min.x + 20, r.center().y), ui)
	// the popup lists Dark, Light, Classic below the combo
	line := f32(13 + 4)
	h.click(imgui.vec2(r.min.x + 20, r.max.y + 8 + line + line / 2 - 2), ui)
	assert s.changed > 0
	assert imgui.style_color(.window_bg).x > 0.8
}

// ---- tool_window.v

struct ToolProbe {
mut:
	open bool = true
}

fn check_tool_window(title string, plain fn (), closable fn (open &bool)) {
	// wide enough for the demo window, which opens at x = 650 with a width of 550
	mut h := testing.Harness.new(display_size: imgui.vec2(1400, 900))
	defer {
		h.free()
	}
	h.run(3, fn [plain] (mut h testing.Harness) {
		plain()
	})
	mut w := C.igFindWindowByName(&char(title.str))
	assert w != unsafe { nil }, title
	assert w.Active && !w.HasCloseButton, title

	mut p := &ToolProbe{}
	ui := fn [mut p, closable] (mut h testing.Harness) {
		if p.open {
			closable(&p.open)
		}
	}
	h.run(3, ui)
	w = C.igFindWindowByName(&char(title.str))
	assert w.Active && w.HasCloseButton, title
	// the close button is at the right end of the title bar
	pos := imgui.Vec2.from_c(w.Pos)
	size := imgui.Vec2.from_c(w.Size)
	y := pos.y + 9
	mut x := pos.x + size.x - 2
	for x > pos.x + size.x - 60 {
		h.mouse_move(imgui.vec2(x, y))
		h.frame(ui)
		if C.igGetHoveredID() != 0 {
			break
		}
		x -= 3
	}
	assert C.igGetHoveredID() != 0, title
	h.click(imgui.vec2(x, y), ui)
	assert !p.open, title
	h.frame(ui)
	assert !C.igFindWindowByName(&char(title.str)).Active, title
}

fn test_show_demo_window() {
	check_tool_window('Dear ImGui Demo', fn () {
		imgui.show_demo_window()
	}, fn (open &bool) {
		imgui.show_demo_window_closable(open)
	})
}

fn test_show_metrics_window() {
	check_tool_window('Dear ImGui Metrics/Debugger', fn () {
		imgui.show_metrics_window()
	}, fn (open &bool) {
		imgui.show_metrics_window_closable(open)
	})
}

fn test_show_about_window() {
	check_tool_window('About Dear ImGui', fn () {
		imgui.show_about_window()
	}, fn (open &bool) {
		imgui.show_about_window_closable(open)
	})
}

fn test_show_debug_log_window() {
	check_tool_window('Dear ImGui Debug Log', fn () {
		imgui.show_debug_log_window()
	}, fn (open &bool) {
		imgui.show_debug_log_window_closable(open)
	})
}

fn test_show_id_stack_tool_window() {
	check_tool_window('Dear ImGui ID Stack Tool', fn () {
		imgui.show_id_stack_tool_window()
	}, fn (open &bool) {
		imgui.show_id_stack_tool_window_closable(open)
	})
}

struct Guide {
mut:
	before f32
	after  f32
}

fn test_show_user_guide() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut g := &Guide{}
	h.frame(fn [mut g] (mut h testing.Harness) {
		g.before = C.igGetCursorPosY()
		imgui.show_user_guide()
		g.after = C.igGetCursorPosY()
	})
	// several lines of bullet text
	assert g.after - g.before > 5 * 13
}

struct BorderProbe {
mut:
	vertices map[string]int
}

// test_color_button_no_border counts the vertices a colour button adds to the window's
// draw list: ColorEditFlags.no_border drops the outline (a stroked rectangle).
fn test_color_button_no_border() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &BorderProbe{}
	h.frame(fn [mut p] (mut h testing.Harness) {
		dl := imgui.window_draw_list()
		for name, flags in {
			'border':    imgui.ColorEditFlags.no_tooltip
			'no_border': imgui.ColorEditFlags.no_tooltip | .no_border
		} {
			n := int(dl.VtxBuffer.Size)
			imgui.color_button('##${name}', imgui.rgba(255, 0, 0, 255), flags: flags)
			p.vertices[name] = int(dl.VtxBuffer.Size) - n
		}
	})
	assert p.vertices['no_border'] > 0
	assert p.vertices['border'] > p.vertices['no_border']
}
