// Tests of the core wrappers (those that existed when coverage became measurable):
// every one is called at least once, with a check of what it did where Dear ImGui
// makes that observable without a window.
module main

import imgui
import imgui.testing

const red = imgui.Vec4{1, 0, 0, 1}

struct Seq {
mut:
	c []imgui.Vec4
	f []f32
}

fn test_context_version_and_frames() {
	mut h := testing.Harness.new(window: false)
	defer {
		h.free()
	}
	assert imgui.version().starts_with('1.92')
	assert imgui.check_version()
	assert imgui.platform_io() != unsafe { nil }
	assert imgui.style() != unsafe { nil }
	h.run(3, fn (mut h testing.Harness) {
		if imgui.begin('w') {
			imgui.text('x')
		}
		imgui.end()
		imgui.show_metrics_window()
		// render() would call it; called early here, render() then skips it
		imgui.end_frame()
	})
	assert imgui.frame_count() == 3
	assert imgui.draw_data().Valid
	assert imgui.draw_data().CmdListsCount > 0
	assert imgui.time() > 0.04 && imgui.time() < 0.06
}

fn test_themes_and_colors() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	imgui.set_theme(.light)
	light := imgui.style_color(.window_bg)
	imgui.set_theme(.dark)
	dark := imgui.style_color(.window_bg)
	assert light.x > dark.x
	imgui.set_theme(.classic)
	assert imgui.style_color(.window_bg) != dark
	// ImU32 is 0xAABBGGRR
	assert red.u32() == u32(0xFF0000FF)
	assert imgui.color_u32(.text) == imgui.style_color(.text).u32()
	assert imgui.color_u32(.text, alpha_mul: 0) & 0xFF000000 == 0
	mut seen := &Seq{}
	h.frame(fn [mut seen] (mut h testing.Harness) {
		imgui.push_style_color(.button, red)
		seen.c << imgui.style_color(.button)
		imgui.pop_style_color()
		seen.c << imgui.style_color(.button)
		imgui.push_style_var(.alpha, 0.5)
		seen.c << imgui.vec4(imgui.style().Alpha, 0, 0, 0)
		imgui.push_style_var_vec2(.item_spacing, imgui.vec2(11, 12))
		seen.c << imgui.vec4(imgui.style().ItemSpacing.x, imgui.style().ItemSpacing.y, 0, 0)
		imgui.pop_style_var(count: 2)
		seen.c << imgui.vec4(imgui.style().Alpha, 0, 0, 0)
	})
	assert seen.c[0] == red
	assert seen.c[1] != red
	assert seen.c[2].x == 0.5
	assert seen.c[3].x == 11 && seen.c[3].y == 12
	assert seen.c[4].x == 1
}

fn test_default_font() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	font := imgui.add_default_font(size_pixels: 20) or { panic('no default font') }
	assert font != unsafe { nil }
	mut size := &Seq{}
	h.frame(fn [mut size, font] (mut h testing.Harness) {
		imgui.push_font(font, 0)
		size.f << imgui.font_size()
		size.f << imgui.text_line_height()
		size.f << imgui.text_line_height_with_spacing()
		imgui.pop_font()
	})
	assert size.f[0] == 20
	assert size.f[1] == 20
	assert size.f[2] > size.f[1]
}

struct Layout {
mut:
	v map[string]imgui.Vec2
	f map[string]f32
	b map[string]bool
	u map[string]u32
}

fn test_layout() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut l := &Layout{}
	h.run(2, fn [mut l] (mut h testing.Harness) {
		l.v['avail'] = imgui.content_region_avail()
		l.v['start'] = imgui.cursor_pos()
		imgui.dummy(imgui.vec2(30, 40))
		h.record('dummy')
		imgui.new_line()
		imgui.separator()
		imgui.spacing()
		imgui.indent(indent_w: 25)
		l.v['indented'] = imgui.cursor_pos()
		imgui.unindent(indent_w: 25)
		imgui.begin_group()
		imgui.button('g1')
		imgui.button('g2')
		imgui.end_group()
		h.record('group')
		imgui.align_text_to_frame_padding()
		imgui.text('aligned')
		imgui.push_item_width(123)
		mut x := f32(0)
		imgui.slider_float('##pushed', &x, 0, 1)
		h.record('pushed')
		imgui.pop_item_width()
		imgui.set_next_item_width(77)
		imgui.slider_float('##next', &x, 0, 1)
		h.record('next')
		imgui.set_cursor_pos(imgui.vec2(300, 300))
		l.v['set'] = imgui.cursor_pos()
		l.v['screen'] = imgui.cursor_screen_pos()
		imgui.set_cursor_screen_pos(imgui.vec2(310, 320))
		l.v['set_screen'] = imgui.cursor_screen_pos()
		imgui.dummy(imgui.vec2(1, 1))
		l.f['frame'] = imgui.frame_height()
		l.f['frame_spacing'] = imgui.frame_height_with_spacing()
		l.v['window_size'] = imgui.window_size()
		l.v['window_pos'] = imgui.window_pos()
	})
	assert l.v['avail'].x > 700 && l.v['avail'].y > 500
	assert h.item('dummy').size() == imgui.vec2(30, 40)
	assert l.v['indented'].x == l.v['start'].x + 25
	g := h.item('group')
	assert g.size().y > 2 * l.f['frame']
	assert h.item('pushed').size().x == 123
	assert h.item('next').size().x == 77
	assert l.v['set'] == imgui.vec2(300, 300)
	assert l.v['screen'] == imgui.vec2(300, 300) // the window is at (0, 0)
	assert l.v['set_screen'] == imgui.vec2(310, 320)
	assert l.f['frame_spacing'] > l.f['frame']
	assert l.v['window_size'] == imgui.vec2(800, 600)
	assert l.v['window_pos'] == imgui.vec2(0, 0)
}

fn test_ids() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut l := &Layout{}
	h.frame(fn [mut l] (mut h testing.Harness) {
		l.u['plain'] = imgui.get_id('x')
		imgui.push_id('row')
		l.u['row'] = imgui.get_id('x')
		imgui.pop_id()
		imgui.push_id_int(7)
		l.u['int'] = imgui.get_id('x')
		imgui.button('x')
		l.u['item'] = testing.last_item().id
		imgui.pop_id()
		l.u['again'] = imgui.get_id('x')
	})
	assert l.u['plain'] == l.u['again']
	assert l.u['plain'] != l.u['row']
	assert l.u['int'] != l.u['row']
	assert l.u['item'] == l.u['int']
}

fn test_text_functions() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut l := &Layout{}
	ui := fn [mut l] (mut h testing.Harness) {
		imgui.text_wrapped_at('wrapped at 100 pixels '.repeat(5), 100)
		h.record('wrapped')
		imgui.push_text_wrap_pos(wrap_local_pos_x: 150)
		imgui.text('pushed wrap '.repeat(5))
		h.record('pushed')
		imgui.pop_text_wrap_pos()
		imgui.separator_text('section %s')
		h.record('separator')
		if imgui.text_link('link %n') {
			l.b['link'] = true
		}
		h.record('link')
		imgui.text_link_open_url('v-imgui', url: 'https://example.invalid/')
		h.record('url')
	}
	h.frame(ui)
	assert h.item('wrapped').size().x <= 100
	assert h.item('wrapped').size().y > imgui.text_line_height() * 2
	assert h.item('pushed').max.x <= 150
	assert h.item('separator').size().x > 0
	assert h.item('url').size().x > 0
	h.click_item('link', ui)
	assert l.b['link']
}

struct Clicks {
mut:
	n     map[string]int
	value bool
	radio int
	sel   bool
}

fn test_buttons_and_toggles() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut c := &Clicks{}
	ui := fn [mut c] (mut h testing.Harness) {
		if imgui.small_button('small') {
			c.n['small']++
		}
		h.record('small')
		if imgui.invisible_button('invisible', imgui.vec2(50, 20)) {
			c.n['invisible']++
		}
		h.record('invisible')
		if imgui.arrow_button('arrow', .right) {
			c.n['arrow']++
		}
		h.record('arrow')
		if imgui.radio_button('radio', c.radio == 1) {
			c.radio = 1
		}
		h.record('radio')
		if imgui.selectable('selectable') {
			c.n['selectable']++
		}
		h.record('selectable')
		imgui.selectable_toggle('toggle', &c.sel)
		h.record('toggle')
		imgui.begin_disabled()
		if imgui.button('disabled') {
			c.n['disabled']++
		}
		h.record('disabled')
		imgui.end_disabled()
		imgui.progress_bar(0.5, size: imgui.vec2(200, 10), overlay: '50 %')
		h.record('progress')
		imgui.bullet()
		h.record('bullet')
	}
	h.frame(ui)
	for name in ['small', 'invisible', 'arrow', 'radio', 'selectable', 'toggle', 'disabled'] {
		h.click_item(name, ui)
	}
	assert c.n['small'] == 1
	assert c.n['invisible'] == 1
	assert c.n['arrow'] == 1
	assert c.radio == 1
	assert c.n['selectable'] == 1
	assert c.sel
	assert c.n['disabled'] == 0
	assert h.item('progress').size() == imgui.vec2(200, 10)
	assert h.item('bullet').size().x > 0
	assert h.overlaps() == []
}

struct Values {
mut:
	f       f32
	i       int
	fi      f32
	ii      int
	col     imgui.Vec4
	changed int
}

fn test_sliders_and_inputs() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut v := &Values{
		col: red
	}
	ui := fn [mut v] (mut h testing.Harness) {
		imgui.set_next_item_width(200)
		imgui.slider_float('##sf', &v.f, 0, 10)
		h.record('sf')
		imgui.set_next_item_width(200)
		imgui.slider_int('##si', &v.i, 0, 100, format: '%d items')
		h.record('si')
		imgui.input_int('ii', &v.ii)
		h.record('ii')
		imgui.input_float('fi', &v.fi)
		h.record('fi')
		if imgui.color_edit4('col', &v.col) {
			v.changed++
		}
	}
	h.frame(ui)
	// clicking a slider sets the value under the mouse
	sf := h.item('sf')
	h.click(imgui.vec2(sf.max.x - 2, sf.center().y), ui)
	assert v.f > 9
	si := h.item('si')
	h.click(imgui.vec2(si.min.x + 2, si.center().y), ui)
	assert v.i < 5
	// typing into the int and float fields
	h.click_item('ii', ui)
	h.press(imgui.chord(.mod_ctrl, .a), ui)
	h.type_text('42', ui)
	h.press(imgui.chord(.enter), ui)
	assert v.ii == 42
	h.click_item('fi', ui)
	h.press(imgui.chord(.mod_ctrl, .a), ui)
	h.type_text('2.5', ui)
	h.press(imgui.chord(.enter), ui)
	assert v.fi == 2.5
	assert v.col == red
	assert v.changed == 0
}

fn test_input_text_multiline() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &InputProbe{
		buf: imgui.TextBuffer.new('a')
	}
	ui := fn [mut p] (mut h testing.Harness) {
		p.changed << imgui.input_text_multiline('##body', mut p.buf, size: imgui.vec2(300, 100))
		h.record('body')
	}
	h.frame(ui)
	assert h.item('body').size() == imgui.vec2(300, 100)
	h.click_item('body', ui)
	h.press(imgui.chord(.mod_ctrl, .end), ui)
	h.type_text('b', ui)
	h.press(imgui.chord(.enter), ui)
	h.type_text('c %s', ui)
	assert p.buf.str() == 'ab\nc %s'
	p.buf.clear()
	assert p.buf.len() == 0
	p.buf.set('xyz')
	assert p.buf.str() == 'xyz'
}

struct InputProbe {
mut:
	buf     imgui.TextBuffer
	changed []bool
}

struct ComboProbe {
mut:
	cur     int
	manual  string = 'b'
	changed int
}

fn test_combo() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &ComboProbe{}
	ui := fn [mut p] (mut h testing.Harness) {
		if imgui.combo('combo', &p.cur, ['a', 'b', 'c']) {
			p.changed++
		}
		if imgui.begin_combo('manual', p.manual) {
			for it in ['a', 'b', 'c'] {
				if imgui.selectable(it, selected: it == p.manual) {
					p.manual = it
				}
				h.record('manual ${it}')
				if it == p.manual {
					imgui.set_item_default_focus()
				}
			}
			imgui.end_combo()
		}
		h.record('manual')
	}
	h.frame(ui)
	assert p.cur == 0
	h.click_item('manual', ui)
	// a popup is positioned on its second frame
	h.frame(ui)
	assert h.has_item('manual c')
	h.click_item('manual c', ui)
	assert p.manual == 'c'
	assert p.changed == 0
}

struct TreeProbe {
mut:
	open   map[string]bool
	frames int
}

fn test_trees_and_headers() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &TreeProbe{}
	ui := fn [mut p] (mut h testing.Harness) {
		p.frames++
		p.open['closed'] = imgui.tree_node('closed')
		if p.open['closed'] {
			imgui.tree_pop()
		}
		imgui.set_next_item_open(true, cond: .always)
		p.open['forced'] = imgui.tree_node_ex('forced', flags: .framed)
		if p.open['forced'] {
			imgui.text('child')
			imgui.tree_pop()
		}
		p.open['header'] = imgui.collapsing_header('header')
		h.record('header')
	}
	h.frame(ui)
	assert !p.open['closed']
	assert p.open['forced']
	assert !p.open['header']
	h.click_item('header', ui)
	h.frame(ui)
	assert p.open['header']
}

struct ItemProbe {
mut:
	log map[string][]bool
}

fn (mut p ItemProbe) add(name string, v bool) {
	p.log[name] << v
}

fn test_item_and_window_queries() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &ItemProbe{}
	mut val := &Values{}
	ui := fn [mut p, mut val] (mut h testing.Harness) {
		imgui.set_next_item_width(200)
		imgui.slider_float('s', &val.f, 0, 1)
		h.record('s')
		p.add('hovered', imgui.is_item_hovered())
		p.add('active', imgui.is_item_active())
		p.add('focused', imgui.is_item_focused())
		p.add('clicked', imgui.is_item_clicked())
		p.add('visible', imgui.is_item_visible())
		p.add('edited', imgui.is_item_edited())
		p.add('after_edit', imgui.is_item_deactivated_after_edit())
		p.add('window_focused', imgui.is_window_focused())
		p.add('window_hovered', imgui.is_window_hovered())
		p.add('mouse_clicked', imgui.is_mouse_clicked(.left))
		p.add('rect', imgui.item_rect_size() == imgui.item_rect_max() - imgui.item_rect_min())
	}
	h.mouse_move(imgui.vec2(-100, -100))
	h.frame(ui)
	h.drag(h.item('s').center(), h.item('s').center() + imgui.vec2(40, 0), ui)
	h.frame(ui)
	assert p.log['window_focused'].all(it) // the only window
	for name in ['hovered', 'active', 'focused', 'clicked', 'edited', 'after_edit', 'window_hovered',
		'mouse_clicked'] {
		assert true in p.log[name], name
		assert p.log[name][0] == false, name
	}
	assert p.log['visible'].all(it)
	assert p.log['rect'].all(it)
	want := h.item('s').center() + imgui.vec2(40, 0)
	got := imgui.mouse_pos()
	assert got.x <= want.x && want.x - got.x < 1 && got.y <= want.y && want.y - got.y < 1
}

struct KeyProbe {
mut:
	pressed int
	down    int
}

fn test_keys() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &KeyProbe{}
	ui := fn [mut p] (mut h testing.Harness) {
		if imgui.is_key_pressed(.f5) {
			p.pressed++
		}
		if imgui.is_key_down(.f5) {
			p.down++
		}
	}
	h.press(imgui.chord(.f5), ui)
	assert p.pressed == 1
	assert p.down == 1
}

struct ScrollProbe {
mut:
	y     []f32
	max_y f32
}

fn test_scrolling() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &ScrollProbe{}
	ui := fn [mut p] (mut h testing.Harness) {
		if imgui.begin_child('list', size: imgui.vec2(200, 100)) {
			if imgui.frame_count() == 1 {
				imgui.set_scroll_y(50)
			}
			for i in 0 .. 100 {
				imgui.text('line ${i}')
				if i == 80 && imgui.frame_count() == 3 {
					imgui.set_scroll_here_y(center_y_ratio: 0)
				}
			}
			p.y << imgui.scroll_y()
			p.max_y = imgui.scroll_max_y()
		}
		imgui.end_child()
	}
	h.run(5, ui)
	assert p.max_y > 1000
	assert p.y[2] == 50
	assert p.y[4] > 50 * 10
}

fn test_clipboard() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	imgui.set_clipboard_text('copied %s')
	assert imgui.clipboard_text() == 'copied %s'
}

struct WindowProbe {
mut:
	open    bool = true
	frames  int
	size    imgui.Vec2
	focused bool
}

fn test_windows() {
	mut h := testing.Harness.new(window: false)
	defer {
		h.free()
	}
	mut p := &WindowProbe{}
	h.run(3, fn [mut p] (mut h testing.Harness) {
		imgui.set_next_window_fullscreen()
		if imgui.begin('full', flags: imgui.fullscreen_window_flags) {
			p.size = imgui.window_size()
		}
		imgui.end()
		imgui.set_next_window_focus()
		if imgui.begin_closable('closable', &p.open) {
			p.frames++
			p.focused = imgui.is_window_focused()
		}
		imgui.end()
	})
	assert p.size == imgui.vec2(800, 600)
	assert p.frames == 3
	assert p.focused
	assert p.open
}

struct PopupState {
mut:
	modal       []bool
	closable    []bool
	context     []bool
	open_after  bool
	modal_open  bool = true
	toggled     bool
	menu_frames int
	main_menu   int
}

fn test_popups_modals_and_menus() {
	mut h := testing.Harness.new(window_flags: .no_title_bar | .menu_bar | .no_saved_settings)
	defer {
		h.free()
	}
	mut s := &PopupState{}
	ui := fn [mut s] (mut h testing.Harness) {
		// the main menu bar covers the test window's menu bar: only on the first frames
		if imgui.frame_count() < 3 && imgui.begin_main_menu_bar() {
			s.main_menu++
			imgui.end_main_menu_bar()
		}
		if imgui.begin_menu_bar() {
			if imgui.begin_menu('File') {
				s.menu_frames++
				imgui.menu_item_toggle('Wrap', &s.toggled)
				h.record('wrap')
				imgui.end_menu()
			}
			h.record('file')
			imgui.end_menu_bar()
		}
		if imgui.frame_count() == 1 {
			imgui.open_popup('modal')
		}
		s.open_after = imgui.is_popup_open('modal')
		if imgui.begin_popup_modal('modal') {
			s.modal << true
			if imgui.frame_count() == 3 {
				imgui.close_current_popup()
			}
			imgui.end_popup()
		}
		if imgui.frame_count() == 5 {
			// Dear ImGui keeps `open` false while the popup is closed
			assert !s.modal_open
			s.modal_open = true
			imgui.open_popup('closable')
		}
		if imgui.begin_popup_modal_closable('closable', &s.modal_open) {
			s.closable << true
			imgui.end_popup()
		}
		if imgui.begin_popup_context_window(id: 'window ctx') {
			s.context << true
			imgui.end_popup()
		}
		if imgui.begin_tab_bar('tabs') {
			mut open := true
			if imgui.begin_tab_item_closable('closable tab', &open) {
				imgui.end_tab_item()
			}
			imgui.tab_item_button('+')
			imgui.end_tab_bar()
		}
		if imgui.begin_table('frozen', 2, flags: .scroll_y, outer_size: imgui.vec2(0, 100)) {
			imgui.table_setup_scroll_freeze(0, 1)
			imgui.table_next_row()
			if imgui.table_set_column_index(1) {
				imgui.text('second column')
			}
			imgui.end_table()
		}
	}
	h.run(4, ui)
	assert s.modal.len == 3 // frames 1, 2 and 3; closed on 3
	assert !s.open_after
	h.run(2, ui) // frame 5 opens the closable modal
	assert s.closable.len >= 1
	s.modal_open = false
	h.run(2, ui)
	n := s.closable.len
	h.frame(ui)
	assert s.closable.len == n
	h.click_item('file', ui)
	assert s.menu_frames > 0
	h.frame(ui)
	h.click_item('wrap', ui)
	assert s.toggled
	h.click(imgui.vec2(400, 400), ui, button: .right)
	assert true in s.context
	assert s.main_menu > 0
}

fn test_tooltips() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut l := &Layout{}
	ui := fn [mut l] (mut h testing.Harness) {
		if imgui.begin_tooltip() {
			imgui.text('always')
			imgui.end_tooltip()
			l.b['always'] = true
		}
		imgui.button('hover me')
		h.record('button')
		if imgui.begin_item_tooltip() {
			imgui.text('item tooltip')
			imgui.end_tooltip()
			l.b['item'] = true
		}
	}
	h.frame(ui)
	assert l.b['always']
	assert !l.b['item']
	h.mouse_move(h.item('button').center())
	h.run(60, ui)
	assert l.b['item']
}
