// Host smoke test: opens a real GLFW window with OpenGL 3, renders frames and exits.
// Skipped when there is no display (no DISPLAY / WAYLAND_DISPLAY).
module main

import imgui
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
	if !imgui.display_available() {
		eprintln('no display; skipping the host smoke test')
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
		eprintln('cannot open a window (${err}); skipping')
		return
	}
	assert app.font != unsafe { nil }
	assert app.mono_font != unsafe { nil }
	assert app.scale > 0
	shared st := WakeState{}
	worker := spawn waker(shared st)
	mut seen := &Seen{
		text: imgui.TextBuffer.new('edit me')
	}
	t0 := time.now()
	app.run(fn [mut seen] (mut app imgui.App) {
		seen.frames++
		imgui.set_next_window_size(imgui.vec2(300, 200), .first_use_ever)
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
		imgui.show_demo_window(&seen.demo_open)
		if seen.frames >= 10 {
			app.close()
		}
	})
	elapsed := time.since(t0)
	lock st {
		st.stop = true
	}
	worker.wait()
	assert seen.frames == 10
	assert app.frames == 10
	// Without wake() this would take 10 x 30 s.
	assert elapsed < 10 * time.second, 'frames took ${elapsed}'
}
