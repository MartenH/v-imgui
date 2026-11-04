// Headless frame tests: a Dear ImGui context with no window and the null renderer.
// Input is injected through ImGuiIO's event queue, exactly as a platform backend does.
module main

import imgui
import os

const dt = f32(1.0 / 60.0)

struct Headless {
	ctx &C.ImGuiContext
	nb  imgui.NullBackend
}

fn Headless.new() Headless {
	ctx := imgui.create_context()
	mut io := imgui.io()
	io.DisplaySize = C.ImVec2_c{800, 600}
	io.DeltaTime = dt
	io.IniFilename = unsafe { nil }
	// The null renderer sets ImGuiBackendFlags_RendererHasTextures and accepts the
	// 1.92 dynamic font atlas textures, so fonts work without a GPU.
	nb := imgui.NullBackend.init()
	return Headless{ctx, nb}
}

fn (h Headless) close() {
	h.nb.shutdown()
	imgui.destroy_context(h.ctx)
}

// frame runs one complete frame; `ui` draws inside a fixed window at (0,0).
fn (h Headless) frame(ui fn ()) {
	mut io := imgui.io()
	io.DeltaTime = dt
	imgui.new_frame()
	imgui.set_next_window_pos(imgui.vec2(0, 0), .always, imgui.vec2(0, 0))
	imgui.set_next_window_size(imgui.vec2(500, 400), .always)
	imgui.begin('test', flags: .no_title_bar | .no_move | .no_resize | .no_saved_settings)
	ui()
	imgui.end()
	imgui.render()
	h.nb.render()
}

fn mouse_pos(x f32, y f32) {
	C.ImGuiIO_AddMousePosEvent(imgui.io(), x, y)
}

fn mouse_button(down bool) {
	C.ImGuiIO_AddMouseButtonEvent(imgui.io(), 0, down)
}

struct ButtonProbe {
mut:
	results []bool
	min     imgui.Vec2
	max     imgui.Vec2
}

fn test_button_click_registers_on_release() {
	h := Headless.new()
	defer {
		h.close()
	}
	mut p := &ButtonProbe{}
	draw := fn [mut p] () {
		p.results << imgui.button('Press me', size: imgui.vec2(120, 40))
		p.min = imgui.item_rect_min()
		p.max = imgui.item_rect_max()
	}
	mouse_pos(-100, -100)
	h.frame(draw) // 0: lays the button out, mouse elsewhere
	cx := (p.min.x + p.max.x) / 2
	cy := (p.min.y + p.max.y) / 2
	assert p.max.x - p.min.x == 120
	mouse_pos(cx, cy)
	h.frame(draw) // 1: hovered
	mouse_button(true)
	h.frame(draw) // 2: pressed
	h.frame(draw) // 3: still held
	mouse_button(false)
	h.frame(draw) // 4: released over the button -> clicked
	h.frame(draw) // 5: nothing
	assert p.results == [false, false, false, false, true, false]
}

fn test_release_outside_does_not_click() {
	h := Headless.new()
	defer {
		h.close()
	}
	mut p := &ButtonProbe{}
	draw := fn [mut p] () {
		p.results << imgui.button('Press me', size: imgui.vec2(120, 40))
		p.min = imgui.item_rect_min()
		p.max = imgui.item_rect_max()
	}
	mouse_pos(-100, -100)
	h.frame(draw)
	mouse_pos(p.min.x + 5, p.min.y + 5)
	h.frame(draw)
	mouse_button(true)
	h.frame(draw)
	mouse_pos(p.max.x + 200, p.max.y + 200)
	h.frame(draw)
	mouse_button(false)
	h.frame(draw)
	assert true !in p.results
}

struct CheckProbe {
mut:
	value   bool
	changed []bool
	center  imgui.Vec2
}

fn test_checkbox_toggles_bool() {
	h := Headless.new()
	defer {
		h.close()
	}
	mut p := &CheckProbe{}
	draw := fn [mut p] () {
		p.changed << imgui.checkbox('Enabled', &p.value)
		mn := imgui.item_rect_min()
		p.center = imgui.vec2(mn.x + 5, mn.y + 5)
	}
	mouse_pos(-100, -100)
	h.frame(draw)
	mouse_pos(p.center.x, p.center.y)
	h.frame(draw)
	mouse_button(true)
	h.frame(draw)
	mouse_button(false)
	h.frame(draw)
	h.frame(draw)
	assert p.value
	assert p.changed == [false, false, false, true, false]
}

struct InputProbe {
mut:
	buf     imgui.TextBuffer
	changed []bool
}

fn test_input_text_receives_characters() {
	h := Headless.new()
	defer {
		h.close()
	}
	mut p := &InputProbe{
		buf: imgui.TextBuffer.new('')
	}
	draw := fn [mut p] () {
		if imgui.frame_count() <= 1 {
			imgui.set_keyboard_focus_here(0)
		}
		p.changed << imgui.input_text('Title', mut p.buf)
	}
	h.frame(draw) // 0: focus requested
	h.frame(draw) // 1: field active
	// '%s %n' would crash a format-string API; here it is just text.
	C.ImGuiIO_AddInputCharactersUTF8(imgui.io(), c'Hi %s %n')
	h.frame(draw)
	assert p.buf.str() == 'Hi %s %n'
	assert p.changed.last()
	// Longer than the buffer: the resize callback grows the V-owned buffer.
	long := 'x'.repeat(1000)
	C.ImGuiIO_AddInputCharactersUTF8(imgui.io(), &char(long.str))
	h.frame(draw)
	assert p.buf.str() == 'Hi %s %n' + long
	assert p.buf.len() == 1008
	// Backspace removes one character.
	C.ImGuiIO_AddKeyEvent(imgui.io(), .backspace, true)
	h.frame(draw)
	C.ImGuiIO_AddKeyEvent(imgui.io(), .backspace, false)
	h.frame(draw)
	assert p.buf.len() == 1007
}

fn test_text_is_never_a_format_string() {
	h := Headless.new()
	defer {
		h.close()
	}
	h.frame(fn () {
		imgui.text('100% %s %n %x')
		imgui.text_wrapped('%n%n%n%n wrapped '.repeat(20))
		imgui.text_colored(imgui.hex(0xff8800, false), '%s')
		imgui.text_disabled('%d')
		imgui.label_text('label %s', '%n value')
		imgui.bullet_text('%n')
		imgui.set_item_tooltip('%n')
	})
	size := imgui.calc_text_size('100% %s', 0)
	assert size.x > 0
}

struct LayoutProbe {
mut:
	tab_visible bool
	rows        int
	cells       int
	popup_open  bool
	menu_ok     bool
	sort        []imgui.SortSpec
	clipped     int
}

fn test_tables_tabs_popups_and_clipper() {
	h := Headless.new()
	defer {
		h.close()
	}
	mut p := &LayoutProbe{}
	items := []string{len: 1000, init: 'row ${index}'}
	draw := fn [mut p, items] () {
		if imgui.begin_tab_bar('tabs') {
			if imgui.begin_tab_item('Issues') {
				p.tab_visible = true
				if imgui.begin_table('t', 3, flags: imgui.table_flags_borders | .sortable | .row_bg) {
					imgui.table_setup_column('#', user_id: 1)
					imgui.table_setup_column('Title', flags: .width_stretch, user_id: 2)
					imgui.table_setup_column('State', user_id: 3)
					imgui.table_headers_row()
					if specs := imgui.table_sort_specs() {
						p.sort = specs
					}
					for i in 0 .. 3 {
						imgui.table_next_row()
						p.rows++
						for c in 0 .. 3 {
							if imgui.table_next_column() {
								p.cells++
								imgui.text('${i}:${c}')
							}
						}
					}
					imgui.end_table()
				}
				imgui.end_tab_item()
			}
			if imgui.begin_tab_item('Pull requests') {
				imgui.end_tab_item()
			}
			imgui.end_tab_bar()
		}
		if imgui.frame_count() == 1 {
			imgui.open_popup('menu')
		}
		if imgui.begin_popup('menu') {
			p.popup_open = true
			p.menu_ok = !imgui.menu_item('Close issue', shortcut: 'Ctrl+W')
			imgui.end_popup()
		}
		if imgui.begin_child('list', size: imgui.vec2(0, 100)) {
			mut clip := imgui.ListClipper.new(items.len, 0)
			for clip.step() {
				for i in clip.start() .. clip.end() {
					imgui.text(items[i])
					p.clipped++
				}
			}
			clip.free()
		}
		imgui.end_child()
	}
	h.frame(draw)
	h.frame(draw)
	h.frame(draw)
	assert p.tab_visible
	assert p.rows == 9
	assert p.cells == 27
	assert p.popup_open
	assert p.menu_ok
	assert p.sort.len == 1 // the first sortable column, ascending by default
	assert p.sort[0].user_id == 1
	assert p.sort[0].ascending
	// Only the visible part of the 1000 rows was laid out.
	assert p.clipped > 0 && p.clipped < 100
}

fn test_flags_combine_and_chords() {
	f := imgui.WindowFlags.no_title_bar | .no_resize
	assert u32(f) == 3
	assert f.has(.no_resize)
	assert u32(imgui.window_flags_no_decoration) == 1 | 2 | 8 | 32
	assert imgui.chord(.mod_ctrl, .s) == i32(imgui.Key.mod_ctrl) | i32(imgui.Key.s)
	assert int(imgui.Col.text) == 0
	assert int(imgui.Dir.none) == -1
}

fn test_freetype_font_and_bitfield_accessors() {
	h := Headless.new()
	defer {
		h.close()
	}
	imgui.use_freetype()
	path := imgui.find_font('sans-serif')
	if path == '' {
		eprintln('no sans-serif font installed; skipping')
		return
	}
	font := imgui.add_font_file(path, size: 16) or { panic('cannot load ${path}') }
	imgui.set_default_font(font)
	mut p := &GlyphProbe{}
	h.frame(fn [mut p] () {
		imgui.text('ABC')
		// The baked font of the current size; glyphs are rasterised on demand.
		baked := C.igGetFontBaked()
		g := C.ImFontBaked_FindGlyph(baked, u16(`A`))
		assert g != unsafe { nil }
		// ImFontGlyph.Codepoint and .Visible are C bit-fields, read through accessors.
		p.codepoint = g.get_codepoint()
		p.visible = g.get_visible()
		p.size = imgui.font_size()
	})
	assert p.codepoint == u32(`A`)
	assert p.visible == 1
	assert p.size == 16
}

struct GlyphProbe {
mut:
	codepoint u32
	visible   u32
	size      f32
}

// Fills every Dear ImGui allocation with 0xAB, so a field read that includes bytes
// C++ never wrote (padding) shows up. Compatible with the default malloc/free.
fn filling_alloc(size uint, _ voidptr) voidptr {
	p := unsafe { C.malloc(size) }
	if p != unsafe { nil } {
		unsafe { C.memset(p, 0xAB, size) }
	}
	return p
}

fn plain_free(p voidptr, _ voidptr) {
	unsafe { C.free(p) }
}

struct SortProbe {
mut:
	specs []imgui.SortSpec
	raw   []imgui.SortDirection
	next  imgui.SortDirection
}

fn test_multi_sort_specs_read_the_one_byte_sort_direction() {
	C.igSetAllocatorFunctions(voidptr(filling_alloc), voidptr(plain_free), unsafe { nil })
	h := Headless.new()
	defer {
		h.close()
	}
	mut p := &SortProbe{}
	h.frame(fn [mut p] () {
		if imgui.begin_table('sorted', 2, flags: .sortable | .sort_multi) {
			imgui.table_setup_column('A', flags: .default_sort, user_id: 10)
			imgui.table_setup_column('B', flags: .default_sort, user_id: 20)
			imgui.table_headers_row()
			if specs := imgui.table_sort_specs() {
				p.specs = specs
				raw := C.igTableGetSortSpecs()
				for i in 0 .. int(raw.SpecsCount) {
					p.raw << unsafe { &raw.Specs[i] }.get_sort_direction()
				}
			}
			// Returns a 1-byte enum in C++: called through the narrow-enum wrapper.
			table := C.igGetCurrentTable()
			p.next = C.igTableGetColumnNextSortDirection(table.Columns.Data)
			imgui.end_table()
		}
	})
	assert p.specs.len == 2
	assert p.specs.map(it.user_id) == [u32(10), 20]
	assert p.specs.all(it.ascending)
	assert p.raw == [imgui.SortDirection.ascending, .ascending]
	assert p.next == .descending
}

struct PopupProbe {
mut:
	opened []bool
	center imgui.Vec2
}

// click_popup_target presses and releases mouse `button` over a button that has a
// context popup opened with `flags`, and reports whether the popup ever opened.
fn click_popup_target(button int, flags imgui.PopupFlags) bool {
	h := Headless.new()
	defer {
		h.close()
	}
	mut p := &PopupProbe{}
	draw := fn [mut p, flags] () {
		imgui.button('target', size: imgui.vec2(100, 30))
		mn := imgui.item_rect_min()
		p.center = imgui.vec2(mn.x + 50, mn.y + 15)
		open := imgui.begin_popup_context_item('ctx', flags: flags)
		if open {
			imgui.text('menu')
			imgui.end_popup()
		}
		p.opened << open
	}
	mouse_pos(-100, -100)
	h.frame(draw)
	mouse_pos(p.center.x, p.center.y)
	h.frame(draw)
	C.ImGuiIO_AddMouseButtonEvent(imgui.io(), i32(button), true)
	h.frame(draw)
	C.ImGuiIO_AddMouseButtonEvent(imgui.io(), i32(button), false)
	h.frame(draw)
	h.frame(draw)
	return true in p.opened
}

fn test_context_popup_opens_on_the_requested_button() {
	left := imgui.popup_flags_mouse_button_left
	assert click_popup_target(0, left) // left
	assert !click_popup_target(2, left) // middle
	assert !click_popup_target(1, left) // right
	// The default is the right button.
	assert click_popup_target(1, imgui.PopupFlags.no_reopen)
	assert !click_popup_target(0, imgui.PopupFlags.no_reopen)
	assert click_popup_target(2, imgui.popup_flags_mouse_button_middle)
	// The button is a 2-bit value: left | right would be middle.
	assert u32(imgui.popup_flags_mouse_button_left | imgui.popup_flags_mouse_button_right) == u32(imgui.popup_flags_mouse_button_middle)
}

struct DockProbe {
mut:
	flags imgui.DockNodeFlags
}

fn test_private_dock_node_flags_combine_with_public_ones() {
	h := Headless.new()
	defer {
		h.close()
	}
	mut io := imgui.io()
	io.ConfigFlags.set(.docking_enable)
	// Internal flags (imgui_internal.h) are members of the public flag type.
	f := imgui.DockNodeFlags.dock_space | .no_resize
	assert u32(f) == u32(C.ImGuiDockNodeFlags_DockSpace) | u32(C.ImGuiDockNodeFlags_NoResize)
	b := imgui.ButtonFlags.mouse_button_left | .pressed_on_double_click
	assert u32(b) == u32(C.ImGuiButtonFlags_MouseButtonLeft) | u32(C.ImGuiButtonFlags_PressedOnDoubleClick)
	mut p := &DockProbe{}
	h.frame(fn [mut p] () {
		id := C.igGetID_Str(c'dockspace')
		node_id := C.igDockBuilderAddNode(id, .dock_space)
		node := C.igDockBuilderGetNode(node_id)
		assert node != unsafe { nil }
		p.flags = node.LocalFlags
		C.igDockBuilderRemoveNode(node_id)
	})
	assert p.flags.has(.dock_space)
}

fn test_tiny_font_files_are_rejected_not_fatal() {
	h := Headless.new()
	defer {
		h.close()
	}
	dir := os.join_path(os.vtmp_dir(), 'vimgui_font_test_${os.getpid()}')
	os.mkdir_all(dir) or { panic(err) }
	defer {
		os.rmdir_all(dir) or {}
	}
	empty := os.join_path(dir, 'empty.ttf')
	os.write_file(empty, '') or { panic(err) }
	tiny := os.join_path(dir, 'tiny.ttf')
	os.write_file(tiny, 'x'.repeat(50)) or { panic(err) }
	junk := os.join_path(dir, 'junk.ttf')
	os.write_file(junk, 'not a font '.repeat(20)) or { panic(err) }
	assert imgui.add_font_file(empty) == none
	assert imgui.add_font_file(tiny) == none
	assert imgui.add_font_file(junk) == none
	assert imgui.add_font_file(os.join_path(dir, 'missing.ttf')) == none
	path := imgui.find_font('sans-serif')
	if path != '' {
		assert imgui.add_font_file(path) != none
	}
}
