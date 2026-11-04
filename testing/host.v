module testing

import imgui
import os

// Tests that open a real window (imgui.App) cannot run everywhere: these helpers decide
// when such a test is skipped, the same way for every test.
//
// The environment:
//   VIMGUI_SKIP_HOST_TEST=1     skip every host test.
//   VIMGUI_REQUIRE_HOST_TEST=1  a host test must run: where it would be skipped for
//                               want of a display, it fails instead. CI sets it, so the
//                               host tests cannot pass there without having run.

// host_test_required reports whether VIMGUI_REQUIRE_HOST_TEST=1 is set.
pub fn host_test_required() bool {
	return os.getenv('VIMGUI_REQUIRE_HOST_TEST') == '1'
}

// skip_host_test reports whether the host test `what` is to be skipped, and says why on
// stderr: with VIMGUI_SKIP_HOST_TEST=1, or when no display is configured. With
// VIMGUI_REQUIRE_HOST_TEST=1 a missing display panics instead (the test fails).
pub fn skip_host_test(what string) bool {
	if os.getenv('VIMGUI_SKIP_HOST_TEST') == '1' {
		eprintln('VIMGUI_SKIP_HOST_TEST=1; skipping ${what}')
		return true
	}
	if !imgui.display_available() {
		if host_test_required() {
			panic('VIMGUI_REQUIRE_HOST_TEST=1 but there is no display (DISPLAY and WAYLAND_DISPLAY are empty); ${what} cannot run')
		}
		eprintln('no display; skipping ${what}')
		return true
	}
	return false
}

// skip_on_no_display is for the error of imgui.App.new: it reports whether the host test
// `what` is to be skipped because GLFW cannot connect to the display
// (imgui.NoDisplayError), and says so on stderr. Any other error is a failure of the
// host, never a reason to skip: it returns false. With VIMGUI_REQUIRE_HOST_TEST=1 a
// NoDisplayError panics instead (the test fails).
pub fn skip_on_no_display(err IError, what string) bool {
	if err is imgui.NoDisplayError {
		if host_test_required() {
			panic('VIMGUI_REQUIRE_HOST_TEST=1 but ${err.msg()}; ${what} cannot run')
		}
		eprintln('${err.msg()}; skipping ${what}')
		return true
	}
	return false
}
