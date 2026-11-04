// The argument checks of group trees_lists that panic. V cannot recover from a panic,
// so each case runs in a copy of this test binary (VIMGUI_TREES_LISTS_PANIC_CASE).
module main

import os
import imgui

const panic_case_env = 'VIMGUI_TREES_LISTS_PANIC_CASE'

fn testsuite_begin() {
	case := os.getenv(panic_case_env)
	if case == '' {
		return
	}
	mut b := imgui.GuiTextBuffer.new()
	b.append('hello')
	match case {
		'resize_negative' { b.resize(-1) }
		'resize_empty_negative' {
			b.clear()
			b.resize(-3)
		}
		'reserve_negative' { b.reserve(-5) }
		else { panic('unknown case ${case}') }
	}
	println('no panic')
	exit(0)
}

fn panics(case string, msg string) {
	os.setenv(panic_case_env, case, true)
	res := os.exec([os.executable()])
	os.unsetenv(panic_case_env)
	assert res.exit_code != 0, '${case}: ${res.output}'
	assert !res.output.contains('no panic'), '${case}: ${res.output}'
	assert res.output.contains(msg), '${case}: ${res.output}'
}

// test_text_buffer_sizes_are_checked: ImGuiTextBuffer::resize writes Buf.Data[size],
// before the buffer for a negative size.
fn test_text_buffer_sizes_are_checked() {
	mut b := imgui.GuiTextBuffer.new()
	defer {
		b.free()
	}
	b.append('hello')
	b.resize(0)
	assert b.size() == 0 && b.str() == ''
	b.reserve(0)
	b.resize(3)
	assert b.size() == 3
	panics('resize_negative', 'imgui.GuiTextBuffer.resize: bad size -1')
	panics('resize_empty_negative', 'imgui.GuiTextBuffer.resize: bad size -3')
	panics('reserve_negative', 'imgui.GuiTextBuffer.reserve: bad capacity -5')
}
