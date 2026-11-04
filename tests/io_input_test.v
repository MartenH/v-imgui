// Tests of group io_input: ImGuiIO input events, keyboard and mouse queries, the mouse
// cursor, input text callbacks, ListClipper extras, ini settings, logging, debug
// tools, contexts and the allocator. Every wrapper is called inside a headless frame.
module main

import os
import math
import imgui
import imgui.testing

// Probe collects what the ui functions saw, by name.
@[heap]
struct Probe {
mut:
	b   map[string]bool
	n   map[string]int
	v   map[string]imgui.Vec2
	s   map[string]string
	log []string
}

fn ctx() &C.ImGuiContext {
	return imgui.current_context()
}

fn near(a f32, b f32) bool {
	return math.abs(a - b) < 0.01
}

fn tmp_path(name string) string {
	dir := os.join_path(os.temp_dir(), 'v-imgui-io-input-${os.getpid()}')
	os.mkdir_all(dir) or { panic(err) }
	return os.join_path(dir, name)
}

// ---- contexts, allocator, once per frame

fn test_current_context() {
	mut h1 := testing.Harness.new()
	c1 := imgui.current_context()
	assert c1 != unsafe { nil }
	mut h2 := testing.Harness.new()
	c2 := imgui.current_context()
	assert c2 != c1
	mut p := &Probe{}
	h1.frame(fn [mut p] (mut h testing.Harness) {
		p.b['same'] = imgui.current_context() != unsafe { nil }
		// switching inside a frame and back is allowed
		cur := imgui.current_context()
		imgui.set_current_context(cur)
	})
	assert p.b['same']
	// frame() made h1 current
	assert imgui.current_context() == c1
	imgui.set_current_context(c2)
	assert imgui.current_context() == c2
	h2.free()
	h1.free()
}

struct AllocCount {
mut:
	allocs int
	frees  int
}

fn counting_alloc(sz uint, user_data voidptr) voidptr {
	mut c := unsafe { &AllocCount(user_data) }
	c.allocs++
	return unsafe { C.malloc(int(sz)) }
}

fn counting_free(ptr voidptr, user_data voidptr) {
	if ptr != unsafe { nil } {
		mut c := unsafe { &AllocCount(user_data) }
		c.frees++
	}
	unsafe { C.free(ptr) }
}

fn test_allocator_functions_and_mem_alloc() {
	old_alloc, old_free, old_user_data := imgui.allocator_functions()
	assert voidptr(old_alloc) != unsafe { nil }
	assert voidptr(old_free) != unsafe { nil }
	mut count := &AllocCount{}
	imgui.set_allocator_functions(counting_alloc, counting_free, user_data: count)
	a, f, ud := imgui.allocator_functions()
	assert voidptr(a) == voidptr(counting_alloc)
	assert voidptr(f) == voidptr(counting_free)
	assert ud == voidptr(count)
	mut h := testing.Harness.new()
	mut p := &Probe{}
	h.frame(fn [mut p] (mut h testing.Harness) {
		mem := imgui.mem_alloc(64)
		unsafe { vmemset(mem, 7, 64) }
		p.b['alloc'] = mem != unsafe { nil } && unsafe { (&u8(mem))[63] } == 7
		imgui.mem_free(mem)
		imgui.button('x')
	})
	assert p.b['alloc']
	h.free()
	// the context allocated through it, and freed everything again
	assert count.allocs > 10
	assert count.frees == count.allocs
	imgui.set_allocator_functions(old_alloc, old_free, user_data: old_user_data)
	restored, _, _ := imgui.allocator_functions()
	assert voidptr(restored) == voidptr(old_alloc)
}

fn test_once_upon_a_frame() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Probe{}
	mut once := &imgui.OnceUponAFrame{}
	ui := fn [mut p, mut once] (mut h testing.Harness) {
		for _ in 0 .. 3 {
			if once.first() {
				p.n['once']++
			}
		}
	}
	h.run(4, ui)
	assert p.n['once'] == 4
}

// ---- ImGuiIO events

fn test_io_mouse_events() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Probe{}
	ui := fn [mut p] (mut h testing.Harness) {
		p.v['pos'] = imgui.mouse_pos()
		p.b['down'] = imgui.is_mouse_down(.left)
		p.b['right_down'] = imgui.is_mouse_down(.right)
		p.b['any'] = imgui.is_any_mouse_down()
		p.b['released'] = imgui.is_mouse_released(.left)
		p.n['wheel'] = int(imgui.io().MouseWheel * 100)
		p.n['source'] = int(imgui.io().MouseSource)
		p.b['valid'] = imgui.is_mouse_pos_valid()
	}
	mut io := imgui.io()
	io.add_mouse_pos_event(100, 50)
	h.frame(ui)
	assert p.v['pos'] == imgui.vec2(100, 50)
	assert p.b['valid']
	assert !p.b['any']
	io.add_mouse_button_event(.left, true)
	h.frame(ui)
	assert p.b['down'] && p.b['any'] && !p.b['right_down']
	io.add_mouse_button_event(.left, false)
	h.frame(ui)
	assert !p.b['down'] && p.b['released'] && !p.b['any']
	io.add_mouse_wheel_event(0, 1.5)
	h.frame(ui)
	assert p.n['wheel'] == 150
	h.frame(ui)
	assert p.n['wheel'] == 0
	// the source applies to the mouse events queued after it
	io.add_mouse_source_event(.pen)
	io.add_mouse_pos_event(110, 60)
	h.frame(ui)
	assert p.n['source'] == int(imgui.MouseSource.pen)
	io.add_mouse_source_event(.mouse)
	io.add_mouse_pos_event(100, 50)
	h.frame(ui)
	assert p.n['source'] == int(imgui.MouseSource.mouse)
	// "no mouse"
	io.add_mouse_pos_event(-math.max_f32, -math.max_f32)
	h.frame(ui)
	assert !p.b['valid']
}

fn test_io_mouse_viewport_and_focus_events() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut io := imgui.io()
	io.BackendFlags = io.BackendFlags | .has_mouse_hovered_viewport
	mut p := &Probe{}
	ui := fn [mut p] (mut h testing.Harness) {
		p.n['viewport'] = int(imgui.io().MouseHoveredViewport)
		p.b['a_down'] = imgui.is_key_down(.a)
		p.b['mouse_down'] = imgui.is_mouse_down(.left)
		p.b['focus_lost'] = imgui.io().AppFocusLost
	}
	main_id := C.igGetMainViewport().ID
	io.add_mouse_viewport_event(main_id)
	h.frame(ui)
	assert p.n['viewport'] == int(main_id)
	io.add_key_event(.a, true)
	io.add_mouse_button_event(.left, true)
	h.frame(ui)
	assert p.b['a_down'] && p.b['mouse_down']
	// losing the focus releases what is held
	io.add_focus_event(false)
	h.frame(ui)
	assert p.b['focus_lost']
	assert !p.b['a_down']
	io.add_focus_event(true)
	h.frame(ui)
	assert !p.b['focus_lost']
}

fn test_io_key_events() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Probe{}
	ui := fn [mut p] (mut h testing.Harness) {
		p.b['down'] = imgui.is_key_down(.a)
		p.b['released'] = imgui.is_key_released(.a)
		p.n['amount'] = imgui.key_pressed_amount(.a, 0.1, 0.05)
		p.n['analog'] = int(imgui.io().KeysData[int(imgui.Key.a) - int(imgui.Key.named_key_begin)].AnalogValue * 100)
		p.b['b_down'] = imgui.is_key_down(.b)
	}
	mut io := imgui.io()
	io.add_key_event(.a, true)
	h.frame(ui)
	assert p.b['down']
	assert p.n['amount'] == 1 // the press itself
	assert p.n['analog'] == 100
	h.frame(ui)
	assert p.n['amount'] == 0
	// held: repeats after 0.1 s, then every 0.05 s
	mut total := 0
	for _ in 0 .. 30 {
		h.frame(ui)
		total += p.n['amount']
	}
	assert total >= 6 && total <= 9
	// native data is accepted (and unused by Dear ImGui)
	h.frame(fn (mut h testing.Harness) {
		imgui.io().set_key_event_native_data(.a, 65, 30)
		imgui.io().set_key_event_native_data(.b, 66, 48, native_legacy_index: -1)
	})
	io.add_key_event(.a, false)
	h.frame(ui)
	assert !p.b['down'] && p.b['released']
	io.add_key_analog_event(.a, true, 0.25)
	h.frame(ui)
	assert p.b['down'] && p.n['analog'] == 25
	io.add_key_analog_event(.a, false, 0)
	h.frame(ui)
	assert !p.b['down'] && p.n['analog'] == 0
	// clear_input_keys releases without events
	io.add_key_event(.b, true)
	h.frame(ui)
	assert p.b['b_down']
	io.clear_input_keys()
	h.frame(ui)
	assert !p.b['b_down']
}

fn test_io_queue_control_and_mouse_clear() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Probe{}
	ui := fn [mut p] (mut h testing.Harness) {
		p.v['pos'] = imgui.mouse_pos()
		p.b['down'] = imgui.is_mouse_down(.left)
	}
	mut io := imgui.io()
	io.add_mouse_pos_event(10, 10)
	h.frame(ui)
	// not accepting: events are dropped
	io.set_app_accepting_events(false)
	io.add_mouse_pos_event(20, 20)
	h.frame(ui)
	assert p.v['pos'] == imgui.vec2(10, 10)
	io.set_app_accepting_events(true)
	// cleared queue
	io.add_mouse_pos_event(30, 30)
	io.clear_events_queue()
	h.frame(ui)
	assert p.v['pos'] == imgui.vec2(10, 10)
	io.add_mouse_pos_event(40, 40)
	h.frame(ui)
	assert p.v['pos'] == imgui.vec2(40, 40)
	io.add_mouse_button_event(.left, true)
	h.frame(ui)
	assert p.b['down']
	io.clear_input_mouse()
	h.frame(ui)
	assert !p.b['down']
}

fn test_io_input_characters() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut buf := &imgui.TextBuffer{}
	ui := fn [mut buf] (mut h testing.Harness) {
		imgui.input_text('field', mut buf)
		h.record('field')
	}
	h.frame(ui)
	h.click_item('field', ui)
	mut io := imgui.io()
	io.add_input_character(u32(`h`))
	io.add_input_character_utf16(u16(0xE9)) // é
	io.add_input_characters_utf8('llo %s')
	h.frame(ui)
	assert buf.str() == 'héllo %s'
}

fn test_set_next_frame_want_capture() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Probe{}
	h.frame(fn (mut h testing.Harness) {
		imgui.set_next_frame_want_capture_keyboard(true)
		imgui.set_next_frame_want_capture_mouse(true)
	})
	probe := fn [mut p] (mut h testing.Harness) {
		p.b['kb'] = imgui.io().WantCaptureKeyboard
		p.b['mouse'] = imgui.io().WantCaptureMouse
	}
	h.frame(probe)
	assert p.b['kb'] && p.b['mouse']
	h.frame(probe)
	assert !p.b['kb'] && !p.b['mouse']
}

// ---- keyboard queries

fn test_key_chord_and_names() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Probe{}
	ui := fn [mut p] (mut h testing.Harness) {
		if imgui.is_key_chord_pressed(imgui.chord(.mod_ctrl, .s)) {
			p.n['ctrl_s']++
		}
		if imgui.is_key_chord_pressed(imgui.chord(.s)) {
			p.n['s']++
		}
		p.s['enter'] = imgui.key_name(.enter)
		p.s['a'] = imgui.key_name(.a)
		p.s['none'] = imgui.key_name(.none)
	}
	h.press(imgui.chord(.mod_ctrl, .s), ui)
	assert p.n['ctrl_s'] == 1
	assert p.n['s'] == 0
	h.press(imgui.chord(.s), ui)
	assert p.n['s'] == 1
	assert p.n['ctrl_s'] == 1
	assert p.s['enter'] == 'Enter'
	assert p.s['a'] == 'A'
	assert p.s['none'] == 'None'
}

fn test_set_item_key_owner() {
	for own in [false, true] {
		mut h := testing.Harness.new()
		mut p := &Probe{}
		ui := fn [mut p, own] (mut h testing.Harness) {
			imgui.begin_child('list', size: imgui.vec2(200, 100))
			imgui.button('wheel owner')
			h.record('owner')
			if own {
				p.b['owned'] = imgui.set_item_key_owner(.mouse_wheel_y) || p.b['owned']
			}
			for i in 0 .. 40 {
				imgui.text('row ${i}')
			}
			p.n['scroll'] = int(imgui.scroll_y())
			imgui.end_child()
		}
		h.frame(ui)
		h.mouse_move(h.item('owner').center())
		h.run(3, ui)
		h.wheel(h.item('owner').center(), imgui.vec2(0, -1), ui)
		h.run(2, ui)
		if own {
			assert p.b['owned']
			assert p.n['scroll'] == 0
		} else {
			assert p.n['scroll'] > 0
		}
		h.free()
	}
}

fn test_set_nav_cursor_visible() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Probe{}
	h.frame(fn [mut p] (mut h testing.Harness) {
		imgui.set_nav_cursor_visible(true)
		p.b['on'] = ctx().NavCursorVisible
		imgui.set_nav_cursor_visible(false)
		p.b['off'] = ctx().NavCursorVisible
	})
	assert p.b['on'] && !p.b['off']
}

// ---- mouse queries

fn test_mouse_clicks_and_hovering() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Probe{}
	ui := fn [mut p] (mut h testing.Harness) {
		imgui.button('target', size: imgui.vec2(100, 40))
		r := h.record('target')
		if imgui.is_mouse_hovering_rect(r.min, r.max) {
			p.n['hover']++
		}
		if imgui.is_mouse_hovering_rect(r.min, r.max, clip: false) {
			p.n['hover_noclip']++
		}
		c := imgui.mouse_clicked_count(.left)
		if c > p.n['max_clicks'] {
			p.n['max_clicks'] = c
		}
		if imgui.is_mouse_released_with_delay(.left, 0.2) {
			p.n['delayed']++
			// the click count of the last click, which tells a single from a double click
			p.n['delayed_count'] = int(imgui.io().MouseClickedLastCount[int(imgui.MouseButton.left)])
		}
	}
	h.frame(ui)
	h.mouse_move(imgui.vec2(700, 500))
	h.frame(ui)
	assert p.n['hover'] == 0 && p.n['hover_noclip'] == 0
	h.mouse_move(h.item('target').center())
	h.frame(ui)
	assert p.n['hover'] == 1 && p.n['hover_noclip'] == 1
	h.double_click(h.item('target').center(), ui)
	assert p.n['max_clicks'] == 2
	assert p.n['delayed'] == 0
	// a double click is not filtered out: it fires once, 0.2 s after the second
	// release, with MouseClickedLastCount 2
	h.run(30, ui)
	assert p.n['delayed'] == 1
	assert p.n['delayed_count'] == 2
	p.n['max_clicks'] = 0
	p.n['delayed'] = 0
	p.n['delayed_count'] = 0
	// a single click is reported once, 0.2 s after its release, with count 1
	h.click_item('target', ui)
	assert p.n['max_clicks'] == 1
	assert p.n['delayed'] == 0
	h.run(20, ui)
	assert p.n['delayed'] == 1
	assert p.n['delayed_count'] == 1
	// not while the button is held again
	p.n['delayed'] = 0
	h.click_item('target', ui)
	h.mouse_down(.left)
	h.run(20, ui)
	assert p.n['delayed'] == 0
	h.mouse_up(.left)
	h.run(30, ui)
}

fn test_mouse_hovering_rect_clip() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Probe{}
	ui := fn [mut p] (mut h testing.Harness) {
		imgui.begin_child('clip', size: imgui.vec2(200, 100))
		o := imgui.window_pos()
		p.v['origin'] = o
		// a rectangle that sticks out of the child to the right
		r_min := o + imgui.vec2(10, 10)
		r_max := o + imgui.vec2(400, 50)
		p.b['hover'] = imgui.is_mouse_hovering_rect(r_min, r_max)
		p.b['hover_noclip'] = imgui.is_mouse_hovering_rect(r_min, r_max, clip: false)
		imgui.end_child()
	}
	h.frame(ui)
	// inside the child: both see it
	h.mouse_move(p.v['origin'] + imgui.vec2(50, 30))
	h.frame(ui)
	assert p.b['hover'] && p.b['hover_noclip']
	// on the part outside the child's clip rectangle: only clip: false sees it
	h.mouse_move(p.v['origin'] + imgui.vec2(300, 30))
	h.frame(ui)
	assert !p.b['hover'], 'default clip must be true'
	assert p.b['hover_noclip']
}

fn test_mouse_dragging() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Probe{}
	ui := fn [mut p] (mut h testing.Harness) {
		p.b['dragging'] = imgui.is_mouse_dragging(.left)
		p.b['dragging_far'] = imgui.is_mouse_dragging(.left, lock_threshold: 1000)
		p.v['delta'] = imgui.mouse_drag_delta()
		p.v['delta_nolock'] = imgui.mouse_drag_delta(lock_threshold: 0)
		p.v['delta_right'] = imgui.mouse_drag_delta(button: .right, lock_threshold: 0)
		if p.b['reset'] {
			imgui.reset_mouse_drag_delta()
			p.b['reset'] = false
		}
		if p.b['reset_right'] {
			imgui.reset_mouse_drag_delta(button: .right)
			p.b['reset_right'] = false
		}
	}
	mut io := imgui.io()
	io.add_mouse_pos_event(100, 100)
	h.frame(ui)
	io.add_mouse_button_event(.left, true)
	h.frame(ui)
	assert !p.b['dragging']
	assert p.v['delta'] == imgui.vec2(0, 0)
	// 3 px is below io.MouseDragThreshold (6): the default lock threshold (-1) still
	// reports (0, 0), lock_threshold 0 the real delta
	assert io.MouseDragThreshold == 6
	io.add_mouse_pos_event(103, 100)
	h.frame(ui)
	assert !p.b['dragging']
	assert p.v['delta'] == imgui.vec2(0, 0)
	assert p.v['delta_nolock'] == imgui.vec2(3, 0)
	io.add_mouse_pos_event(150, 120)
	h.frame(ui)
	assert p.b['dragging'] && !p.b['dragging_far']
	assert p.v['delta'] == imgui.vec2(50, 20)
	p.b['reset'] = true
	h.frame(ui)
	h.frame(ui)
	assert p.v['delta'] == imgui.vec2(0, 0)
	io.add_mouse_pos_event(160, 120)
	h.frame(ui)
	assert p.v['delta'] == imgui.vec2(10, 0)
	io.add_mouse_button_event(.left, false)
	h.frame(ui)
	assert !p.b['dragging']
	// the right button, with no lock threshold
	io.add_mouse_button_event(.right, true)
	h.frame(ui)
	io.add_mouse_pos_event(163, 124)
	h.frame(ui)
	assert p.v['delta_right'] == imgui.vec2(3, 4)
	p.b['reset_right'] = true
	h.frame(ui)
	h.frame(ui)
	assert p.v['delta_right'] == imgui.vec2(0, 0)
	io.add_mouse_button_event(.right, false)
	h.frame(ui)
}

fn test_mouse_pos_valid_and_popup_pos() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Probe{}
	ui := fn [mut p] (mut h testing.Harness) {
		p.b['valid_at'] = imgui.is_mouse_pos_valid(mouse_pos: imgui.vec2(5, 5))
		p.b['invalid_at'] = imgui.is_mouse_pos_valid(
			mouse_pos: imgui.vec2(-math.max_f32, -math.max_f32)
		)
		if imgui.button('open') {
			imgui.open_popup('pop')
		}
		h.record('open')
		if imgui.begin_popup('pop') {
			p.v['opened_at'] = imgui.mouse_pos_on_opening_current_popup()
			imgui.text('in popup')
			imgui.end_popup()
		}
	}
	h.frame(ui)
	assert p.b['valid_at'] && !p.b['invalid_at']
	h.click_item('open', ui)
	h.frame(ui)
	// Dear ImGui rounds the mouse position down
	c := h.item('open').center()
	assert p.v['opened_at'] == imgui.vec2(math.floorf(c.x), math.floorf(c.y))
}

fn test_mouse_cursor() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Probe{}
	h.frame(fn [mut p] (mut h testing.Harness) {
		p.n['start'] = int(imgui.mouse_cursor())
		imgui.set_mouse_cursor(.hand)
		p.n['set'] = int(imgui.mouse_cursor())
	})
	assert p.n['start'] == int(imgui.MouseCursor.arrow)
	assert p.n['set'] == int(imgui.MouseCursor.hand)
	// the host reads it after the frame
	assert imgui.mouse_cursor() == .hand
	h.frame(fn [mut p] (mut h testing.Harness) {
		p.n['start'] = int(imgui.mouse_cursor())
	})
	assert p.n['start'] == int(imgui.MouseCursor.arrow)
}

// ---- input text callbacks

fn complete_cb(mut data C.ImGuiInputTextCallbackData) i32 {
	mut p := unsafe { &Probe(data.UserData) }
	if data.EventFlag.has(.callback_completion) {
		p.s['before'] = data.text()
		data.insert_chars(int(data.CursorPos), '()')
		data.delete_chars(0, 1)
		p.b['sel0'] = data.has_selection()
		data.set_selection(0, 1)
		p.b['sel1'] = data.has_selection()
		p.n['sel_end'] = int(data.SelectionEnd)
		data.clear_selection()
		p.b['sel2'] = data.has_selection()
		data.select_all()
		p.b['sel3'] = data.has_selection()
		p.n['sel_all_end'] = int(data.SelectionEnd)
		p.s['after'] = data.text()
	}
	return 0
}

fn test_input_text_callback() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Probe{}
	mut buf := &imgui.TextBuffer{}
	ui := fn [mut p, mut buf] (mut h testing.Harness) {
		imgui.input_text('cmd', mut buf,
			flags:     .callback_completion
			callback:  complete_cb
			user_data: p
		)
		h.record('cmd')
	}
	h.frame(ui)
	h.click_item('cmd', ui)
	h.type_text('ab', ui)
	h.press(imgui.chord(.tab), ui)
	assert p.s['before'] == 'ab'
	assert p.s['after'] == 'b()'
	assert !p.b['sel0'] && p.b['sel1'] && !p.b['sel2'] && p.b['sel3']
	assert p.n['sel_end'] == 1
	assert p.n['sel_all_end'] == 3
	assert buf.str() == 'b()'
}

fn test_input_text_callback_closure_and_growth() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Probe{}
	long := 'x'.repeat(500)
	// a closure: drops the character 'q' and expands '#' to 500 bytes
	filter := fn [mut p, long] (mut data C.ImGuiInputTextCallbackData) i32 {
		if data.EventFlag.has(.callback_char_filter) {
			p.n['chars']++
			if data.EventChar == u16(`q`) {
				return 1
			}
		}
		if data.EventFlag.has(.callback_edit) && data.text().ends_with('#') {
			data.delete_chars(int(data.BufTextLen) - 1, 1)
			data.insert_chars(int(data.BufTextLen), long)
		}
		return 0
	}
	mut buf := &imgui.TextBuffer{}
	mut multi := &imgui.TextBuffer{}
	ui := fn [mut p, mut buf, mut multi, filter] (mut h testing.Harness) {
		imgui.input_text('filtered', mut buf,
			flags:    .callback_char_filter | .callback_edit
			callback: filter
		)
		h.record('filtered')
		imgui.input_text_multiline('multi', mut multi,
			flags:     .callback_always
			callback:  fn (mut data C.ImGuiInputTextCallbackData) i32 {
				mut q := unsafe { &Probe(data.UserData) }
				q.n['always']++
				return 0
			}
			user_data: p
		)
		h.record('multi')
	}
	h.frame(ui)
	h.click_item('filtered', ui)
	h.type_text('aqb#', ui)
	assert p.n['chars'] == 4
	assert buf.str() == 'ab' + long
	assert buf.len() == 502
	h.click_item('multi', ui)
	h.type_text('m', ui)
	assert multi.str() == 'm'
	assert p.n['always'] > 0
}

// ---- list clipper

fn test_list_clipper_include_and_seek() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Probe{}
	h.frame(fn [mut p] (mut h testing.Harness) {
		imgui.begin_child('rows', size: imgui.vec2(300, 100))
		y0 := imgui.cursor_screen_pos().y
		mut clip := imgui.ListClipper.new(1000)
		clip.include_item_by_index(500)
		clip.include_items_by_index(700, 703)
		for clip.step() {
			for i in clip.start() .. clip.end() {
				imgui.text('row ${i}')
				p.n['row ${i}'] = 1
			}
		}
		row_h := clip.raw().ItemsHeight
		clip.seek_cursor_for_item(10)
		p.b['seek'] = near(imgui.cursor_screen_pos().y, y0 + 10 * row_h)
		clip.free()
		imgui.end_child()
	})
	assert 'row 0' in p.n
	assert 'row 500' in p.n
	assert 'row 700' in p.n && 'row 702' in p.n
	assert 'row 703' !in p.n
	assert 'row 400' !in p.n
	assert p.b['seek']
}

// ---- ini settings

fn settings_ui(mut _ testing.Harness) {
	imgui.set_next_window_pos(imgui.vec2(33, 44), cond: .first_use_ever)
	imgui.begin('Saved')
	imgui.text('settings')
	imgui.end()
}

fn test_ini_settings() {
	path := tmp_path('settings.ini')
	mut ini := ''
	{
		mut h := testing.Harness.new(window: false)
		h.run(2, settings_ui)
		mut p := &Probe{}
		h.frame(fn [mut p, path] (mut h testing.Harness) {
			settings_ui(mut h)
			p.s['ini'] = imgui.save_ini_settings_to_memory()
			imgui.save_ini_settings_to_disk(path)
		})
		ini = p.s['ini']
		h.free()
	}
	assert ini.contains('[Window][Saved]')
	assert ini.contains('Pos=33,44')
	assert os.read_file(path)!.contains('Pos=33,44')
	// from memory: the saved position wins over first_use_ever
	{
		mut h := testing.Harness.new(window: false)
		imgui.load_ini_settings_from_memory(ini.replace('Pos=33,44', 'Pos=70,80'))
		mut p := &Probe{}
		h.frame(fn [mut p] (mut h testing.Harness) {
			settings_ui(mut h)
			imgui.begin('Saved')
			p.v['pos'] = imgui.window_pos()
			imgui.end()
		})
		assert p.v['pos'] == imgui.vec2(70, 80)
		h.free()
	}
	{
		os.write_file(path, ini.replace('Pos=33,44', 'Pos=90,15'))!
		mut h := testing.Harness.new(window: false)
		imgui.load_ini_settings_from_disk(path)
		mut p := &Probe{}
		h.frame(fn [mut p] (mut h testing.Harness) {
			settings_ui(mut h)
			imgui.begin('Saved')
			p.v['pos'] = imgui.window_pos()
			imgui.end()
		})
		assert p.v['pos'] == imgui.vec2(90, 15)
		h.free()
	}
	os.rm(path) or {}
}

// set_computed_ini_filename sets an ini file name built at run time, which nothing else
// refers to once it returns.
@[noinline]
fn set_computed_ini_filename(dir string, n int) {
	imgui.set_ini_filename(os.join_path(dir, 'layout-${n}.ini'))
}

// churn_gc runs V's garbage collector and makes it reuse the memory it freed.
fn churn_gc() {
	for _ in 0 .. 3 {
		gc_collect()
		mut junk := []string{cap: 20000}
		for i in 0 .. 20000 {
			junk << 'garbage ${i} '.repeat(3)
		}
		assert junk.len == 20000
	}
}

// test_set_ini_filename_keeps_its_own_copy: Dear ImGui keeps the IniFilename pointer in
// memory V's garbage collector does not scan, so the wrapper must hold the string.
fn test_set_ini_filename_keeps_its_own_copy() {
	dir := os.dir(tmp_path('ini'))
	want := os.join_path(dir, 'layout-42.ini')
	os.rm(want) or {}
	mut h := testing.Harness.new(window: false)
	set_computed_ini_filename(dir, 42)
	churn_gc()
	assert imgui.ini_filename() == want
	assert unsafe { cstring_to_vstring(imgui.io().IniFilename) } == want
	h.run(2, settings_ui)
	churn_gc()
	assert imgui.ini_filename() == want
	// destroying the context saves the settings to that file
	h.free()
	assert os.read_file(want)!.contains('[Window][Saved]')
	os.rm(want) or {}
	// replaced, then cleared: no file
	mut h2 := testing.Harness.new(window: false)
	set_computed_ini_filename(dir, 1)
	set_computed_ini_filename(dir, 2)
	churn_gc()
	assert imgui.ini_filename() == os.join_path(dir, 'layout-2.ini')
	h2.run(2, settings_ui)
	imgui.set_ini_filename('')
	assert imgui.io().IniFilename == unsafe { nil }
	assert imgui.ini_filename() == ''
	h2.free()
	assert !os.exists(os.join_path(dir, 'layout-1.ini'))
	assert !os.exists(os.join_path(dir, 'layout-2.ini'))
}

// ---- logging

fn test_log_to_clipboard_and_file() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	path := tmp_path('log.txt')
	os.rm(path) or {}
	mut p := &Probe{}
	h.frame(fn [mut p, path] (mut h testing.Harness) {
		imgui.log_to_clipboard(auto_open_depth: 3)
		p.n['depth_clipboard3'] = int(ctx().LogDepthToExpand)
		imgui.log_finish() // the clipboard log below replaces this text
		imgui.log_to_clipboard()
		p.b['enabled'] = ctx().LogEnabled
		p.n['depth_clipboard'] = int(ctx().LogDepthToExpand)
		p.n['depth_default'] = int(ctx().LogDepthToExpandDefault)
		imgui.text('hello log')
		imgui.log_text(' raw %d %s')
		imgui.log_finish()
		p.b['finished'] = !ctx().LogEnabled
		imgui.log_to_file(filename: path, auto_open_depth: 1)
		p.n['depth_file'] = int(ctx().LogDepthToExpand)
		imgui.text('to file')
		imgui.log_finish()
		imgui.log_to_file(filename: path)
		p.n['depth_file_default'] = int(ctx().LogDepthToExpand)
		imgui.log_finish()
		imgui.log_to_tty(auto_open_depth: 0)
		p.b['tty'] = ctx().LogEnabled
		p.n['depth_tty'] = int(ctx().LogDepthToExpand)
		imgui.log_text('(io_input_test: log_to_tty)\n')
		imgui.log_finish()
	})
	assert p.b['enabled'] && p.b['finished'] && p.b['tty']
	// auto_open_depth reaches Dear ImGui; -1 (the default) means LogDepthToExpandDefault (2)
	assert p.n['depth_default'] == 2
	assert p.n['depth_clipboard'] == 2
	assert p.n['depth_clipboard3'] == 3
	assert p.n['depth_file'] == 1
	assert p.n['depth_file_default'] == 2
	assert p.n['depth_tty'] == 0
	clip := imgui.clipboard_text()
	assert clip.contains('hello log')
	assert clip.contains(' raw %d %s')
	assert os.read_file(path)!.contains('to file')
	os.rm(path) or {}
}

fn test_log_buttons() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	ui := fn (mut h testing.Harness) {
		imgui.log_buttons()
		h.record('depth')
		imgui.text('after the log buttons')
	}
	h.frame(ui)
	depth := h.item('depth')
	assert depth.size().x > 0
	imgui.set_clipboard_text('sentinel')
	// the 'Log To Clipboard' button is left of the depth slider; logging starts after
	// the buttons and ends with the window
	x := depth.min.x - imgui.style().ItemSpacing.x - 5
	h.click(imgui.vec2(x, depth.center().y), ui)
	assert imgui.clipboard_text().contains('after the log buttons')
}

// ---- debug tools

fn debug_log_text() string {
	b := ctx().DebugLogBuf.Buf
	if b.Size <= 1 {
		return ''
	}
	return unsafe { tos(&u8(b.Data), int(b.Size) - 1).clone() }
}

fn test_debug_log_and_encoding() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Probe{}
	h.frame(fn [mut p] (mut h testing.Harness) {
		imgui.debug_log('io_input %s %d\n')
		y0 := imgui.cursor_screen_pos().y
		imgui.debug_text_encoding('aé€')
		p.v['size'] = imgui.vec2(0, imgui.cursor_screen_pos().y - y0)
	})
	assert debug_log_text().contains('io_input %s %d\n')
	// the text line, a header row and one row per character
	assert p.v['size'].y > 4 * imgui.text_line_height()
}

fn test_debug_flash_style_color() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	before := imgui.style_color(.button)
	mut p := &Probe{}
	h.frame(fn (mut h testing.Harness) {
		imgui.debug_flash_style_color(.button)
	})
	ui := fn [mut p, before] (mut h testing.Harness) {
		if imgui.style_color(.button) != before {
			p.n['flashing']++
		}
	}
	h.run(45, ui)
	// half a second at 60 frames per second
	assert p.n['flashing'] >= 28 && p.n['flashing'] <= 32
	assert imgui.style_color(.button) == before
}

fn test_debug_item_picker() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Probe{}
	ui := fn [mut p] (mut h testing.Harness) {
		imgui.button('pick me')
		p.b['active'] = ctx().DebugItemPickerActive
		p.n['cursor'] = int(imgui.mouse_cursor())
	}
	h.frame(fn (mut h testing.Harness) {
		imgui.debug_start_item_picker()
	})
	h.frame(ui)
	assert p.b['active']
	assert p.n['cursor'] == int(imgui.MouseCursor.hand)
	// Escape cancels (a click would break into the debugger)
	h.press(imgui.chord(.escape), ui)
	h.frame(ui)
	assert !p.b['active']
}
