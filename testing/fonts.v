module testing

import imgui
import os

// System fonts are not everywhere either: a test that needs an installed font family
// finds it with system_font(), which skips the test the same way for every test.
//
// The environment:
//   VIMGUI_REQUIRE_FONTS=1      a test that needs a system font must run: where it would
//                               be skipped because the font is not installed, it fails
//                               instead. VIMGUI_REQUIRE_HOST_TEST=1 implies it. CI sets
//                               both, and installs the fonts.

// fonts_required reports whether VIMGUI_REQUIRE_FONTS=1 or VIMGUI_REQUIRE_HOST_TEST=1 is
// set.
pub fn fonts_required() bool {
	return os.getenv('VIMGUI_REQUIRE_FONTS') == '1' || host_test_required()
}

// system_font returns the file of the installed font family `family` (imgui.find_font)
// for the test `what`. When it is not installed it says on stderr that `what` is
// skipped and returns none; with fonts_required() it panics instead (the test fails).
pub fn system_font(family string, what string) ?string {
	path := imgui.find_font(family)
	if path != '' {
		return path
	}
	if fonts_required() {
		panic('VIMGUI_REQUIRE_FONTS=1 but no `${family}` font is installed (fontconfig: fc-match); ${what} cannot run')
	}
	eprintln('no `${family}` font installed; skipping ${what}')
	return none
}
