// Tests of the windows_layout wrappers (windows.v, layout.v, items.v, popups.v,
// tooltips.v, tables.v, columns.v): every one runs in a headless frame, with a check of
// what it did.
module main

import imgui
import imgui.testing

// P records what the frames saw.
@[heap]
struct P {
mut:
	b     map[string]bool
	f     map[string]f32
	v     map[string]imgui.Vec2
	u     map[string]u32
	i     map[string]int
	s     map[string]string
	n     map[string]int // counters
	frame int
}

fn (mut p P) count(name string, yes bool) {
	if yes {
		p.n[name]++
	}
}

// vertices_with returns how many vertices of the last frame's draw data have colour `col`.
fn vertices_with(col u32) int {
	dd := imgui.draw_data()
	mut n := 0
	for l in 0 .. int(dd.CmdLists.Size) {
		dl := unsafe { dd.CmdLists.Data[l] }
		for k in 0 .. int(dl.VtxBuffer.Size) {
			if unsafe { dl.VtxBuffer.Data[k].col } == col {
				n++
			}
		}
	}
	return n
}

fn near(a f32, b f32) bool {
	return a - b < 0.5 && b - a < 0.5
}

// ---- windows

fn test_window_queries_and_child_id() {
	mut h := testing.Harness.new(window: false)
	defer {
		h.free()
	}
	mut p := &P{}
	ui := fn [mut p] (mut h testing.Harness) {
		imgui.set_next_window_pos(imgui.vec2(10, 20), .always, imgui.vec2(0, 0))
		imgui.set_next_window_size(imgui.vec2(300, 200), .always)
		imgui.begin('w')
		p.b['appearing${p.frame}'] = imgui.is_window_appearing()
		p.b['collapsed'] = imgui.is_window_collapsed()
		p.f['dpi'] = imgui.window_dpi_scale()
		p.f['width'] = imgui.window_width()
		p.f['height'] = imgui.window_height()
		id := imgui.get_id('kid')
		imgui.begin_child_id(id,
			size:         imgui.vec2(120, 50)
			child_flags:  .borders
			window_flags: .no_scrollbar
		)
		p.f['child_w'] = imgui.window_width()
		p.f['child_h'] = imgui.window_height()
		child := C.igGetCurrentWindow()
		p.u['child_id'] = child.ChildId
		p.u['child_flags'] = u32(child.ChildFlags)
		p.u['window_flags'] = u32(child.Flags)
		imgui.end_child()
		p.u['kid'] = id
		imgui.end()
		p.frame++
	}
	h.run(2, ui)
	assert p.b['appearing0']
	assert !p.b['appearing1']
	assert !p.b['collapsed']
	assert p.f['dpi'] == 1
	assert p.f['width'] == 300
	assert p.f['height'] == 200
	assert p.f['child_w'] == 120
	assert p.f['child_h'] == 50
	assert p.u['child_id'] == p.u['kid']
	// the flags reach the child window
	assert unsafe { imgui.ChildFlags(p.u['child_flags']) }.has(.borders)
	assert unsafe { imgui.WindowFlags(p.u['window_flags']) }.all(.no_scrollbar | .child_window)
}

fn test_set_next_window_collapsed_scroll_content_and_bg_alpha() {
	mut h := testing.Harness.new(window: false)
	defer {
		h.free()
	}
	mut p := &P{}
	h.frame(fn [mut p] (mut h testing.Harness) {
		imgui.set_next_window_collapsed(true)
		imgui.begin('collapsed')
		p.b['collapsed'] = imgui.is_window_collapsed()
		imgui.end()
		imgui.set_next_window_collapsed(false, cond: .always)
		imgui.begin('open')
		p.b['open'] = imgui.is_window_collapsed()
		imgui.end()
	})
	assert p.b['collapsed']
	assert !p.b['open']

	// Content size gives the scrollbars their range; set_next_window_scroll scrolls.
	ui := fn [mut p] (mut h testing.Harness) {
		imgui.set_next_window_pos(imgui.vec2(0, 0), .always, imgui.vec2(0, 0))
		imgui.set_next_window_size(imgui.vec2(200, 200), .always)
		imgui.set_next_window_content_size(imgui.vec2(1000, 2000))
		if p.frame == 1 {
			imgui.set_next_window_scroll(imgui.vec2(30, 70))
		}
		imgui.begin('scrolled', flags: .horizontal_scrollbar | .no_title_bar)
		p.f['max_x'] = imgui.scroll_max_x()
		p.f['max_y'] = imgui.scroll_max_y()
		p.v['scroll${p.frame}'] = imgui.vec2(imgui.scroll_x(), imgui.scroll_y())
		imgui.end()
		p.frame++
	}
	h.run(3, ui)
	assert p.f['max_x'] > 800
	assert p.f['max_y'] > 1800
	assert p.v['scroll0'] == imgui.vec2(0, 0)
	assert p.v['scroll1'] == imgui.vec2(30, 70)
	assert p.v['scroll2'] == imgui.vec2(30, 70)

	// The background is drawn with the alpha given.
	bg := imgui.style_color(.window_bg)
	// (two frames: a new auto-sized window is hidden in its first frame)
	h.run(2, fn (mut h testing.Harness) {
		imgui.set_next_window_bg_alpha(0.25)
		imgui.begin('alpha', flags: .no_title_bar)
		imgui.end()
	})
	assert vertices_with(bg.with_alpha(0.25).u32()) == 4
	assert vertices_with(bg.u32()) == 0
}

struct SizeProbe {
mut:
	calls int
}

// square keeps windows square: the height follows the width.
fn square(data &C.ImGuiSizeCallbackData) {
	mut p := unsafe { &SizeProbe(data.UserData) }
	p.calls++
	unsafe {
		data.DesiredSize.y = data.DesiredSize.x
	}
}

fn test_set_next_window_size_constraints() {
	mut h := testing.Harness.new(window: false)
	defer {
		h.free()
	}
	mut p := &P{}
	mut sp := &SizeProbe{}
	ui := fn [mut p, mut sp] (mut h testing.Harness) {
		imgui.set_next_window_size(imgui.vec2(500, 50), .always)
		imgui.set_next_window_size_constraints(imgui.vec2(100, 100), imgui.vec2(300, 400))
		imgui.begin('limited')
		p.v['limited'] = imgui.window_size()
		imgui.end()
		imgui.set_next_window_size(imgui.vec2(250, 50), .always)
		imgui.set_next_window_size_constraints(imgui.vec2(0, 0), imgui.vec2(1000, 1000),
			custom_callback:      square
			custom_callback_data: sp
		)
		imgui.begin('square')
		p.v['square'] = imgui.window_size()
		imgui.end()
	}
	h.run(2, ui)
	assert p.v['limited'] == imgui.vec2(300, 100)
	assert p.v['square'] == imgui.vec2(250, 250)
	assert sp.calls > 0
}

fn test_set_window_pos_size_collapsed() {
	mut h := testing.Harness.new(window: false)
	defer {
		h.free()
	}
	mut p := &P{}
	ui := fn [mut p] (mut h testing.Harness) {
		imgui.begin('a')
		if p.frame == 0 {
			imgui.set_window_pos(imgui.vec2(40, 50))
			imgui.set_window_size(imgui.vec2(220, 140))
		}
		if p.frame == 2 {
			imgui.set_window_collapsed(true)
		}
		if p.frame == 3 {
			imgui.set_window_collapsed(false, cond: .always)
		}
		p.v['pos${p.frame}'] = imgui.window_pos()
		p.v['size${p.frame}'] = imgui.window_size()
		p.b['collapsed${p.frame}'] = imgui.is_window_collapsed()
		imgui.end()
		// Once only: a later call with .once does nothing.
		imgui.begin('b')
		imgui.set_window_pos(imgui.vec2(100 + p.frame, 100), cond: .once)
		p.v['b${p.frame}'] = imgui.window_pos()
		imgui.end()
		p.frame++
	}
	h.run(5, ui)
	assert p.v['pos1'] == imgui.vec2(40, 50)
	assert p.v['size1'] == imgui.vec2(220, 140)
	assert !p.b['collapsed1']
	assert p.b['collapsed3']
	assert !p.b['collapsed4']
	assert p.v['b4'] == imgui.vec2(100, 100)
}

// With cond: .once only the first call changes the window; a wrapper that dropped
// `cond` (.none is .always) would apply every call.
fn test_set_window_cond_once() {
	mut h := testing.Harness.new(window: false)
	defer {
		h.free()
	}
	mut p := &P{}
	ui := fn [mut p] (mut h testing.Harness) {
		f := p.frame
		// By name, from outside the windows: nothing happens in frame 0, before the
		// windows exist; frame 1 applies; later calls do nothing.
		imgui.set_window_pos_by_name('n', imgui.vec2(10 + f, 20), cond: .once)
		imgui.set_window_size_by_name('n', imgui.vec2(150 + f, 120), cond: .once)
		imgui.set_window_collapsed_by_name('nc', f == 1, cond: .once)
		imgui.begin('n')
		p.v['n_pos${f}'] = imgui.window_pos()
		p.v['n_size${f}'] = imgui.window_size()
		imgui.end()
		imgui.begin('nc')
		p.b['nc${f}'] = imgui.is_window_collapsed()
		imgui.end()
		// Frame 0 applies (the windows are new), later frames do nothing.
		imgui.set_next_window_collapsed(f == 0, cond: .once)
		imgui.begin('next')
		p.b['next${f}'] = imgui.is_window_collapsed()
		imgui.end()
		imgui.begin('cur')
		imgui.set_window_size(imgui.vec2(200 + f, 100), cond: .once)
		p.v['cur${f}'] = imgui.window_size()
		imgui.end()
		imgui.begin('curc')
		imgui.set_window_collapsed(f == 0, cond: .once)
		p.b['curc${f}'] = imgui.is_window_collapsed()
		imgui.end()
		p.frame++
	}
	h.run(5, ui)
	assert p.v['n_pos1'] == imgui.vec2(11, 20)
	assert p.v['n_pos4'] == imgui.vec2(11, 20)
	assert p.v['n_size1'] == imgui.vec2(151, 120)
	assert p.v['n_size4'] == imgui.vec2(151, 120)
	assert !p.b['nc0'] && p.b['nc1'] && p.b['nc4']
	assert p.b['next0'] && p.b['next4']
	assert p.v['cur1'] == imgui.vec2(200, 100)
	assert p.v['cur4'] == imgui.vec2(200, 100)
	// (set_window_collapsed takes effect in the next begin())
	assert !p.b['curc0'] && p.b['curc1'] && p.b['curc4']
}

fn test_set_window_by_name_and_focus() {
	mut h := testing.Harness.new(window: false)
	defer {
		h.free()
	}
	mut p := &P{}
	ui := fn [mut p] (mut h testing.Harness) {
		// Outside any window: by name works from anywhere.
		match p.frame {
			2 {
				imgui.set_window_pos_by_name('a', imgui.vec2(5, 6))
				imgui.set_window_size_by_name('a', imgui.vec2(150, 120))
				imgui.set_window_collapsed_by_name('b', true)
				imgui.set_window_focus_by_name('a')
			}
			4 {
				imgui.set_window_collapsed_by_name('b', false, cond: .always)
				imgui.set_window_focus_by_name('')
			}
			else {}
		}
		imgui.begin('a')
		p.v['pos${p.frame}'] = imgui.window_pos()
		p.v['size${p.frame}'] = imgui.window_size()
		p.b['a_focused${p.frame}'] = imgui.is_window_focused()
		imgui.end()
		imgui.begin('b')
		if p.frame == 6 {
			imgui.set_window_focus()
		}
		p.b['b_collapsed${p.frame}'] = imgui.is_window_collapsed()
		p.b['b_focused${p.frame}'] = imgui.is_window_focused()
		imgui.end()
		p.frame++
	}
	h.run(8, ui)
	// b appeared last, so it has the focus
	assert p.b['b_focused1'] && !p.b['a_focused1']
	assert p.v['pos3'] == imgui.vec2(5, 6)
	assert p.v['size3'] == imgui.vec2(150, 120)
	assert p.b['b_collapsed3']
	assert p.b['a_focused3'] && !p.b['b_focused3']
	assert !p.b['b_collapsed5']
	assert !p.b['a_focused5'] && !p.b['b_focused5']
	assert p.b['b_focused7'] && !p.b['a_focused7']
}

// ---- layout

fn test_cursor_x_y_and_start_pos() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &P{}
	h.frame(fn [mut p] (mut h testing.Harness) {
		p.v['start'] = imgui.cursor_start_pos()
		p.v['cursor'] = imgui.cursor_pos()
		p.f['x'] = imgui.cursor_pos_x()
		p.f['y'] = imgui.cursor_pos_y()
		imgui.set_cursor_pos_x(50)
		imgui.set_cursor_pos_y(70)
		p.v['moved'] = imgui.cursor_pos()
		imgui.button('b', size: imgui.vec2(20, 20))
		h.record('b')
		imgui.set_cursor_pos_y(200)
		p.f['next_x'] = imgui.cursor_pos_x()
		p.f['next_y'] = imgui.cursor_pos_y()
		imgui.dummy(imgui.vec2(0, 0)) // an item where the cursor was moved to
	})
	pad := imgui.Vec2.from_c(imgui.style().WindowPadding)
	assert p.v['start'] == pad
	assert p.v['cursor'] == pad
	assert p.f['x'] == pad.x && p.f['y'] == pad.y
	assert p.v['moved'] == imgui.vec2(50, 70)
	// the harness window is at (0, 0): window and screen coordinates agree
	assert h.item('b').min == imgui.vec2(50, 70)
	assert p.f['next_x'] == pad.x
	assert p.f['next_y'] == 200
}

fn test_scroll_x_and_scroll_from_pos() {
	mut h := testing.Harness.new(window: false)
	defer {
		h.free()
	}
	mut p := &P{}
	ui := fn [mut p] (mut h testing.Harness) {
		imgui.set_next_window_pos(imgui.vec2(0, 0), .always, imgui.vec2(0, 0))
		imgui.set_next_window_size(imgui.vec2(200, 200), .always)
		imgui.begin('s', flags: .horizontal_scrollbar | .no_title_bar)
		p.v['view'] = imgui.content_region_avail()
		// The start position is in window coordinates: it moves with the scroll.
		start := imgui.cursor_start_pos()
		p.v['start${p.frame}'] = start
		imgui.dummy(imgui.vec2(2000, 2000))
		match p.frame {
			1 {
				imgui.set_scroll_x(120)
			}
			3 {
				// ratio 0: content x 600 at the left edge of the window
				imgui.set_scroll_from_pos_x(start.x + 600, center_x_ratio: 0)
				imgui.set_scroll_from_pos_y(start.y + 900, center_y_ratio: 0)
			}
			5 {
				// default ratio 0.5: content x 1000 in the middle of the view
				imgui.set_scroll_from_pos_x(start.x + 1000)
				imgui.set_scroll_from_pos_y(start.y + 1000)
			}
			7, 9 {
				// set_scroll_here_x scrolls to the last item. cursor_pos() is in the
				// contents: it does not move with the scroll.
				x := if p.frame == 7 { 1500 } else { 300 }
				pad := imgui.Vec2.from_c(imgui.style().WindowPadding)
				imgui.set_cursor_pos(pad + imgui.vec2(x, 50))
				imgui.dummy(imgui.vec2(10, 10))
				p.f['cx${p.frame}'] = imgui.item_rect_min().x + imgui.scroll_x()
				if p.frame == 7 {
					imgui.set_scroll_here_x(center_x_ratio: 0)
				} else {
					imgui.set_scroll_here_x()
				}
			}
			else {}
		}
		p.f['max'] = imgui.scroll_max_x()
		p.v['s${p.frame}'] = imgui.vec2(imgui.scroll_x(), imgui.scroll_y())
		imgui.end()
		p.frame++
	}
	h.run(11, ui)
	pad := imgui.Vec2.from_c(imgui.style().WindowPadding)
	spacing := imgui.style().ItemSpacing.x
	view := p.v['view']
	assert p.f['max'] > 1700
	assert p.v['s1'].x == 0
	assert p.v['s2'].x == 120
	assert p.v['start2'].x == pad.x - 120
	assert p.v['s4'] == pad + imgui.vec2(600, 900)
	assert near(p.v['s6'].x, 1000 - view.x / 2)
	assert near(p.v['s6'].y, 1000 - view.y / 2)
	assert p.f['cx7'] == pad.x + 1500
	// the last item's left edge minus the item spacing at the left edge
	assert near(p.v['s8'].x, pad.x + 1500 - if spacing > pad.x { spacing } else { pad.x })
	// the middle of the 10 pixels wide item in the middle
	assert near(p.v['s10'].x, 305 - view.x / 2)
}

struct Repeat {
mut:
	clicks int
	flags  []imgui.ItemFlags
}

fn test_item_flags_and_width() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut r := &Repeat{}
	mut p := &P{}
	ui := fn [mut r, mut p] (mut h testing.Harness) {
		imgui.push_item_flag(.button_repeat, true)
		imgui.push_item_flag(.no_tab_stop, true)
		if imgui.button('repeat') {
			r.clicks++
		}
		h.record('repeat')
		r.flags << imgui.item_flags()
		imgui.pop_item_flag()
		imgui.pop_item_flag()
		imgui.button('plain')
		r.flags << imgui.item_flags()
		imgui.push_item_width(123)
		p.f['pushed'] = imgui.calc_item_width()
		imgui.set_next_item_width(77)
		p.f['next'] = imgui.calc_item_width()
		imgui.pop_item_width()
	}
	h.frame(ui)
	assert r.flags[0].all(.button_repeat | .no_tab_stop)
	assert !r.flags[1].has(.button_repeat) && !r.flags[1].has(.no_tab_stop)
	assert p.f['pushed'] == 123
	assert p.f['next'] == 77
	// Held down for a second, a repeating button clicks many times.
	h.mouse_move(h.item('repeat').center())
	h.frame(ui)
	h.mouse_down(.left)
	h.run(60, ui)
	h.mouse_up(.left)
	h.frame(ui)
	assert r.clicks > 5
}

fn test_ids_from_pointers_and_ints() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &P{}
	a := &P{}
	b := &P{}
	h.frame(fn [mut p, a, b] (mut h testing.Harness) {
		p.u['a'] = imgui.get_id_ptr(a)
		p.u['b'] = imgui.get_id_ptr(b)
		p.u['7'] = imgui.get_id_int(7)
		p.u['8'] = imgui.get_id_int(8)
		imgui.push_id_ptr(a)
		imgui.button('x')
		p.u['in_a'] = imgui.item_id()
		imgui.pop_id()
		imgui.push_id_ptr(b)
		imgui.button('x')
		p.u['in_b'] = imgui.item_id()
		imgui.pop_id()
		imgui.push_id_int(7)
		imgui.button('x')
		p.u['in_7'] = imgui.item_id()
		imgui.pop_id()
		imgui.button('x')
		p.u['x'] = imgui.item_id()
	})
	assert p.u['a'] != p.u['b']
	assert p.u['7'] != p.u['8']
	assert p.u['in_a'] != p.u['in_b']
	// the id pushed by push_id_*() is the one get_id_*() returns, and seeds the label's
	x := 'x'
	assert p.u['in_a'] == C.igGetIDWithSeed_Str(&char(x.str), unsafe { &char(x.str) + 1 },
		p.u['a'])
	assert p.u['in_b'] == C.igGetIDWithSeed_Str(&char(x.str), unsafe { &char(x.str) + 1 },
		p.u['b'])
	assert p.u['in_7'] == C.igGetIDWithSeed_Str(&char(x.str), unsafe { &char(x.str) + 1 },
		p.u['7'])
	assert p.u['x'] !in [p.u['in_a'], p.u['in_b'], p.u['in_7']]
}

// ---- items

fn test_item_activation_and_any_item_queries() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &P{}
	ui := fn [mut p] (mut h testing.Harness) {
		imgui.button('b', size: imgui.vec2(80, 30))
		h.record('b')
		p.u['id'] = imgui.item_id()
		p.u['get_id'] = imgui.get_id('b')
		p.b['activated${p.frame}'] = imgui.is_item_activated()
		p.b['deactivated${p.frame}'] = imgui.is_item_deactivated()
		imgui.text('no id')
		p.u['text_id'] = imgui.item_id()
		p.b['any_hovered${p.frame}'] = imgui.is_any_item_hovered()
		p.b['any_active${p.frame}'] = imgui.is_any_item_active()
		p.b['any_focused${p.frame}'] = imgui.is_any_item_focused()
		p.frame++
	}
	h.mouse_move(imgui.vec2(700, 500))
	h.frame(ui) // 0: nothing
	assert p.u['id'] == p.u['get_id'] && p.u['id'] != 0
	assert p.u['text_id'] == 0
	h.mouse_move(h.item('b').center())
	h.frame(ui) // 1: hovered
	h.mouse_down(.left)
	h.frame(ui) // 2: activated
	h.frame(ui) // 3: held
	h.mouse_up(.left)
	h.frame(ui) // 4: deactivated
	assert !p.b['any_hovered0'] && p.b['any_hovered1']
	assert [p.b['activated1'], p.b['activated2'], p.b['activated3'], p.b['activated4']] == [
		false,
		true,
		false,
		false,
	]
	assert [p.b['deactivated2'], p.b['deactivated3'], p.b['deactivated4']] == [false, false, true]
	assert !p.b['any_active1'] && p.b['any_active2'] && p.b['any_active3']
	assert !p.b['any_active4']
	assert !p.b['any_focused0']
}

fn test_is_any_item_focused() {
	// The focus is shown with keyboard navigation.
	mut hk := testing.Harness.new(config_flags: .nav_enable_keyboard)
	defer {
		hk.free()
	}
	mut q := &P{}
	uk := fn [mut q] (mut h testing.Harness) {
		imgui.button('one')
		imgui.button('two')
		q.b['focused${q.frame}'] = imgui.is_any_item_focused()
		q.frame++
	}
	hk.frame(uk)
	hk.press(imgui.chord(.tab), uk)
	assert !q.b['focused0']
	assert q.b['focused2']
}

fn test_set_next_item_allow_overlap() {
	for allow in [false, true] {
		mut h := testing.Harness.new()
		mut p := &P{}
		ui := fn [mut p, allow] (mut h testing.Harness) {
			start := imgui.cursor_pos()
			if allow {
				imgui.set_next_item_allow_overlap()
			}
			p.count('row', imgui.selectable('row', false, size: imgui.vec2(0, 40)))
			imgui.set_cursor_pos(start + imgui.vec2(10, 5))
			p.count('button', imgui.button('x', size: imgui.vec2(30, 30)))
			h.record('button')
		}
		h.frame(ui)
		h.click_item('button', ui)
		h.free()
		if allow {
			// the later button takes the click
			assert p.n['button'] == 1 && p.n['row'] == 0
		} else {
			assert p.n['button'] == 0 && p.n['row'] == 1
		}
	}
}

fn test_set_next_item_shortcut() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &P{}
	ui := fn [mut p] (mut h testing.Harness) {
		imgui.set_next_item_shortcut(imgui.chord(.mod_ctrl, .k))
		p.count('k', imgui.button('k'))
		imgui.set_next_item_shortcut(imgui.chord(.mod_ctrl, .j), flags: .route_global)
		p.count('j', imgui.button('j'))
		p.count('l', imgui.button('l'))
	}
	h.frame(ui)
	h.press(imgui.chord(.mod_ctrl, .k), ui)
	h.press(imgui.chord(.mod_ctrl, .j), ui)
	h.press(imgui.chord(.mod_ctrl, .l), ui)
	assert p.n['k'] == 1
	assert p.n['j'] == 1
	assert p.n['l'] == 0
}

// A shortcut routed globally works in a window without the focus; the default routing
// (the focused window) does not.
fn test_set_next_item_shortcut_routing() {
	mut h := testing.Harness.new(window: false)
	defer {
		h.free()
	}
	mut p := &P{}
	ui := fn [mut p] (mut h testing.Harness) {
		imgui.begin('back')
		imgui.set_next_item_shortcut(imgui.chord(.mod_ctrl, .j), flags: .route_global)
		p.count('global', imgui.button('global'))
		imgui.set_next_item_shortcut(imgui.chord(.mod_ctrl, .k))
		p.count('focused', imgui.button('focused'))
		p.b['back_focused'] = imgui.is_window_focused()
		imgui.end()
		imgui.begin('front') // appears last: has the focus
		imgui.set_next_item_shortcut(imgui.chord(.mod_ctrl, .l))
		p.count('front', imgui.button('front'))
		p.b['front_focused'] = imgui.is_window_focused()
		imgui.end()
	}
	h.run(2, ui)
	assert !p.b['back_focused'] && p.b['front_focused']
	h.press(imgui.chord(.mod_ctrl, .j), ui)
	h.press(imgui.chord(.mod_ctrl, .k), ui)
	h.press(imgui.chord(.mod_ctrl, .l), ui)
	assert !p.b['back_focused'] && p.b['front_focused']
	assert p.n['global'] == 1
	assert p.n['focused'] == 0
	assert p.n['front'] == 1
}

fn test_is_rect_visible() {
	mut h := testing.Harness.new(window_size: imgui.vec2(300, 200))
	defer {
		h.free()
	}
	mut p := &P{}
	h.frame(fn [mut p] (mut h testing.Harness) {
		p.b['here'] = imgui.is_rect_visible(imgui.vec2(10, 10))
		imgui.set_cursor_pos_y(500)
		p.b['below'] = imgui.is_rect_visible(imgui.vec2(10, 10))
		imgui.dummy(imgui.vec2(1, 1))
		p.b['inside'] = imgui.is_rect_visible_rect(imgui.vec2(10, 10), imgui.vec2(50, 50))
		p.b['partly'] = imgui.is_rect_visible_rect(imgui.vec2(250, 150), imgui.vec2(400, 400))
		p.b['outside'] = imgui.is_rect_visible_rect(imgui.vec2(400, 10), imgui.vec2(500, 50))
	})
	assert p.b['here']
	assert !p.b['below']
	assert p.b['inside']
	assert p.b['partly']
	assert !p.b['outside']
}

// ---- popups and tooltips

fn test_open_popup_id_and_on_item_click() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &P{}
	ui := fn [mut p] (mut h testing.Harness) {
		if p.frame == 1 {
			imgui.open_popup_id(imgui.get_id('by_id'))
		}
		p.b['by_id${p.frame}'] = imgui.begin_popup('by_id')
		if p.b['by_id${p.frame}'] {
			imgui.end_popup()
		}
		imgui.button('right')
		h.record('right')
		imgui.open_popup_on_item_click(id: 'menu')
		imgui.button('left')
		h.record('left')
		imgui.open_popup_on_item_click(id: 'left_menu', flags: imgui.popup_flags_mouse_button_left)
		p.b['menu'] = imgui.begin_popup('menu')
		if p.b['menu'] {
			imgui.end_popup()
		}
		p.b['left_menu'] = imgui.begin_popup('left_menu')
		if p.b['left_menu'] {
			imgui.end_popup()
		}
		// No id: the popup's id is the last item's, which begin_popup_context_item('')
		// uses too (it opens on its own only with the right button).
		imgui.button('ctx')
		h.record('ctx')
		imgui.open_popup_on_item_click(flags: imgui.popup_flags_mouse_button_left)
		p.b['ctx_open'] = C.igIsPopupOpen_ID(imgui.item_id(), unsafe { imgui.PopupFlags(0) })
		p.b['ctx'] = imgui.begin_popup_context_item('')
		if p.b['ctx'] {
			imgui.end_popup()
		}
		p.frame++
	}
	h.run(3, ui)
	assert !p.b['by_id0'] && p.b['by_id1'] && p.b['by_id2']
	away := imgui.vec2(700, 500)
	h.click(away, ui) // closes it
	assert !p.b['menu'] && !p.b['left_menu']
	h.click_item('right', ui) // a left click does not open the right-click menu
	assert !p.b['menu']
	h.click_item('right', ui, button: .right)
	assert p.b['menu'] // opened on release
	assert !p.b['left_menu']
	h.click(away, ui)
	assert !p.b['menu']
	h.click_item('left', ui)
	assert p.b['left_menu'] && !p.b['menu']
	assert !p.b['ctx'] && !p.b['ctx_open']
	h.click(away, ui)
	h.click_item('ctx', ui)
	assert p.b['ctx'] && p.b['ctx_open']
	assert !p.b['left_menu'] && !p.b['menu']
}

// open_popup_id passes its flags: with .no_open_over_existing_popup it does nothing while
// another popup is open.
fn test_open_popup_id_flags() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &P{}
	ui := fn [mut p] (mut h testing.Harness) {
		f := p.frame
		if f == 1 {
			imgui.open_popup('first')
		}
		if f == 3 {
			imgui.open_popup_id(imgui.get_id('second'), flags: .no_open_over_existing_popup)
		}
		if f == 5 {
			imgui.open_popup_id(imgui.get_id('second'))
		}
		p.b['first${f}'] = imgui.begin_popup('first')
		if p.b['first${f}'] {
			imgui.end_popup()
		}
		p.b['second${f}'] = imgui.begin_popup('second')
		if p.b['second${f}'] {
			imgui.end_popup()
		}
		p.frame++
	}
	h.run(7, ui)
	assert p.b['first2'] && !p.b['second2']
	assert p.b['first4'] && !p.b['second4']
	// without the flag it replaces the open popup
	assert p.b['second6'] && !p.b['first6']
}

fn test_begin_popup_context_void() {
	mut h := testing.Harness.new(window: false)
	defer {
		h.free()
	}
	mut p := &P{}
	ui := fn [mut p] (mut h testing.Harness) {
		imgui.set_next_window_pos(imgui.vec2(0, 0), .always, imgui.vec2(0, 0))
		imgui.set_next_window_size(imgui.vec2(200, 200), .always)
		imgui.begin('w')
		imgui.end()
		p.b['void'] = imgui.begin_popup_context_void()
		if p.b['void'] {
			imgui.end_popup()
		}
		p.b['void_context'] = imgui.is_popup_open('void_context') // the default id
		p.b['mid'] = imgui.begin_popup_context_void(
			id:    'mid'
			flags: imgui.popup_flags_mouse_button_middle
		)
		if p.b['mid'] {
			imgui.end_popup()
		}
	}
	h.frame(ui)
	h.click(imgui.vec2(100, 100), ui, button: .right) // in the window: nothing
	assert !p.b['void']
	assert !p.b['void_context']
	h.click(imgui.vec2(500, 400), ui, button: .right)
	assert p.b['void'] && !p.b['mid']
	assert p.b['void_context']
	h.frame(ui)
	assert p.b['void'] // stays open
	h.click(imgui.vec2(10, 10), ui) // closes it
	assert !p.b['void']
	h.click(imgui.vec2(500, 400), ui, button: .middle)
	assert p.b['mid'] && !p.b['void']
}

fn test_set_tooltip_is_not_a_format() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	// drawn as a format, this would read arguments that are not there
	s := '100% %s %n %d'
	mut p := &P{}
	h.run(2, fn [mut p, s] (mut h testing.Harness) {
		imgui.set_tooltip(s)
		p.f['width'] = imgui.calc_text_size(s, -1).x
	})
	tip := C.igFindWindowByName(c'##Tooltip_00')
	assert tip != unsafe { nil }
	assert tip.Active && !tip.Hidden
	assert tip.ContentSize.x == p.f['width']
	// A second tooltip in a frame replaces the first: Dear ImGui hides the first window
	// and draws a new one.
	h.run(2, fn (mut h testing.Harness) {
		imgui.set_tooltip('replaced by the next one')
		imgui.set_tooltip('%s')
	})
	tip1 := C.igFindWindowByName(c'##Tooltip_01')
	assert tip1 != unsafe { nil }
	assert tip1.Active && !tip1.Hidden
	assert tip1.ContentSize.x == imgui.calc_text_size('%s', -1).x
	assert tip.Hidden
}

// ---- tables and tabs

fn test_table_queries() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &P{}
	ui := fn [mut p] (mut h testing.Harness) {
		p.i['outside_col'] = imgui.table_column_index()
		p.i['outside_row'] = imgui.table_row_index()
		p.i['outside_count'] = imgui.table_column_count()
		p.i['outside_hovered'] = imgui.table_hovered_column()
		if imgui.begin_table('t', 3,
			flags:      imgui.table_flags_borders | .hideable
			outer_size: imgui.vec2(600, 0)
		) {
			imgui.table_setup_column('Alpha')
			imgui.table_setup_column('Beta')
			imgui.table_setup_column('')
			p.i['count'] = imgui.table_column_count()
			// headers by hand
			imgui.table_next_row(flags: .headers)
			for i in 0 .. 3 {
				imgui.table_set_column_index(i)
				name := imgui.table_column_name()
				imgui.table_header(name)
				h.record('header${i}')
				p.u['header_id${i}'] = imgui.get_id(name)
			}
			p.i['header_row'] = imgui.table_row_index()
			for row in 0 .. 2 {
				imgui.table_next_row()
				for col in 0 .. 3 {
					imgui.table_next_column()
					imgui.text('r${row}c${col}')
					h.record('r${row}c${col}')
					p.i['col${row}${col}'] = imgui.table_column_index()
					p.i['row${row}${col}'] = imgui.table_row_index()
				}
			}
			p.s['name1'] = imgui.table_column_name(column_n: 1)
			p.s['name2'] = imgui.table_column_name(column_n: 2)
			p.u['flags0'] = u32(imgui.table_column_flags(column_n: 0))
			p.u['flags1'] = u32(imgui.table_column_flags(column_n: 1))
			p.u['flags2'] = u32(imgui.table_column_flags(column_n: 2))
			p.u['current'] = u32(imgui.table_column_flags())
			p.i['hovered'] = imgui.table_hovered_column()
			if p.frame == 1 {
				imgui.table_set_column_enabled(1, false)
			}
			if p.frame == 3 {
				imgui.table_set_column_enabled(1, true)
			}
			imgui.end_table()
		}
		p.frame++
	}
	h.mouse_move(imgui.vec2(700, 500))
	h.frame(ui)
	assert p.i['outside_col'] == 0 && p.i['outside_row'] == 0
	assert p.i['outside_count'] == 0 && p.i['outside_hovered'] == -1
	assert p.i['count'] == 3
	assert p.i['header_row'] == 0
	assert p.i['col01'] == 1 && p.i['col12'] == 2
	assert p.i['row00'] == 1 && p.i['row12'] == 2
	assert p.s['name1'] == 'Beta'
	assert p.s['name2'] == ''
	f0 := unsafe { imgui.TableColumnFlags(p.u['flags0']) }
	assert f0.all(.is_enabled | .is_visible)
	assert !f0.has(.is_hovered)
	assert p.u['current'] == p.u['flags2'] // the last cell is in column 2
	assert p.i['hovered'] == -1
	// each header is an item with its label's id
	for i in 0 .. 3 {
		assert h.item('header${i}').id == p.u['header_id${i}']
	}
	assert p.u['header_id0'] != p.u['header_id1']
	// the headers are laid out side by side
	assert h.item('header0').max.x <= h.item('header1').min.x
	// hovering a cell
	h.mouse_move(h.item('r1c1').center())
	h.frame(ui)
	assert p.i['hovered'] == 1
	assert unsafe { imgui.TableColumnFlags(p.u['flags1']) }.has(.is_hovered)
	// disabling a column hides it
	h.frame(ui) // frame 1: disable
	h.frame(ui)
	assert !unsafe { imgui.TableColumnFlags(p.u['flags1']) }.has(.is_enabled)
	h.frame(ui) // frame 3: enable
	h.frame(ui)
	assert unsafe { imgui.TableColumnFlags(p.u['flags1']) }.has(.is_enabled)
}

fn test_table_angled_headers_and_bg_color() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &P{}
	ui := fn [mut p] (mut h testing.Harness) {
		if imgui.begin_table('t', 3) {
			imgui.table_setup_column('name')
			imgui.table_setup_column('angled one', flags: .angled_header | .width_fixed)
			imgui.table_setup_column('angled two', flags: .angled_header | .width_fixed)
			p.i['angled_row'] = imgui.table_row_index()
			imgui.table_angled_headers_row()
			imgui.table_headers_row()
			p.i['header_row'] = imgui.table_row_index()
			p.f['header_y'] = imgui.item_rect_min().y
			imgui.table_next_row()
			p.i['first_row'] = imgui.table_row_index()
			imgui.table_set_bg_color(.row_bg0, imgui.rgba(0, 0, 255, 255).u32())
			imgui.table_set_bg_color(.cell_bg, imgui.rgba(255, 0, 0, 255).u32(), column_n: 1)
			imgui.table_next_column()
			p.f['cell_x'] = imgui.cursor_screen_pos().x
			imgui.text('a')
			imgui.table_next_column()
			imgui.table_set_bg_color(.cell_bg, imgui.rgba(0, 255, 0, 255).u32())
			imgui.text('b')
			imgui.end_table()
		}
	}
	h.run(2, ui)
	pad := imgui.Vec2.from_c(imgui.style().WindowPadding)
	// The angled header row comes first, taller than a line of text.
	// (before the first row the index is -1; the angled headers are row 0)
	assert p.i['angled_row'] == -1 && p.i['header_row'] == 1
	assert p.f['header_y'] > pad.y + 2 * imgui.text_line_height_with_spacing()
	assert p.i['first_row'] == 2
	// One rectangle (4 vertices) for the row and one for the cell set later.
	assert vertices_with(imgui.rgba(0, 0, 255, 255).u32()) == 4
	assert vertices_with(imgui.rgba(0, 255, 0, 255).u32()) == 4
	assert vertices_with(imgui.rgba(255, 0, 0, 255).u32()) == 0 // replaced by green
}

fn test_set_tab_item_closed() {
	for announce in [false, true] {
		mut h := testing.Harness.new()
		mut p := &P{}
		ui := fn [mut p, announce] (mut h testing.Harness) {
			mut shown := 0
			if imgui.begin_tab_bar('tabs', flags: .reorderable) {
				closing := p.frame >= 2
				if closing && announce {
					imgui.set_tab_item_closed('B')
				}
				for name in ['A', 'B', 'C'] {
					if closing && name == 'B' {
						continue
					}
					flags := if p.frame == 0 && name == 'B' {
						imgui.TabItemFlags.set_selected
					} else {
						unsafe { imgui.TabItemFlags(0) }
					}
					if imgui.begin_tab_item(name, flags: flags) {
						shown++
						imgui.end_tab_item()
					}
				}
				imgui.end_tab_bar()
			}
			p.i['shown${p.frame}'] = shown
			p.frame++
		}
		h.run(4, ui)
		h.free()
		assert p.i['shown1'] == 1
		if announce {
			// another tab is shown in the frame B is gone
			assert p.i['shown2'] == 1
		} else {
			// a frame without a tab: the flicker set_tab_item_closed avoids
			assert p.i['shown2'] == 0
		}
		assert p.i['shown3'] == 1
	}
}

// ---- legacy columns

fn test_columns() {
	mut h := testing.Harness.new(window_size: imgui.vec2(616, 400))
	defer {
		h.free()
	}
	mut p := &P{}
	ui := fn [mut p] (mut h testing.Harness) {
		p.i['count_before'] = imgui.columns_count()
		imgui.columns(count: 3, id: 'cols')
		p.i['count'] = imgui.columns_count()
		if p.frame == 1 {
			imgui.set_column_width(0, 100)
			imgui.set_column_offset(2, 400)
		}
		for row in 0 .. 3 {
			for col in 0 .. 3 {
				p.i['index${row}${col}'] = imgui.column_index()
				imgui.text('r${row}c${col}')
				h.record('r${row}c${col}')
				imgui.next_column()
			}
		}
		p.f['w0'] = imgui.column_width(column_index: 0)
		p.f['w1'] = imgui.column_width(column_index: 1)
		p.f['o1'] = imgui.column_offset(column_index: 1)
		p.f['o2'] = imgui.column_offset(column_index: 2)
		p.f['o3'] = imgui.column_offset(column_index: 3)
		p.f['w_current'] = imgui.column_width()
		p.f['o_current'] = imgui.column_offset()
		imgui.columns()
		p.i['count_after'] = imgui.columns_count()
		imgui.columns(count: 2, borders: false)
		imgui.text('x')
		imgui.next_column()
		imgui.text('y')
		imgui.columns()
		p.frame++
	}
	h.frame(ui)
	assert p.i['count_before'] == 1 && p.i['count'] == 3 && p.i['count_after'] == 1
	assert p.i['index00'] == 0 && p.i['index01'] == 1 && p.i['index12'] == 2
	// three equal columns
	total := p.f['o3']
	assert total > 590
	assert near(p.f['w0'], total / 3) && near(p.f['w1'], total / 3)
	assert near(p.f['o1'], total / 3) && near(p.f['o2'], 2 * total / 3)
	// the current column after the last next_column() is column 0 again
	assert p.f['w_current'] == p.f['w0'] && p.f['o_current'] == 0
	assert near(h.item('r0c1').min.x - h.item('r0c0').min.x, total / 3)
	assert h.item('r1c0').min.y > h.item('r0c0').min.y
	h.frame(ui) // set column 0 to 100 wide, column 2 to start at 400
	h.frame(ui)
	assert near(p.f['w0'], 100) && near(p.f['o1'], 100)
	assert near(p.f['w1'], 300) && near(p.f['o2'], 400)
	assert near(h.item('r0c1').min.x - h.item('r0c0').min.x, 100)
	// The user drags the border between columns 1 and 2 by 50 pixels (the harness
	// window is at (0, 0)).
	border := imgui.vec2(p.f['o2'], h.item('r1c0').center().y)
	h.drag(border, border + imgui.vec2(50, 0), ui)
	h.frame(ui)
	assert near(p.f['o2'], 450)
}

// Two column sets with different ids keep their own widths; borders: false has no
// separators to drag.
fn test_columns_ids_and_borders() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &P{}
	ui := fn [mut p] (mut h testing.Harness) {
		f := p.frame
		// both sets have two columns: only the id tells them apart
		imgui.columns(count: 2, id: 'a')
		if f == 1 {
			imgui.set_column_offset(1, 150)
		}
		imgui.text('a0')
		h.record('a0')
		p.u['a_flags'] = u32(C.igGetCurrentWindow().DC.CurrentColumns.Flags)
		p.u['a_id'] = C.igGetCurrentWindow().DC.CurrentColumns.ID
		imgui.next_column()
		imgui.text('a1')
		p.f['a_o1'] = imgui.column_offset(column_index: 1)
		imgui.columns()
		imgui.columns(count: 2, id: 'b', borders: false)
		imgui.text('b0')
		h.record('b0')
		p.u['b_flags'] = u32(C.igGetCurrentWindow().DC.CurrentColumns.Flags)
		p.u['b_id'] = C.igGetCurrentWindow().DC.CurrentColumns.ID
		imgui.next_column()
		imgui.text('b1')
		p.f['b_o1'] = imgui.column_offset(column_index: 1)
		imgui.columns()
		p.frame++
	}
	h.frame(ui)
	half := p.f['b_o1']
	assert half > 300
	assert p.f['a_o1'] == half
	assert p.u['a_id'] != p.u['b_id']
	h.frame(ui) // frame 1: moves a's border
	h.frame(ui)
	assert near(p.f['a_o1'], 150)
	assert p.f['b_o1'] == half
	assert !unsafe { imgui.OldColumnFlags(p.u['a_flags']) }.has(.no_border)
	assert unsafe { imgui.OldColumnFlags(p.u['b_flags']) }.has(.no_border)
	// Dragging where b's border would be does nothing; a's border moves.
	b_border := imgui.vec2(half, h.item('b0').center().y)
	h.drag(b_border, b_border + imgui.vec2(-60, 0), ui)
	h.frame(ui)
	assert p.f['b_o1'] == half
	a_border := imgui.vec2(p.f['a_o1'], h.item('a0').center().y)
	h.drag(a_border, a_border + imgui.vec2(50, 0), ui)
	h.frame(ui)
	assert near(p.f['a_o1'], 200)
	assert p.f['b_o1'] == half
}
