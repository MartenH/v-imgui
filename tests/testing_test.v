// Tests of the imgui.testing harness itself: its input reaches Dear ImGui and its
// layout checks report what they should.
module main

import imgui
import imgui.testing
import os

struct Events {
mut:
	double_clicks int
	shortcuts     int
	plain_s       int
	scroll        f32
	dragged       f32
	frames        int
}

fn test_double_click_chord_wheel_and_drag() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut e := &Events{}
	ui := fn [mut e] (mut h testing.Harness) {
		e.frames++
		if imgui.is_mouse_double_clicked(.left) {
			e.double_clicks++
		}
		if imgui.shortcut(imgui.chord(.mod_ctrl, .s)) {
			e.shortcuts++
		}
		if imgui.shortcut(imgui.chord(.s)) {
			e.plain_s++
		}
		if imgui.begin_child('scroll', size: imgui.vec2(200, 100)) {
			for i in 0 .. 50 {
				imgui.text('line ${i}')
			}
			e.scroll = imgui.scroll_y()
		}
		imgui.end_child()
		h.record('scroll')
		imgui.drag_float('drag', &e.dragged, max: 1000)
		h.record('drag')
	}
	h.frame(ui)
	assert e.frames == 1
	h.double_click(imgui.vec2(400, 400), ui)
	assert e.double_clicks == 1
	h.press(imgui.chord(.mod_ctrl, .s), ui)
	assert e.shortcuts == 1
	assert e.plain_s == 0
	h.press(imgui.chord(.s), ui)
	assert e.shortcuts == 1
	assert e.plain_s == 1
	h.wheel(h.item('scroll').center(), imgui.vec2(0, -3), ui)
	h.frame(ui)
	assert e.scroll > 0
	d := h.item('drag')
	h.drag(d.center(), d.center() + imgui.vec2(50, 0), ui)
	assert e.dragged > 10
	h.run(4, ui)
	assert e.frames == 1 + 5 + 2 + 2 + 2 + 8 + 4
}

fn test_overlap_and_clipping_are_detected() {
	mut h := testing.Harness.new(window_size: imgui.vec2(300, 200))
	defer {
		h.free()
	}
	h.frame(fn (mut h testing.Harness) {
		imgui.button('a', size: imgui.vec2(100, 30))
		h.record('a')
		imgui.same_line()
		imgui.button('b', size: imgui.vec2(100, 30))
		h.record('b')
		// drawn over a
		imgui.set_cursor_pos(imgui.vec2(50, 10))
		imgui.button('c', size: imgui.vec2(100, 30))
		h.record('c')
		// partly right of the 300 px window
		imgui.set_cursor_pos(imgui.vec2(250, 100))
		imgui.button('d', size: imgui.vec2(100, 30))
		h.record('d')
	})
	assert h.item_names() == ['a', 'b', 'c', 'd']
	assert h.overlaps('a', 'b') == []
	assert h.overlaps() == ['a/c', 'b/c']
	assert h.clipped() == ['d']
	a := h.item('a')
	assert a.id != 0
	assert a.contains(a.center())
	assert !a.contains(a.max)
	assert h.has_item('d')
	h.forget()
	assert !h.has_item('d')
}

fn test_without_the_test_window() {
	mut h := testing.Harness.new(window: false, display_size: imgui.vec2(640, 480))
	defer {
		h.free()
	}
	mut e := &Events{}
	h.run(2, fn [mut e] (mut h testing.Harness) {
		imgui.set_next_window_pos(imgui.vec2(10, 20), cond: .always)
		if imgui.begin('own') {
			e.frames++
			e.scroll = imgui.window_pos().y
		}
		imgui.end()
	})
	assert e.frames == 2
	assert e.scroll == 20
	assert imgui.io().DisplaySize.x == 640
}

// The host-test skip decisions without a panic (VIMGUI_REQUIRE_HOST_TEST unset); with it
// set, a missing display panics, which CI relies on (see .github/workflows/ci.yml).
fn test_host_test_skip_decisions() {
	saved := ['VIMGUI_SKIP_HOST_TEST', 'VIMGUI_REQUIRE_HOST_TEST', 'DISPLAY', 'WAYLAND_DISPLAY'].map(fn (k string) []string {
		return [k, os.getenv(k)]
	})
	defer {
		for kv in saved {
			os.setenv(kv[0], kv[1], true)
		}
	}
	os.setenv('VIMGUI_REQUIRE_HOST_TEST', '', true)
	assert !testing.host_test_required()
	os.setenv('VIMGUI_SKIP_HOST_TEST', '1', true)
	os.setenv('DISPLAY', ':99', true)
	assert testing.skip_host_test('a test')
	os.setenv('VIMGUI_SKIP_HOST_TEST', '', true)
	assert !testing.skip_host_test('a test')
	os.setenv('DISPLAY', '', true)
	os.setenv('WAYLAND_DISPLAY', '', true)
	$if windows || macos {
		// there is always a display (imgui.display_available)
		assert !testing.skip_host_test('a test')
	} $else {
		assert testing.skip_host_test('a test')
	}
	assert testing.skip_on_no_display(imgui.NoDisplayError{}, 'a test')
	assert !testing.skip_on_no_display(error('no OpenGL 3 context'), 'a test')
	os.setenv('VIMGUI_REQUIRE_HOST_TEST', '1', true)
	assert testing.host_test_required()
	// any other error is never a reason to skip
	assert !testing.skip_on_no_display(error('no OpenGL 3 context'), 'a test')
}

const font_case_env = 'VIMGUI_TESTING_FONT_CASE'

fn testsuite_begin() {
	if os.getenv(font_case_env) == 'missing' {
		// a copy of this binary (test_system_font_skip_decisions) with the font required
		testing.system_font('no such font family 7c1e', 'a test') or {}
		println('no panic')
		exit(0)
	}
}

// The system-font skip decisions: a missing font skips (none) unless fonts are required
// (VIMGUI_REQUIRE_FONTS=1 or VIMGUI_REQUIRE_HOST_TEST=1, as in CI), where it panics.
fn test_system_font_skip_decisions() {
	saved := ['VIMGUI_REQUIRE_FONTS', 'VIMGUI_REQUIRE_HOST_TEST'].map(fn (k string) []string {
		return [k, os.getenv(k)]
	})
	defer {
		for kv in saved {
			os.setenv(kv[0], kv[1], true)
		}
	}
	os.setenv('VIMGUI_REQUIRE_FONTS', '', true)
	os.setenv('VIMGUI_REQUIRE_HOST_TEST', '', true)
	assert !testing.fonts_required()
	assert testing.system_font('no such font family 7c1e', 'a test') == none
	// a path is a family that find_font accepts as it is
	roboto := os.join_path(os.dir(os.dir(@FILE)), 'build', 'cimgui', 'imgui', 'misc', 'fonts',
		'Roboto-Medium.ttf')
	assert testing.system_font(roboto, 'a test') or { '' } == roboto
	for env in ['VIMGUI_REQUIRE_FONTS', 'VIMGUI_REQUIRE_HOST_TEST'] {
		os.setenv(env, '1', true)
		assert testing.fonts_required()
		os.setenv(font_case_env, 'missing', true)
		res := os.exec([os.executable()])
		os.unsetenv(font_case_env)
		os.setenv(env, '', true)
		assert res.exit_code != 0 && !res.output.contains('no panic'), res.output
		assert res.output.contains('VIMGUI_REQUIRE_FONTS=1 but no `no such font family 7c1e` font is installed'), res.output
	}
}

// Dear ImGui's macOS input behaviour (Cmd for Ctrl, ...) is off in a harness unless asked
// for, on every platform, so that injected input means the same everywhere.
fn test_macos_behaviors_option() {
	mut h := testing.Harness.new()
	assert !imgui.io().ConfigMacOSXBehaviors
	h.free()
	mut m := testing.Harness.new(macos_behaviors: true)
	assert imgui.io().ConfigMacOSXBehaviors
	m.free()
}
