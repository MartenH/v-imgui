// The demo's tabs that show the rest of the API, one sample per area.
module main

import math
import imgui
import imgui.plot

const fruits = ['apple', 'banana', 'cherry', 'date', 'elderberry', 'fig', 'grape']

// Widgets is the state of the Widgets tab.
struct Widgets {
mut:
	pos       [3]f32 = [f32(1), 2, 3]!
	range     [2]int = [20, 80]!
	angle     f32
	dbl       f64 = math.pi
	level     f32 = 0.5
	bits      int = 1
	choice    int
	history   []f32
	tint      [3]f32     = [f32(0.9), 0.6, 0.2]!
	accent    imgui.Vec4 = imgui.Vec4{0.25, 0.55, 0.95, 1}
	combo     int
	list      int
	selection imgui.SelectionBasicStorage
	filter    imgui.TextFilter
}

fn new_widgets() Widgets {
	return Widgets{
		history:   []f32{len: 90, init: f32(math.sin(f64(index) / 6))}
		selection: imgui.SelectionBasicStorage.new()
		filter:    imgui.TextFilter.new()
	}
}

fn (mut w Widgets) free() {
	w.selection.free()
	w.filter.free()
}

// DragDrop is the state of the drag and drop tab.
struct DragDrop {
mut:
	left  []string = ['apple', 'banana', 'cherry', 'date']
	right []string = ['elderberry', 'fig', 'grape']
}

// InputState is the state of the input tab.
struct InputState {
mut:
	upper   imgui.TextBuffer
	ini_len int
}

// Plots is the state of the plot tab.
struct Plots {
mut:
	x f64 = 0.5
}

// tab_flags selects tab `i` (Issues is 0) when the tour is on: VIMGUI_DEMO_TOUR=1 shows
// every tab in turn, 30 frames each (with VIMGUI_MAX_FRAMES, a smoke test of all tabs).
fn (d &Demo) tab_flags(i int) imgui.TabItemFlags {
	if d.tour && d.frames % 30 == 0 && (d.frames / 30) % 9 == i {
		return .set_selected
	}
	return unsafe { imgui.TabItemFlags(0) }
}

fn (mut d Demo) tabs() {
	if imgui.begin_tab_item('Widgets', flags: d.tab_flags(1)) {
		d.w.values()
		d.w.colors()
		d.w.trees_lists()
		imgui.end_tab_item()
	}
	if imgui.begin_tab_item('Layout', flags: d.tab_flags(2)) {
		layout_tab()
		imgui.end_tab_item()
	}
	if imgui.begin_tab_item('Drawing', flags: d.tab_flags(3)) {
		d.drawing_tab()
		imgui.end_tab_item()
	}
	if imgui.begin_tab_item('Input', flags: d.tab_flags(4)) {
		d.inp.tab()
		imgui.end_tab_item()
	}
	if imgui.begin_tab_item('Fonts', flags: d.tab_flags(5)) {
		fonts_tab()
		imgui.end_tab_item()
	}
	d.docking = false
	if imgui.begin_tab_item('Drag & drop, docking', flags: d.tab_flags(6)) {
		d.docking = true
		d.dnd.tab()
		imgui.text('Windows docked here (drag their tabs out, or back in):')
		d.dock_id = imgui.dock_space(imgui.get_id('demo dock space'), size: imgui.vec2(0, 200))
		imgui.end_tab_item()
	}
	if imgui.begin_tab_item('Plot', flags: d.tab_flags(7)) {
		d.plots.tab()
		imgui.end_tab_item()
	}
}

// ---- values, colours and style, trees and lists

fn (mut w Widgets) values() {
	if !imgui.collapsing_header('Drags, sliders, number fields and plots', flags: .default_open) {
		return
	}
	imgui.drag_float3('position', &w.pos, speed: 0.05, min: -10, max: 10)
	imgui.drag_int_range2('range', &w.range[0], &w.range[1], min: 0, max: 100)
	imgui.slider_int2('range (sliders)', &w.range, 0, 100)
	imgui.slider_angle('angle', &w.angle)
	imgui.input_double('double', &w.dbl, step: 0.1)
	imgui.checkbox_flags('bit 0', &w.bits, 1)
	imgui.same_line()
	imgui.checkbox_flags('bit 1', &w.bits, 2)
	imgui.same_line()
	imgui.value_int('flags', w.bits)
	for i, name in ['one', 'two', 'three'] {
		imgui.radio_button_int(name, &w.choice, i)
		imgui.same_line()
	}
	imgui.new_line()
	imgui.v_slider_float('##level', imgui.vec2(18, 80), &w.level, 0, 1)
	imgui.same_line()
	imgui.plot_lines('##lines', w.history, graph_size: imgui.vec2(240, 80), overlay_text: 'sin')
	imgui.same_line()
	imgui.plot_histogram('##hist', w.history, graph_size: imgui.vec2(240, 80), scale_min: 0)
}

fn (mut w Widgets) colors() {
	if !imgui.collapsing_header('Colours and style') {
		return
	}
	imgui.color_edit3('tint', &w.tint)
	imgui.color_edit4('accent', &w.accent, flags: .alpha_bar)
	imgui.color_button('accent##swatch', w.accent, size: imgui.vec2(60, 20))
	imgui.same_line()
	h, s, v := imgui.color_convert_rgb_to_hsv(w.accent.x, w.accent.y, w.accent.z)
	imgui.text('hsv ${h:.2f} ${s:.2f} ${v:.2f}')
	imgui.set_next_item_width(240)
	imgui.color_picker4('picker', &w.accent, flags: .no_side_preview)
	imgui.show_style_selector('theme')
	imgui.push_style_color_u32(.text, imgui.rgba(255, 180, 0, 255).u32())
	imgui.text('this text uses Col.${imgui.style_color_name(.text)} pushed as a u32')
	imgui.pop_style_color(1)
}

fn (mut w Widgets) trees_lists() {
	if !imgui.collapsing_header('Trees, lists, multi-select and filters') {
		return
	}
	for i in 0 .. 3 {
		if imgui.tree_node_id('node ${i}', 'Node ${i}') {
			imgui.text('child of node ${i}')
			imgui.tree_pop()
		}
	}
	imgui.combo('combo', &w.combo, fruits)
	imgui.list_box('list box', &w.list, fruits, height_in_items: 4)
	imgui.text('Multi-select (Ctrl/Shift+click, drag a box): ${w.selection.size()} selected')
	if imgui.begin_child('##multi', size: imgui.vec2(0, 120), child_flags: .borders) {
		ms := imgui.begin_multi_select(.clear_on_escape | .box_select1d,
			selection_size: w.selection.size()
			items_count:    fruits.len
		)
		w.selection.apply_requests(ms)
		for i, f in fruits {
			imgui.set_next_item_selection_user_data(i)
			imgui.selectable(f, w.selection.contains(u32(i)))
		}
		w.selection.apply_requests(imgui.end_multi_select())
	}
	imgui.end_child()
	w.filter.draw(label: 'filter (inc,-exc)')
	for f in fruits {
		if w.filter.pass_filter(f) {
			imgui.bullet_text(f)
		}
	}
}

// ---- windows, layout, items, popups, tables, columns

fn layout_tab() {
	imgui.text('window ${imgui.window_width():.0f} x ${imgui.window_height():.0f}, cursor x ${imgui.cursor_pos_x():.0f}')
	imgui.button('hover or right-click me')
	if imgui.is_item_hovered() {
		imgui.set_tooltip('item id ${imgui.item_id()}')
	}
	imgui.open_popup_on_item_click(id: 'layout ctx')
	if imgui.begin_popup('layout ctx') {
		imgui.text('a context popup')
		imgui.end_popup()
	}
	imgui.columns(count: 3, id: 'cols')
	for i in 0 .. 6 {
		imgui.text('column ${imgui.column_index()}, cell ${i}')
		imgui.next_column()
	}
	imgui.columns()
	imgui.separator()
	if imgui.begin_table('layout table', 3, flags: imgui.table_flags_borders) {
		for name in ['a', 'b', 'c'] {
			imgui.table_setup_column(name)
		}
		imgui.table_headers_row()
		for row in 0 .. 3 {
			imgui.table_next_row()
			for _ in 0 .. imgui.table_column_count() {
				imgui.table_next_column()
				if (row + imgui.table_column_index()) % 2 == 0 {
					imgui.table_set_bg_color(.cell_bg, imgui.rgba(60, 90, 140, 120).u32())
				}
				imgui.text('${row},${imgui.table_column_index()}')
			}
		}
		imgui.end_table()
	}
	imgui.set_next_window_bg_alpha(0.5)
	if imgui.begin_child('scrolling',
		size:         imgui.vec2(0, 80)
		child_flags:  .borders
		window_flags: .horizontal_scrollbar
	) {
		imgui.text('a wide line that scrolls horizontally: ' + 'v-imgui '.repeat(30))
		imgui.text('scroll x ${imgui.scroll_x():.0f} of ${imgui.scroll_max_x():.0f}')
	}
	imgui.end_child()
}

// ---- custom drawing and textures

// checkerboard returns `n` x `n` RGBA pixels in 8x8 squares.
fn checkerboard(n int) []u8 {
	mut px := []u8{len: n * n * 4}
	for y in 0 .. n {
		for x in 0 .. n {
			c := if (x / 8 + y / 8) % 2 == 0 { u8(230) } else { u8(60) }
			i := (y * n + x) * 4
			px[i] = c
			px[i + 1] = c / 2 + 60
			px[i + 2] = 255 - c
			px[i + 3] = 255
		}
	}
	return px
}

fn (mut d Demo) drawing_tab() {
	dl := imgui.window_draw_list()
	p := imgui.cursor_screen_pos()
	dl.add_rect_filled(p, p + imgui.vec2(320, 160), imgui.rgba(30, 34, 48, 255).u32(), rounding: 8)
	dl.add_circle_filled(p + imgui.vec2(60, 80), 40, imgui.rgba(255, 120, 60, 255).u32())
	dl.add_bezier_cubic(p + imgui.vec2(110, 140), p + imgui.vec2(160, 0), p + imgui.vec2(220, 160),
		p + imgui.vec2(300, 20), imgui.rgba(80, 200, 255, 255).u32(), 3)
	dl.add_ngon(p + imgui.vec2(260, 110), 30, imgui.rgba(120, 255, 120, 255).u32(), 6,
		thickness: 2
	)
	dl.add_text(p + imgui.vec2(110, 8), imgui.rgba(255, 255, 255, 255).u32(), 'drawn with ImDrawList')
	imgui.dummy(imgui.vec2(320, 165))
	if d.tex.id != 0 {
		imgui.text('An OpenGL texture made by App.create_texture:')
		imgui.image(d.tex.ref(), imgui.vec2(128, 128))
		imgui.same_line()
		if imgui.image_button('tex button', d.tex.ref(), imgui.vec2(48, 48)) {
			d.status = 'image button clicked'
		}
	}
}

// ---- mouse, keyboard, input callbacks, settings and logging

// upper_case is an input text callback that turns typed letters into capitals.
fn upper_case(mut data C.ImGuiInputTextCallbackData) i32 {
	if data.EventFlag.has(.callback_char_filter) && data.EventChar >= `a`
		&& data.EventChar <= `z` {
		data.EventChar -= 32
	}
	return 0
}

fn (mut s InputState) tab() {
	m := imgui.mouse_pos()
	imgui.text('mouse ${m.x:.0f}, ${m.y:.0f}; left button down: ${imgui.is_mouse_down(.left)}')
	if imgui.is_mouse_dragging(.left) {
		delta := imgui.mouse_drag_delta()
		imgui.text('dragging by ${delta.x:.0f}, ${delta.y:.0f}')
	} else {
		imgui.text('drag anywhere with the left button')
	}
	mut down := []string{}
	for k in [imgui.Key.space, .enter, .escape, .left_arrow, .right_arrow, .up_arrow, .down_arrow,
		.mod_ctrl, .mod_shift] {
		if imgui.is_key_down(k) {
			down << imgui.key_name(k)
		}
	}
	imgui.text('keys down: ${down.join(', ')}')
	imgui.input_text('upper case', mut s.upper, flags: .callback_char_filter, callback: upper_case)
	if imgui.button('Save the window layout to memory') {
		s.ini_len = imgui.save_ini_settings_to_memory().len
	}
	imgui.same_line()
	imgui.text('${s.ini_len} bytes')
	if imgui.button('Copy this tab as text') {
		imgui.log_to_clipboard()
		imgui.log_text('v-imgui demo, input tab\n')
		imgui.log_finish()
	}
}

// ---- fonts

fn fonts_tab() {
	atlas := imgui.io().Fonts
	imgui.text('${atlas.Fonts.Size} fonts in the atlas:')
	for i in 0 .. int(atlas.Fonts.Size) {
		f := unsafe { atlas.Fonts.Data[i] }
		imgui.bullet_text(f.debug_name())
	}
	imgui.show_font_selector('font')
	f := imgui.font()
	size, _ := f.calc_text_size_a(imgui.font_size(), math.max_f32, 0, 'Hello, world')
	imgui.text("'Hello, world' is ${size.x:.0f} x ${size.y:.0f} pixels in ${f.debug_name()}")
	imgui.text('has a glyph for é: ${f.is_glyph_in_font(`é`)}, for 漢: ${f.is_glyph_in_font(`漢`)}')
}

// ---- drag and drop, docking and viewports

fn (mut dd DragDrop) list(id string, mut items []string, mut other []string) {
	if imgui.begin_child(id, size: imgui.vec2(200, 160), child_flags: .borders) {
		for i, name in items {
			imgui.selectable(name, false)
			if imgui.begin_drag_drop_source() {
				imgui.set_drag_drop_payload_value('DEMO_ITEM_${id}', i)
				imgui.text('moving ${name}')
				imgui.end_drag_drop_source()
			}
		}
	}
	imgui.end_child()
	// a drop from the other list moves the item here
	other_id := if id == 'left' { 'right' } else { 'left' }
	if imgui.begin_drag_drop_target() {
		if payload := imgui.accept_drag_drop_payload('DEMO_ITEM_${other_id}') {
			if i := payload.value[int]() {
				if i >= 0 && i < other.len {
					items << other[i]
					other.delete(i)
				}
			}
		}
		imgui.end_drag_drop_target()
	}
}

fn (mut dd DragDrop) tab() {
	imgui.text('Drag items between the lists:')
	dd.list('left', mut dd.left, mut dd.right)
	imgui.same_line()
	dd.list('right', mut dd.right, mut dd.left)
	vp := imgui.window_viewport()
	imgui.text('viewport ${vp.debug_name()}: ${vp.size().x:.0f} x ${vp.size().y:.0f}')
}

// dock_windows draws the windows that start docked in the dock space of the docking tab.
fn (mut d Demo) dock_windows() {
	for name in ['Notes', 'Log'] {
		imgui.set_next_window_dock_id(d.dock_id, cond: .first_use_ever)
		if imgui.begin(name) {
			imgui.text('${name}: docked: ${imgui.is_window_docked()}, dock id ${imgui.window_dock_id()}')
		}
		imgui.end()
	}
}

// ---- ImPlot

fn (mut p Plots) tab() {
	if plot.begin_plot('Waves', size: imgui.vec2(-1, 240)) {
		plot.setup_axes('x', 'y')
		xs := []f64{len: 200, init: f64(index) / 20}
		plot.plot_line_xy('sin', xs, xs.map(math.sin(it)), line_weight: 2)
		plot.plot_scatter_xy('cos', xs, xs.map(math.cos(it)), stride: 8 * int(sizeof(f64)))
		plot.drag_line_x(1, &p.x, imgui.rgba(255, 200, 0, 255))
		plot.end_plot()
	}
	if plot.begin_plot('Bars', size: imgui.vec2(-1, 200)) {
		plot.setup_axis_ticks(.x1, [0.0, 1, 2], labels: ['a', 'b', 'c'])
		plot.plot_bars('count', [i32(3), 7, 5], bar_size: 0.6)
		plot.end_plot()
	}
}
