// hello: the smallest v-imgui app. Run with `v run examples/hello`;
// VIMGUI_MAX_FRAMES=N makes it exit after N frames.
module main

import imgui

// State lives behind a reference: a closure's `[mut x]` captures a copy of `x`, so
// changes to a plain captured value would not be seen after app.run() returns.
struct State {
mut:
	clicks int
}

fn main() {
	mut app := imgui.App.new(title: 'Hello, v-imgui', width: 480, height: 240) or {
		eprintln('hello: ${err.msg()}')
		exit(1)
	}
	mut st := &State{}
	app.run(fn [mut st] (mut app imgui.App) {
		imgui.set_next_window_fullscreen()
		if imgui.begin('hello', flags: imgui.fullscreen_window_flags) {
			imgui.text('Hello from V and Dear ImGui ${imgui.version()}!')
			if imgui.button('Click me') {
				st.clicks++
			}
			imgui.same_line()
			imgui.text('clicked ${st.clicks} times (100% safe: no format strings)')
			if imgui.button('Quit') {
				app.close()
			}
		}
		imgui.end()
	})
	println('hello: rendered ${app.frames} frames, ${st.clicks} clicks')
}
