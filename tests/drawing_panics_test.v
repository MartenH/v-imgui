// The argument checks of the drawing group that panic. V cannot recover from a panic, so
// each case runs in a copy of this test binary (VIMGUI_DRAWING_PANIC_CASE).
module main

import os
import imgui

const panic_case_env = 'VIMGUI_DRAWING_PANIC_CASE'

fn testsuite_begin() {
	if os.getenv(panic_case_env) == 'nil_shared_data' {
		imgui.DrawList.new(unsafe { nil })
		println('no panic')
		exit(0)
	}
}

// test_draw_list_new_panics_without_shared_data: every drawing method reads the shared
// data, so DrawList.new refuses nil instead of handing Dear ImGui a list that crashes.
fn test_draw_list_new_panics_without_shared_data() {
	os.setenv(panic_case_env, 'nil_shared_data', true)
	res := os.exec([os.executable()])
	os.unsetenv(panic_case_env)
	assert res.exit_code != 0, res.output
	assert !res.output.contains('no panic'), res.output
	assert res.output.contains('imgui.DrawList.new: shared_data is nil'), res.output
}
