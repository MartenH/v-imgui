// Host test of multi-viewport (AppConfig.viewports): a Dear ImGui window placed outside
// the main window gets a GLFW window of its own, created by update_platform_windows()
// and drawn by render_platform_windows_default() in App.end_frame(), which then restores
// the main window's OpenGL context. Skipped like tests/host_test.v: only without a
// display or with VIMGUI_SKIP_HOST_TEST=1.
module main

import imgui
import imgui.testing
import os

struct HostViewportProbe {
mut:
	frames          int
	viewports_on    bool
	main_id         u32
	outside_vp      u32
	outside_created bool
	outside_handle  voidptr
	outside_name    string
	by_handle       u32
	main_by_handle  u32
	monitors        int
	viewports       int
	docked          bool
}

fn test_multi_viewport_platform_windows() {
	if testing.skip_host_test('the multi-viewport host test') {
		return
	}
	mut app := imgui.App.new(
		title:     'v-imgui multi-viewport test'
		width:     320
		height:    240
		vsync:     false
		hidden:    true
		docking:   true
		viewports: true
		ini_path:  ''
	) or {
		if testing.skip_on_no_display(err, 'the multi-viewport host test') {
			return
		}
		assert false, 'a display is available but the host failed: ${err.msg()}'
		return
	}
	io := imgui.io()
	if !io.ConfigFlags.has(.viewports_enable) || !io.BackendFlags.has(.platform_has_viewports) {
		// GLFW on Wayland cannot place windows; Dear ImGui then turns multi-viewport off.
		// On X11 (as under xvfb in CI) it has no such excuse.
		assert !testing.host_test_required() || os.getenv('WAYLAND_DISPLAY') != '', 'VIMGUI_REQUIRE_HOST_TEST=1 on X11 but multi-viewport is off'
		eprintln('the platform has no multi-viewport support; checking single-viewport frames only')
	}
	main_window := voidptr(app.window)
	mut p := &HostViewportProbe{}
	mut contexts_restored := true
	for app.begin_frame() {
		p.frames++
		main_vp := C.igGetMainViewport()
		p.main_id = main_vp.ID
		p.viewports_on = imgui.io().ConfigFlags.has(.viewports_enable)
		ds := imgui.dock_space_over_viewport(flags: .passthru_central_node)
		imgui.set_next_window_dock_id(ds, cond: .first_use_ever)
		if imgui.begin('docked') {
			imgui.text('in the dock space')
		}
		p.docked = imgui.is_window_docked()
		imgui.end()
		// To the right of the main window, on the desktop.
		imgui.set_next_window_pos(main_vp.pos() + imgui.vec2(main_vp.size().x + 40, 0),
			.always, imgui.vec2(0, 0))
		imgui.set_next_window_size(imgui.vec2(200, 120), .always)
		if imgui.begin('outside') {
			imgui.text('own platform window')
		}
		vp := imgui.window_viewport()
		p.outside_vp = vp.ID
		p.outside_created = vp.PlatformWindowCreated
		p.outside_handle = vp.PlatformHandle
		p.outside_name = vp.debug_name()
		imgui.end()
		if p.outside_handle != unsafe { nil } {
			if found := imgui.find_viewport_by_platform_handle(p.outside_handle) {
				p.by_handle = found.ID
			}
		}
		if found := imgui.find_viewport_by_platform_handle(main_window) {
			p.main_by_handle = found.ID
		}
		pio := imgui.platform_io()
		p.monitors = pio.monitors().len
		p.viewports = pio.viewports().len
		app.end_frame()
		// Rendering the platform windows switched OpenGL contexts; the host restores it.
		if voidptr(C.glfwGetCurrentContext()) != main_window {
			contexts_restored = false
		}
		if p.frames >= 8 {
			app.close()
		}
	}
	app.shutdown()
	assert p.frames == 8
	assert contexts_restored
	assert p.main_by_handle == p.main_id // the GLFW backend's handle is the GLFWwindow
	assert p.docked
	if p.viewports_on {
		assert p.monitors > 0
		assert p.viewports == 2
		assert p.outside_vp != p.main_id
		assert p.outside_created
		assert p.outside_name == 'outside'
		assert p.by_handle == p.outside_vp
	} else {
		assert p.outside_vp == p.main_id
	}
}
