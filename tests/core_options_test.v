// Tests of the options that the core wrappers gained when the groups were merged:
// input_int/input_float steps, formats and flags, color_edit4 and invisible_button
// flags, is_popup_open flags, contexts that share a font atlas, and the checks of
// add_font_file and add_default_font that stop Dear ImGui from aborting.
module main

import os
import imgui
import imgui.testing

const fonts_dir = os.join_path(os.dir(os.dir(@FILE)), 'build', 'cimgui', 'imgui', 'misc',
	'fonts')

const panic_case_env = 'VIMGUI_CORE_PANIC_CASE'

// A copy of this test binary started with VIMGUI_CORE_PANIC_CASE set commits that misuse
// before any test runs (see test_add_default_font_panics_on_a_locked_atlas).
fn testsuite_begin() {
	if os.getenv(panic_case_env) == 'locked' {
		imgui.create_context()
		mut atlas := imgui.io().Fonts
		atlas.Locked = true
		imgui.add_default_font(13)
		println('no panic')
		exit(0)
	}
}

struct LogProbe {
mut:
	text string
}

// logged_frame runs one frame of `ui` with Dear ImGui's logging to a buffer (the
// internal LogToBuffer) and returns the text that was rendered.
fn logged_frame(mut h testing.Harness, ui testing.UiFn) string {
	mut log := &LogProbe{}
	h.frame(fn [ui, mut log] (mut h testing.Harness) {
		C.igLogToBuffer(-1)
		ui(mut h)
		ctx := C.igGetCurrentContext()
		log.text = unsafe { cstring_to_vstring(C.ImGuiTextBuffer_c_str(&ctx.LogBuffer)) }
		C.igLogFinish()
	})
	return log.text
}

struct Numbers {
mut:
	i  int
	ro int = 7
	f  f32
	fs f32
}

// plus_button is the position of the + button of a number field `w` pixels wide that
// was recorded as `r`: the last square of the frame.
fn plus_button(r testing.ItemRect, w f32) imgui.Vec2 {
	fh := imgui.frame_height()
	return imgui.vec2(r.min.x + w - fh / 2, r.center().y)
}

fn test_input_int_and_float_options() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut n := &Numbers{}
	ui := fn [mut n] (mut h testing.Harness) {
		imgui.set_next_item_width(200)
		imgui.input_int('##i', &n.i, step: 5, step_fast: 50)
		h.record('i')
		imgui.set_next_item_width(200)
		imgui.input_int('##ro', &n.ro, flags: .read_only)
		h.record('ro')
		imgui.set_next_item_width(200)
		imgui.input_float('##f', &n.f, step: 0.5, format: '%.2f')
		h.record('f')
		imgui.set_next_item_width(200)
		imgui.input_float('##fs', &n.fs)
		h.record('fs')
	}
	h.frame(ui)
	// the + button steps by `step`, and by `step_fast` with Ctrl held
	h.click(plus_button(h.item('i'), 200), ui)
	assert n.i == 5
	h.key_down(.mod_ctrl)
	h.click(plus_button(h.item('i'), 200), ui)
	h.key_up(.mod_ctrl)
	assert n.i == 55
	h.click(plus_button(h.item('f'), 200), ui)
	assert n.f == 0.5
	// without a step there are no buttons: the field is 200 pixels wide
	h.click(plus_button(h.item('fs'), 200), ui)
	assert n.fs == 0
	// a read-only field ignores typing
	h.click_item('ro', ui)
	h.press(imgui.chord(.mod_ctrl, .a), ui)
	h.type_text('42', ui)
	h.press(imgui.chord(.enter), ui)
	assert n.ro == 7
	// the display format of the float
	n.f = 1.25
	h.press(imgui.chord(.escape), ui)
	text := logged_frame(mut h, ui)
	assert text.contains('1.25'), text
	assert text.contains('0.000'), text
}

struct ColorButtons {
mut:
	col     imgui.Vec4 = imgui.Vec4{1, 0, 0, 1}
	clicked map[string]int
}

fn test_color_edit4_and_invisible_button_flags() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut c := &ColorButtons{}
	ui := fn [mut c] (mut h testing.Harness) {
		imgui.color_edit4('##full', &c.col)
		h.record('full')
		imgui.color_edit4('##square', &c.col, flags: .no_inputs)
		h.record('square')
		if imgui.invisible_button('left', imgui.vec2(40, 20)) {
			c.clicked['left']++
		}
		h.record('left')
		if imgui.invisible_button('right', imgui.vec2(40, 20), flags: .mouse_button_right) {
			c.clicked['right']++
		}
		h.record('right')
	}
	h.frame(ui)
	// without inputs, only the colour square is left
	square := h.item('square').size()
	assert square.x < h.item('full').size().x / 2
	assert square.x == imgui.frame_height()
	h.click_item('left', ui)
	h.click_item('right', ui)
	assert c.clicked['left'] == 1
	assert c.clicked['right'] == 0
	h.click_item('right', ui, button: .right)
	assert c.clicked['right'] == 1
	assert c.col == imgui.Vec4{1, 0, 0, 1}
}

struct PopupProbe {
mut:
	same  bool
	other bool
	any   bool
}

fn test_is_popup_open_flags() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &PopupProbe{}
	h.run(3, fn [mut p] (mut h testing.Harness) {
		if imgui.frame_count() == 1 {
			imgui.open_popup('menu')
		}
		p.same = imgui.is_popup_open('menu')
		p.other = imgui.is_popup_open('other')
		p.any = imgui.is_popup_open('other', flags: .any_popup_id)
		if imgui.begin_popup('menu') {
			imgui.end_popup()
		}
	})
	assert p.same
	assert !p.other
	assert p.any
}

fn test_contexts_share_a_font_atlas() {
	prev := imgui.current_context()
	defer {
		imgui.set_current_context(prev)
	}
	mut a := imgui.FontAtlas.new()
	atlas := a.raw()
	font := atlas.add_font_default_vector() or { panic('no default font') }
	shared := a.share()
	assert shared == atlas
	c1 := imgui.create_context(shared_font_atlas: shared)
	imgui.set_current_context(c1)
	assert imgui.io().Fonts == atlas
	c2 := imgui.create_context(shared_font_atlas: shared)
	imgui.set_current_context(c2)
	assert imgui.io().Fonts == atlas
	assert unsafe { imgui.io().Fonts.Fonts.Data[0] } == font
	assert atlas.RefCount == 2
	// a context without the option has an atlas of its own
	c3 := imgui.create_context()
	imgui.set_current_context(c3)
	assert imgui.io().Fonts != atlas
	imgui.destroy_context(c3)
	// free() leaves a shared atlas to Dear ImGui, which deletes it with the last context
	a.free()
	assert a.raw() == atlas
	imgui.destroy_context(c1)
	assert atlas.RefCount == 1
	imgui.destroy_context(c2)
	a.free()
	assert a.raw() == atlas
}

fn test_add_font_file_refuses_what_dear_imgui_asserts_on() {
	prev := imgui.current_context()
	ctx := imgui.create_context()
	imgui.set_current_context(ctx)
	defer {
		imgui.destroy_context(ctx)
		imgui.set_current_context(prev)
	}
	path := os.join_path(fonts_dir, 'Cousine-Regular.ttf')
	mut atlas := imgui.io().Fonts
	assert atlas.Fonts.Size == 0
	// nothing to merge into
	if _ := imgui.add_font_file(path, merge: true) {
		assert false, 'merged into no font'
	}
	// glyph advances need a reference size
	if _ := imgui.add_font_file(path, size: 0, glyph_min_advance_x: 10) {
		assert false, 'advance without a size'
	}
	// a locked atlas
	atlas.Locked = true
	if _ := imgui.add_font_file(path) {
		assert false, 'added to a locked atlas'
	}
	atlas.Locked = false
	assert atlas.Fonts.Size == 0
	// an explicit size cannot merge into a font with an implicit reference size
	atlas.add_font_default_vector() or { panic('no default font') }
	if _ := imgui.add_font_file(path, merge: true, size: 20) {
		assert false, 'explicit size merged into an implicit one'
	}
	assert atlas.Fonts.Size == 1
	f := imgui.add_font_file(path, size: 20) or { panic('Cousine not added') }
	assert f.LegacySize == 20
	assert imgui.add_font_file(path, merge: true, size: 20) or { panic('not merged') } == f
	assert atlas.Fonts.Size == 2
}

fn test_add_default_font_panics_on_a_locked_atlas() {
	os.setenv(panic_case_env, 'locked', true)
	res := os.exec([os.executable()])
	os.unsetenv(panic_case_env)
	assert res.exit_code != 0, res.output
	assert res.output.contains('imgui: add_default_font: the font atlas is locked during a frame'), res.output
}
