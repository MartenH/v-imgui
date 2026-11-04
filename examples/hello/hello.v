// hello: the smallest v-imgui app. Run with `v run examples/hello`;
// VIMGUI_MAX_FRAMES=N makes it exit after N frames.
module main

import imgui

fn main() {
	mut app := imgui.App.new(title: 'Hello, v-imgui', width: 480, height: 240) or {
		eprintln('hello: ${err}')
		exit(1)
	}
	mut clicks := 0
	app.run(fn [mut clicks] (mut app imgui.App) {
		imgui.set_next_window_fullscreen()
		if imgui.begin('hello', flags: imgui.fullscreen_window_flags) {
			imgui.text('Hello from V and Dear ImGui ${imgui.version()}!')
			if imgui.button('Click me') {
				clicks++
			}
			imgui.same_line()
			imgui.text('clicked ${clicks} times (100% safe: no format strings)')
			if imgui.button('Quit') {
				app.close()
			}
		}
		imgui.end()
	})
	println('hello: rendered ${app.frames} frames, ${clicks} clicks')
}
