// Host smoke test: opens a real GLFW window with OpenGL 3, renders frames and exits.
// Skipped only when there is no display (no DISPLAY / WAYLAND_DISPLAY, or GLFW cannot
// connect to it) or VIMGUI_SKIP_HOST_TEST=1; with VIMGUI_REQUIRE_HOST_TEST=1 (CI) a
// missing display fails instead (see imgui.testing.skip_host_test). With a display,
// failing to create the window, the OpenGL context or the backends fails the test.
module main

import imgui
import imgui.testing
import os
import time

struct WakeState {
mut:
	stop bool
}

fn waker(shared st WakeState) {
	for {
		time.sleep(20 * time.millisecond)
		stop := rlock st {
			st.stop
		}
		if stop {
			return
		}
		imgui.wake()
	}
}

struct Seen {
mut:
	demo_open bool = true
	frames    int
	clicked   bool
	text      imgui.TextBuffer
}

fn test_window_renders_frames_and_wakes_from_other_threads() {
	if testing.skip_host_test('the host smoke test') {
		return
	}
	mut app := imgui.App.new(
		title:         'v-imgui host test'
		width:         640
		height:        480
		vsync:         false
		merge_fonts:   ['DejaVu Sans Mono']
		// A long idle timeout and no settle frames: frames only come quickly when the
		// worker thread's wake() works.
		idle_timeout:  30
		settle_frames: 0
	) or {
		if testing.skip_on_no_display(err, 'the host smoke test') {
			return
		}
		assert false, 'a display is available but the host failed: ${err.msg()}'
		return
	}
	assert app.font != unsafe { nil }
	assert app.mono_font != unsafe { nil }
	assert app.scale > 0
	// The configured size is scaled once (not again by GLFW_SCALE_TO_MONITOR).
	w, h := app.window_size()
	assert w == int(640 * app.scale) && h == int(480 * app.scale), 'window ${w}x${h} at scale ${app.scale}'
	// The waker keeps calling wake() through app.run()'s shutdown and after it: wake()
	// must be safe against glfwTerminate and a no-op afterwards.
	shared st := WakeState{}
	worker := spawn waker(shared st)
	mut seen := &Seen{
		text: imgui.TextBuffer.new('edit me')
	}
	t0 := time.now()
	app.run(fn [mut seen] (mut app imgui.App) {
		seen.frames++
		imgui.set_next_window_size(imgui.vec2(300, 200), cond: .first_use_ever)
		if imgui.begin('smoke') {
			imgui.text('frame ${seen.frames}')
			imgui.push_font(app.mono_font, 0)
			imgui.text('monospace ✓ → ÅÄÖ')
			imgui.pop_font()
			imgui.input_text('text', mut seen.text)
			if imgui.button('ok') {
				seen.clicked = true
			}
		}
		imgui.end()
		imgui.show_demo_window_closable(&seen.demo_open)
		if seen.frames >= 10 {
			app.close()
		}
	})
	elapsed := time.since(t0)
	time.sleep(50 * time.millisecond)
	imgui.wake()
	lock st {
		st.stop = true
	}
	worker.wait()
	assert seen.frames == 10
	assert app.frames == 10
	// Without wake() this would take 10 x 30 s.
	assert elapsed < 10 * time.second, 'frames took ${elapsed}'
}

fn test_custom_frame_loop() {
	if testing.skip_host_test('the custom loop test') {
		return
	}
	mut app := imgui.App.new(
		title:      'v-imgui custom loop'
		width:      320
		height:     240
		hidden:     true
		max_frames: 3
	) or {
		if testing.skip_on_no_display(err, 'the custom loop test') {
			return
		}
		assert false, 'a display is available but the host failed: ${err.msg()}'
		return
	}
	mut frames := 0
	for app.begin_frame() {
		if imgui.begin('loop') {
			imgui.text('frame ${frames}')
		}
		imgui.end()
		app.end_frame()
		frames++
	}
	app.shutdown()
	assert frames == 3
	assert app.frames == 3
}

fn test_screenshot_saves_the_last_frame() {
	if testing.skip_host_test('the screenshot test') {
		return
	}
	path := os.join_path(os.temp_dir(), 'vimgui_screenshot_${os.getpid()}.ppm')
	defer {
		os.rm(path) or {}
	}
	mut app := imgui.App.new(
		title:      'v-imgui screenshot'
		width:      320
		height:     240
		hidden:     true
		max_frames: 3
		screenshot: path
	) or {
		if testing.skip_on_no_display(err, 'the screenshot test') {
			return
		}
		assert false, 'a display is available but the host failed: ${err.msg()}'
		return
	}
	for app.begin_frame() {
		if imgui.begin('shot') {
			imgui.text('saved on the last frame')
		}
		imgui.end()
		app.end_frame()
	}
	app.shutdown()
	data := os.read_bytes(path) or { panic('no screenshot: ${err}') }
	lines := data[..32].bytestr().split_n('\n', 4)
	assert lines[0] == 'P6' && lines[2] == '255'
	fw, fh := lines[1].all_before(' ').int(), lines[1].all_after(' ').int()
	assert fw > 0 && fh > 0
	header := 'P6\n${fw} ${fh}\n255\n'
	assert data.len == header.len + fw * fh * 3
	// not all one colour: the window and its text were drawn
	pixels := data[header.len..]
	assert pixels.any(it != pixels[0])
}
