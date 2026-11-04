// The argument checks of group io_input that panic. V cannot recover from a panic, so
// each case runs in a copy of this test binary (VIMGUI_IO_INPUT_PANIC_CASE).
module main

import os
import imgui
import imgui.testing

const panic_case_env = 'VIMGUI_IO_INPUT_PANIC_CASE'

fn testsuite_begin() {
	case := os.getenv(panic_case_env)
	if case == '' {
		return
	}
	edit_with_callback(case)
	println('no panic')
	exit(0)
}

@[heap]
struct Edit {
mut:
	buf  imgui.TextBuffer
	case string
	done bool
}

// edit_once is the callback: it edits the text once, as Edit.case says.
fn edit_once(mut data C.ImGuiInputTextCallbackData) i32 {
	mut e := unsafe { &Edit(data.UserData) }
	if e.done {
		return 0
	}
	e.done = true
	n := int(data.BufTextLen)
	match e.case {
		'insert_before' { data.insert_chars(-2, 'ZZ') }
		'insert_after' { data.insert_chars(n + 1, 'ZZ') }
		'delete_before' { data.delete_chars(-1, 2) }
		'delete_negative' { data.delete_chars(1, -1) }
		'delete_past_end' { data.delete_chars(2, n - 1) }
		'ok' {
			// the bounds themselves are allowed
			data.insert_chars(0, '<')
			data.insert_chars(int(data.BufTextLen), '>')
			data.delete_chars(1, 1)
			data.delete_chars(int(data.BufTextLen) - 1, 1)
			data.delete_chars(int(data.BufTextLen), 0)
		}
		else {
			panic('unknown case ${e.case}')
		}
	}
	return 0
}

// edit_with_callback activates an input text holding 'hello' whose callback edits it
// as `case` says, once, and returns the text.
fn edit_with_callback(case string) string {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut e := &Edit{
		case: case
	}
	e.buf.set('hello')
	ui := fn [mut e] (mut h testing.Harness) {
		imgui.input_text('in', mut e.buf,
			flags:     .callback_always
			callback:  edit_once
			user_data: e
		)
		h.record('in')
	}
	h.frame(ui)
	h.click_item('in', ui)
	h.run(2, ui)
	assert e.done
	return e.buf.str()
}

fn panics(case string, msg string) {
	os.setenv(panic_case_env, case, true)
	res := os.exec([os.executable()])
	os.unsetenv(panic_case_env)
	assert res.exit_code != 0, '${case}: ${res.output}'
	assert !res.output.contains('no panic'), '${case}: ${res.output}'
	assert res.output.contains(msg), '${case}: ${res.output}'
}

// test_insert_and_delete_chars_check_positions: Dear ImGui does not check them and would
// write before or after the edit buffer.
fn test_insert_and_delete_chars_check_positions() {
	assert edit_with_callback('ok') == '<ello'
	panics('insert_before', 'imgui.InputTextCallbackData.insert_chars: position -2 is not in the text (0..5)')
	panics('insert_after', 'imgui.InputTextCallbackData.insert_chars: position 6 is not in the text (0..5)')
	panics('delete_before', 'imgui.InputTextCallbackData.delete_chars: 2 bytes at -1 are not in the text (0..5)')
	panics('delete_negative', 'imgui.InputTextCallbackData.delete_chars: -1 bytes at 1 are not in the text (0..5)')
	panics('delete_past_end', 'imgui.InputTextCallbackData.delete_chars: 4 bytes at 2 are not in the text (0..5)')
}
