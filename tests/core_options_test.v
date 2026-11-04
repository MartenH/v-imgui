// Tests of the options that the core wrappers gained when the groups were merged:
// input_int/input_float steps, formats and flags, color_edit4 and invisible_button
// flags, is_popup_open flags, contexts that share a font atlas, and the checks of
// add_font_file, add_font_family and add_default_font that stop Dear ImGui from
// aborting.
module main

import os
import imgui
import imgui.testing

const fonts_dir = os.join_path(os.dir(os.dir(@FILE)), 'build', 'cimgui', 'imgui', 'misc',
	'fonts')

struct LogProbe {
mut:
	text string
}

// logged_frame runs one frame of `ui` with Dear ImGui's logging to a buffer (the
// internal LogToBuffer) and returns the text that was rendered.
fn logged_frame(mut h testing.Harness, ui testing.UiFn) string {
	mut log := &LogProbe{}
	h.frame(fn [ui, mut log] (mut h testing.Harness) {
		C.igLogToBuffer(-1)
		ui(mut h)
		ctx := C.igGetCurrentContext()
		log.text = unsafe { cstring_to_vstring(C.ImGuiTextBuffer_c_str(&ctx.LogBuffer)) }
		C.igLogFinish()
	})
	return log.text
}

struct Numbers {
mut:
	i  int
	ro int = 7
	f  f32
	fs f32
}

// plus_button is the position of the + button of a number field `w` pixels wide that
// was recorded as `r`: the last square of the frame.
fn plus_button(r testing.ItemRect, w f32) imgui.Vec2 {
	fh := imgui.frame_height()
	return imgui.vec2(r.min.x + w - fh / 2, r.center().y)
}

fn test_input_int_and_float_options() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut n := &Numbers{}
	ui := fn [mut n] (mut h testing.Harness) {
		imgui.set_next_item_width(200)
		imgui.input_int('##i', &n.i, step: 5, step_fast: 50)
		h.record('i')
		imgui.set_next_item_width(200)
		imgui.input_int('##ro', &n.ro, flags: .read_only)
		h.record('ro')
		imgui.set_next_item_width(200)
		imgui.input_float('##f', &n.f, step: 0.5, format: '%.2f')
		h.record('f')
		imgui.set_next_item_width(200)
		imgui.input_float('##fs', &n.fs)
		h.record('fs')
	}
	h.frame(ui)
	// the + button steps by `step`, and by `step_fast` with Ctrl held
	h.click(plus_button(h.item('i'), 200), ui)
	assert n.i == 5
	h.key_down(.mod_ctrl)
	h.click(plus_button(h.item('i'), 200), ui)
	h.key_up(.mod_ctrl)
	assert n.i == 55
	h.click(plus_button(h.item('f'), 200), ui)
	assert n.f == 0.5
	// without a step there are no buttons: the field is 200 pixels wide
	h.click(plus_button(h.item('fs'), 200), ui)
	assert n.fs == 0
	// a read-only field ignores typing
	h.click_item('ro', ui)
	h.press(imgui.chord(.mod_ctrl, .a), ui)
	h.type_text('42', ui)
	h.press(imgui.chord(.enter), ui)
	assert n.ro == 7
	// the display format of the float
	n.f = 1.25
	h.press(imgui.chord(.escape), ui)
	text := logged_frame(mut h, ui)
	assert text.contains('1.25'), text
	assert text.contains('0.000'), text
}

struct ColorButtons {
mut:
	col     imgui.Vec4 = imgui.Vec4{1, 0, 0, 1}
	clicked map[string]int
}

fn test_color_edit4_and_invisible_button_flags() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut c := &ColorButtons{}
	ui := fn [mut c] (mut h testing.Harness) {
		imgui.color_edit4('##full', &c.col)
		h.record('full')
		imgui.color_edit4('##square', &c.col, flags: .no_inputs)
		h.record('square')
		if imgui.invisible_button('left', imgui.vec2(40, 20)) {
			c.clicked['left']++
		}
		h.record('left')
		if imgui.invisible_button('right', imgui.vec2(40, 20), flags: .mouse_button_right) {
			c.clicked['right']++
		}
		h.record('right')
	}
	h.frame(ui)
	// without inputs, only the colour square is left
	square := h.item('square').size()
	assert square.x < h.item('full').size().x / 2
	assert square.x == imgui.frame_height()
	h.click_item('left', ui)
	h.click_item('right', ui)
	assert c.clicked['left'] == 1
	assert c.clicked['right'] == 0
	h.click_item('right', ui, button: .right)
	assert c.clicked['right'] == 1
	assert c.col == imgui.Vec4{1, 0, 0, 1}
}

struct PopupProbe {
mut:
	same  bool
	other bool
	any   bool
}

fn test_is_popup_open_flags() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &PopupProbe{}
	h.run(3, fn [mut p] (mut h testing.Harness) {
		if imgui.frame_count() == 1 {
			imgui.open_popup('menu')
		}
		p.same = imgui.is_popup_open('menu')
		p.other = imgui.is_popup_open('other')
		p.any = imgui.is_popup_open('other', flags: .any_popup_id)
		if imgui.begin_popup('menu') {
			imgui.end_popup()
		}
	})
	assert p.same
	assert !p.other
	assert p.any
}

fn test_contexts_share_a_font_atlas() {
	prev := imgui.current_context()
	defer {
		imgui.set_current_context(prev)
	}
	mut a := imgui.FontAtlas.new()
	atlas := a.raw()
	font := atlas.add_font_default_vector() or { panic('no default font') }
	shared := a.share()
	assert shared == atlas
	c1 := imgui.create_context(shared_font_atlas: shared)
	imgui.set_current_context(c1)
	assert imgui.io().Fonts == atlas
	c2 := imgui.create_context(shared_font_atlas: shared)
	imgui.set_current_context(c2)
	assert imgui.io().Fonts == atlas
	assert unsafe { imgui.io().Fonts.Fonts.Data[0] } == font
	assert atlas.RefCount == 2
	// a context without the option has an atlas of its own
	c3 := imgui.create_context()
	imgui.set_current_context(c3)
	assert imgui.io().Fonts != atlas
	imgui.destroy_context(ctx: c3)
	// free() leaves a shared atlas to Dear ImGui, which deletes it with the last context
	a.free()
	assert a.raw() == atlas
	imgui.destroy_context(ctx: c1)
	assert atlas.RefCount == 1
	imgui.destroy_context(ctx: c2)
	a.free()
	assert a.raw() == atlas
}

fn test_add_font_file_refuses_what_dear_imgui_asserts_on() {
	prev := imgui.current_context()
	ctx := imgui.create_context()
	imgui.set_current_context(ctx)
	defer {
		imgui.destroy_context(ctx: ctx)
		imgui.set_current_context(prev)
	}
	path := os.join_path(fonts_dir, 'Cousine-Regular.ttf')
	mut atlas := imgui.io().Fonts
	assert atlas.Fonts.Size == 0
	// nothing to merge into
	if _ := imgui.add_font_file(path, merge_mode: true) {
		assert false, 'merged into no font'
	}
	// glyph advances need a reference size
	if _ := imgui.add_font_file(path, size_pixels: 0, glyph_min_advance_x: 10) {
		assert false, 'advance without a size'
	}
	// a locked atlas
	atlas.Locked = true
	if _ := imgui.add_font_file(path) {
		assert false, 'added to a locked atlas'
	}
	atlas.Locked = false
	assert atlas.Fonts.Size == 0
	// an explicit size cannot merge into a font with an implicit reference size
	atlas.add_font_default_vector() or { panic('no default font') }
	if _ := imgui.add_font_file(path, merge_mode: true, size_pixels: 20) {
		assert false, 'explicit size merged into an implicit one'
	}
	assert atlas.Fonts.Size == 1
	f := imgui.add_font_file(path, size_pixels: 20) or { panic('Cousine not added') }
	assert f.LegacySize == 20
	assert imgui.add_font_file(path, merge_mode: true, size_pixels: 20) or { panic('not merged') } == f
	assert atlas.Fonts.Size == 2
}

// test_font_loading_refuses_a_locked_atlas: Dear ImGui would abort; the font loaders
// return none instead.
fn test_font_loading_refuses_a_locked_atlas() {
	prev := imgui.current_context()
	ctx := imgui.create_context()
	imgui.set_current_context(ctx)
	defer {
		imgui.destroy_context()
		imgui.set_current_context(prev)
	}
	path := os.join_path(fonts_dir, 'Cousine-Regular.ttf')
	mut atlas := imgui.io().Fonts
	atlas.Locked = true
	assert imgui.add_default_font(size_pixels: 13) == none
	assert imgui.add_font_file(path) == none
	assert imgui.add_font_family(path) == none
	assert atlas.add_font_default() == none
	atlas.Locked = false
	assert atlas.fonts().len == 0
	def := imgui.add_default_font(size_pixels: 13) or { panic('no default font') }
	assert def.LegacySize == 13
	// a family that is a file (find_font) loads like add_font_file; an unknown one is none
	cousine := imgui.add_font_family(path, size_pixels: 18) or { panic('no Cousine') }
	assert cousine.LegacySize == 18
	assert imgui.add_font_family('no such font family 1f3a') == none
	assert atlas.fonts() == [def, cousine]
}

// ---- the options of the core wrappers whose C++ parameters have defaults

@[heap]
struct Opts {
mut:
	b   map[string]bool
	n   map[string]int
	f   map[string]f32
	v   map[string]imgui.Vec2
	s   map[string]string
	buf imgui.TextBuffer
	two imgui.TextBuffer
	// values of the drag and slider widgets
	drag   f32 = 1.5
	fast   f32
	slider f32 = 0.25
}

fn test_key_and_mouse_repeat_options() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Opts{}
	ui := fn [mut p] (mut h testing.Harness) {
		if imgui.is_key_pressed(.a) {
			p.n['key']++
		}
		if imgui.is_key_pressed(.a, repeat: false) {
			p.n['key_once']++
		}
		if imgui.is_mouse_clicked(.left) {
			p.n['click']++
		}
		if imgui.is_mouse_clicked(.left, repeat: true) {
			p.n['click_repeat']++
		}
	}
	h.frame(ui)
	h.key_down(.a)
	h.mouse_down(.left)
	h.run(60, ui) // one second: past the key-repeat delay
	h.key_up(.a)
	h.mouse_up(.left)
	h.frame(ui)
	// is_key_pressed repeats by default, is_mouse_clicked does not
	assert p.n['key'] > 3, '${p.n}'
	assert p.n['key_once'] == 1
	assert p.n['click'] == 1
	assert p.n['click_repeat'] > 3, '${p.n}'
}

fn test_calc_text_size_options() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Opts{}
	h.frame(fn [mut p] (mut h testing.Harness) {
		p.v['full'] = imgui.calc_text_size('label##id')
		p.v['hidden'] = imgui.calc_text_size('label##id', hide_text_after_double_hash: true)
		p.v['label'] = imgui.calc_text_size('label')
		p.v['line'] = imgui.calc_text_size('aaa bbb ccc ddd')
		p.v['wrapped'] = imgui.calc_text_size('aaa bbb ccc ddd', wrap_width: 40)
		p.v['no_wrap'] = imgui.calc_text_size('aaa bbb ccc ddd', wrap_width: 0)
	})
	assert p.v['hidden'] == p.v['label']
	assert p.v['full'].x > p.v['label'].x
	assert p.v['wrapped'].y > 2 * p.v['line'].y && p.v['wrapped'].x <= 40, '${p.v}'
	assert p.v['no_wrap'] == p.v['line']
}

fn test_style_colors_into_another_style() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	bg := int(imgui.Col.window_bg)
	dark := imgui.style_color(.window_bg)
	mut st := imgui.Style.new()
	defer {
		st.free()
	}
	// dst: only that style changes
	imgui.style_colors_light(dst: st.raw())
	light := imgui.Vec4.from_c(st.raw().Colors[bg])
	assert light != dark && light.x > 0.8
	assert imgui.style_color(.window_bg) == dark
	imgui.style_colors_classic(dst: st.raw())
	classic := imgui.Vec4.from_c(st.raw().Colors[bg])
	assert classic != light && classic != dark
	imgui.style_colors_dark(dst: st.raw())
	assert imgui.Vec4.from_c(st.raw().Colors[bg]) == dark
	imgui.set_theme(.light, dst: st.raw())
	assert imgui.Vec4.from_c(st.raw().Colors[bg]) == light
	assert imgui.style_color(.window_bg) == dark
	// without dst: the current style
	imgui.style_colors_classic()
	assert imgui.style_color(.window_bg) == classic
	imgui.style_colors_light()
	assert imgui.style_color(.window_bg) == light
	imgui.style_colors_dark()
	assert imgui.style_color(.window_bg) == dark
}

fn test_next_window_options() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Opts{}
	p.v['to'] = imgui.vec2(50, 60)
	ui := fn [mut p] (mut h testing.Harness) {
		// pivot (1, 1): `pos` is the bottom-right corner
		imgui.set_next_window_pos(imgui.vec2(400, 300), pivot: imgui.vec2(1, 1))
		imgui.set_next_window_size(imgui.vec2(100, 50))
		imgui.begin('pivot', flags: .no_saved_settings)
		p.v['pivot_pos'] = imgui.window_pos()
		imgui.end()
		// cond .once: only the first time; the default (.none) is always
		imgui.set_next_window_pos(p.v['to'], cond: .once)
		imgui.set_next_window_size(imgui.vec2(120, 70), cond: .once)
		imgui.begin('once', flags: .no_saved_settings)
		p.v['once_pos'] = imgui.window_pos()
		p.v['once_size'] = imgui.window_size()
		imgui.end()
		imgui.set_next_window_pos(p.v['to'])
		imgui.set_next_window_size(p.v['to'] + imgui.vec2(100, 100))
		imgui.begin('always', flags: .no_saved_settings)
		p.v['always_pos'] = imgui.window_pos()
		p.v['always_size'] = imgui.window_size()
		imgui.end()
	}
	h.run(2, ui)
	assert p.v['pivot_pos'] == imgui.vec2(300, 250)
	assert p.v['once_pos'] == imgui.vec2(50, 60) && p.v['once_size'] == imgui.vec2(120, 70)
	p.v['to'] = imgui.vec2(70, 80)
	h.run(2, ui)
	assert p.v['once_pos'] == imgui.vec2(50, 60) && p.v['once_size'] == imgui.vec2(120, 70)
	assert p.v['always_pos'] == imgui.vec2(70, 80)
	assert p.v['always_size'] == imgui.vec2(170, 180)
}

fn test_pop_counts_indent_and_disabled() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Opts{}
	text := imgui.style_color(.text)
	alpha := imgui.style().Alpha
	ui := fn [mut p] (mut h testing.Harness) {
		imgui.push_style_color(.text, imgui.Vec4{1, 0, 0, 1})
		imgui.push_style_color(.text, imgui.Vec4{0, 1, 0, 1})
		imgui.pop_style_color()
		p.v['one_popped'] = imgui.vec2(imgui.style_color(.text).x, imgui.style_color(.text).y)
		imgui.push_style_color(.text, imgui.Vec4{0, 0, 1, 1})
		imgui.pop_style_color(count: 2)
		imgui.push_style_var(.alpha, 0.5)
		imgui.push_style_var(.alpha, 0.25)
		imgui.pop_style_var()
		p.f['alpha_one_popped'] = imgui.style().Alpha
		imgui.push_style_var(.alpha, 0.1)
		imgui.pop_style_var(count: 2)
		x0 := imgui.cursor_pos_x()
		imgui.indent()
		p.f['indent'] = imgui.cursor_pos_x() - x0
		imgui.unindent()
		imgui.indent(indent_w: 7)
		p.f['indent7'] = imgui.cursor_pos_x() - x0
		imgui.unindent(indent_w: 7)
		p.f['back'] = imgui.cursor_pos_x() - x0
		imgui.begin_disabled(disabled: false)
		if imgui.button('enabled') {
			p.n['enabled']++
		}
		h.record('enabled')
		imgui.end_disabled()
		imgui.begin_disabled()
		if imgui.button('disabled') {
			p.n['disabled']++
		}
		h.record('disabled')
		imgui.end_disabled()
	}
	h.frame(ui)
	assert p.v['one_popped'] == imgui.vec2(1, 0)
	assert imgui.style_color(.text) == text
	assert p.f['alpha_one_popped'] == 0.5
	assert imgui.style().Alpha == alpha
	assert p.f['indent'] == imgui.style().IndentSpacing
	assert p.f['indent7'] == 7
	assert p.f['back'] == 0
	h.click_item('enabled', ui)
	h.click_item('disabled', ui)
	assert p.n['enabled'] == 1
	assert p.n['disabled'] == 0
}

fn test_progress_bar_and_text_wrap_defaults() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Opts{}
	long := 'word '.repeat(100)
	ui := fn [mut p, long] (mut h testing.Harness) {
		p.f['avail'] = imgui.content_region_avail().x
		imgui.progress_bar(0.25)
		h.record('bar')
		imgui.progress_bar(0.5, size: imgui.vec2(100, 0), overlay: 'half')
		h.record('small')
		// default: wrap at the window edge
		imgui.push_text_wrap_pos()
		imgui.text(long)
		h.record('edge')
		imgui.pop_text_wrap_pos()
		imgui.push_text_wrap_pos(wrap_local_pos_x: -1)
		imgui.text(long)
		h.record('none')
		imgui.pop_text_wrap_pos()
	}
	h.frame(ui)
	// the default size is the full width (-FLT_MIN)
	assert h.item('bar').size().x == p.f['avail']
	assert h.item('small').size().x == 100
	assert h.item('edge').max.x <= imgui.vec2(800, 0).x
	assert h.item('edge').size().y > 3 * imgui.text_line_height()
	assert h.item('none').size().x > 800
	// the default overlay is the percentage
	text := logged_frame(mut h, ui)
	assert text.contains('25%'), text
	assert text.contains('half') && !text.contains('50%'), text
}

fn test_begin_menu_and_item_click_options() {
	mut h := testing.Harness.new(window_flags: .menu_bar | .no_title_bar | .no_saved_settings)
	defer {
		h.free()
	}
	mut p := &Opts{}
	ui := fn [mut p] (mut h testing.Harness) {
		if imgui.begin_menu_bar() {
			if imgui.begin_menu('On') {
				p.n['on']++
				imgui.menu_item('x')
				imgui.end_menu()
			}
			h.record('On')
			if imgui.begin_menu('Off', enabled: false) {
				p.n['off']++
				imgui.end_menu()
			}
			h.record('Off')
			imgui.end_menu_bar()
		}
		imgui.button('b')
		h.record('b')
		if imgui.is_item_clicked() {
			p.n['left']++
		}
		if imgui.is_item_clicked(mouse_button: .right) {
			p.n['right']++
		}
	}
	h.frame(ui)
	h.click_item('On', ui)
	h.frame(ui)
	assert p.n['on'] > 0
	h.click_item('Off', ui)
	h.frame(ui)
	assert p.n['off'] == 0
	h.press(imgui.chord(.escape), ui)
	h.click_item('b', ui, button: .right)
	assert p.n['right'] == 1 && p.n['left'] == 0
	h.click_item('b', ui)
	assert p.n['right'] == 1 && p.n['left'] == 1
}

fn test_keyboard_focus_offset() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Opts{}
	ui := fn [mut p] (mut h testing.Harness) {
		if p.b['focus'] {
			imgui.set_keyboard_focus_here(offset: 1)
			p.b['focus'] = false
		}
		imgui.input_text('first', mut p.buf)
		p.b['first'] = imgui.is_item_active()
		imgui.input_text('second', mut p.two)
		p.b['second'] = imgui.is_item_active()
	}
	h.frame(ui)
	p.b['focus'] = true
	h.run(3, ui)
	assert !p.b['first'] && p.b['second']
	h.type_text('xy', ui)
	assert p.two.str() == 'xy' && p.buf.str() == ''
}

fn test_scroll_here_and_clipper_options() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Opts{}
	ui := fn [mut p] (mut h testing.Harness) {
		for name in ['default', 'half', 'top'] {
			if imgui.begin_child(name, size: imgui.vec2(200, 100)) {
				for i in 0 .. 100 {
					imgui.text('line ${i}')
					if i == 50 && imgui.frame_count() == 1 {
						match name {
							'default' { imgui.set_scroll_here_y() }
							'half' { imgui.set_scroll_here_y(center_y_ratio: 0.5) }
							else { imgui.set_scroll_here_y(center_y_ratio: 0) }
						}
					}
				}
				p.f[name] = imgui.scroll_y()
			}
			imgui.end_child()
		}
		if imgui.begin_child('clip', size: imgui.vec2(200, 200)) {
			// items_height known: the first step is every visible row; unknown (the
			// default): the first step measures row 0 alone
			mut known := imgui.ListClipper.new(1000, items_height: 20)
			mut first := true
			for known.step() {
				if first {
					p.n['known_end'] = known.end()
					first = false
				}
				for _ in known.start() .. known.end() {
					imgui.dummy(imgui.vec2(10, 20 - imgui.style().ItemSpacing.y))
				}
			}
			known.free()
			mut measured := imgui.ListClipper.new(1000)
			first = true
			for measured.step() {
				if first {
					p.n['measured_end'] = measured.end()
					first = false
				}
				for _ in measured.start() .. measured.end() {
					imgui.dummy(imgui.vec2(10, 20 - imgui.style().ItemSpacing.y))
				}
			}
			measured.free()
		}
		imgui.end_child()
	}
	h.run(3, ui)
	// ratio 0 puts line 50 at the top: scrolled further than centred
	assert p.f['default'] == p.f['half'] && p.f['default'] < p.f['top'] - 20, '${p.f}'
	assert p.n['measured_end'] == 1
	assert p.n['known_end'] > 5, '${p.n}'
}

// open_in_shell records the url a text_link_open_url opens instead of starting a
// browser (ImGuiPlatformIO::Platform_OpenInShellFn).
fn open_in_shell(_ &C.ImGuiContext, path &char) bool {
	mut p := unsafe { &Opts(imgui.platform_io().Platform_OpenInShellUserData) }
	p.s['url'] = unsafe { cstring_to_vstring(path) }
	return true
}

fn test_link_url_selectable_and_context_popup_defaults() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Opts{}
	mut pio := imgui.platform_io()
	pio.Platform_OpenInShellFn = voidptr(open_in_shell)
	pio.Platform_OpenInShellUserData = voidptr(p)
	ui := fn [mut p] (mut h testing.Harness) {
		imgui.text_link_open_url('https://example.invalid/label')
		h.record('label_url')
		imgui.text_link_open_url('other', url: 'https://example.invalid/other')
		h.record('other_url')
		if imgui.selectable('row') {
			p.n['row']++
		}
		h.record('row')
		// a selected row draws its background (one rectangle: 4 vertices) when not hovered
		dl := imgui.window_draw_list()
		v0 := int(dl.VtxBuffer.Size)
		imgui.selectable('rowA')
		v1 := int(dl.VtxBuffer.Size)
		imgui.selectable('rowB', selected: true)
		p.n['plain_vtx'] = v1 - v0
		p.n['selected_vtx'] = int(dl.VtxBuffer.Size) - v1
		// the window's context popup: right-click on empty space (default id
		// 'window_context')
		p.b['ctx_open'] = imgui.is_popup_open('window_context')
		if imgui.begin_popup_context_window() {
			imgui.text('in the popup')
			imgui.end_popup()
		}
	}
	h.frame(ui)
	h.click_item('label_url', ui)
	assert p.s['url'] == 'https://example.invalid/label'
	h.click_item('other_url', ui)
	assert p.s['url'] == 'https://example.invalid/other'
	h.click_item('row', ui)
	assert p.n['row'] == 1
	h.click(imgui.vec2(400, 500), ui, button: .right)
	h.frame(ui)
	assert p.b['ctx_open']
	assert p.n['selected_vtx'] == p.n['plain_vtx'] + 4, '${p.n}'
}

fn test_drag_and_slider_float_defaults() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Opts{}
	ui := fn [mut p] (mut h testing.Harness) {
		imgui.set_next_item_width(200)
		imgui.drag_float('##drag', &p.drag)
		h.record('drag')
		imgui.set_next_item_width(200)
		imgui.drag_float('##fast', &p.fast, speed: 2, min: 0, max: 30, format: '%.1f units')
		h.record('fast')
		imgui.slider_float('##slider', &p.slider, 0, 1)
	}
	h.frame(ui)
	// '%.3f' by default
	text := logged_frame(mut h, ui)
	assert text.contains('1.500') && text.contains('0.250'), text
	assert text.contains('0.0 units'), text
	// one unit per pixel by default, cfg.speed per pixel, clamped to max
	c := h.item('drag').center()
	h.drag(c, c + imgui.vec2(20, 0), ui)
	assert p.drag == 1.5 + 20, '${p.drag}'
	f := h.item('fast').center()
	h.drag(f, f + imgui.vec2(20, 0), ui)
	assert p.fast == 30, '${p.fast}'
}

@[heap]
struct Multi {
mut:
	f2 [2]f32 = [f32(0.25), 0.5]!
	d2 [2]f32 = [f32(1.5), 2.5]!
	i2 [2]int = [7, 8]!
}

// test_multi_component_default_formats: '%.3f' for the float sliders and drags, '%d' for
// the int ones.
fn test_multi_component_default_formats() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut m := &Multi{}
	ui := fn [mut m] (mut h testing.Harness) {
		imgui.slider_float2('##s2', &m.f2, 0, 1)
		imgui.drag_float2('##d2', &m.d2)
		imgui.slider_int2('##i2', &m.i2, 0, 10)
	}
	text := logged_frame(mut h, ui)
	assert text.contains('0.250') && text.contains('0.500'), text
	assert text.contains('1.500') && text.contains('2.500'), text
	assert text.contains('7') && text.contains('8') && !text.contains('7.0'), text
}
