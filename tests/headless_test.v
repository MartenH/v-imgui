// Headless frame tests: a Dear ImGui context with no window and the null renderer
// (imgui.testing). Input is injected through ImGuiIO's event queue, exactly as a
// platform backend does.
module main

import imgui
import imgui.testing
import os

struct ButtonProbe {
mut:
	results []bool
}

fn test_button_click_registers_on_release() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &ButtonProbe{}
	ui := fn [mut p] (mut h testing.Harness) {
		p.results << imgui.button('Press me', size: imgui.vec2(120, 40))
		h.record('button')
	}
	h.mouse_move(imgui.vec2(-100, -100))
	h.frame(ui) // 0: lays the button out, mouse elsewhere
	b := h.item('button')
	assert b.size() == imgui.vec2(120, 40)
	h.mouse_move(b.center())
	h.frame(ui) // 1: hovered
	h.mouse_down(.left)
	h.frame(ui) // 2: pressed
	h.frame(ui) // 3: still held
	h.mouse_up(.left)
	h.frame(ui) // 4: released over the button -> clicked
	h.frame(ui) // 5: nothing
	assert p.results == [false, false, false, false, true, false]
	// The same through the helper: move, press, release.
	p.results.clear()
	h.click_item('button', ui)
	assert p.results == [false, false, true]
}

fn test_release_outside_does_not_click() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &ButtonProbe{}
	ui := fn [mut p] (mut h testing.Harness) {
		p.results << imgui.button('Press me', size: imgui.vec2(120, 40))
		h.record('button')
	}
	h.mouse_move(imgui.vec2(-100, -100))
	h.frame(ui)
	b := h.item('button')
	h.drag(b.min + imgui.vec2(5, 5), b.max + imgui.vec2(200, 200), ui)
	assert true !in p.results
}

struct CheckProbe {
mut:
	value   bool
	changed []bool
}

fn test_checkbox_toggles_bool() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &CheckProbe{}
	ui := fn [mut p] (mut h testing.Harness) {
		p.changed << imgui.checkbox('Enabled', &p.value)
		h.record('check')
	}
	h.mouse_move(imgui.vec2(-100, -100))
	h.frame(ui)
	h.click(h.item('check').min + imgui.vec2(5, 5), ui)
	h.frame(ui)
	assert p.value
	assert p.changed == [false, false, false, true, false]
}

struct InputProbe {
mut:
	buf     imgui.TextBuffer
	changed []bool
}

fn test_input_text_receives_characters() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &InputProbe{
		buf: imgui.TextBuffer.new('')
	}
	ui := fn [mut p] (mut h testing.Harness) {
		if imgui.frame_count() <= 1 {
			imgui.set_keyboard_focus_here()
		}
		p.changed << imgui.input_text('Title', mut p.buf)
	}
	h.run(2, ui) // 0: focus requested, 1: field active
	// '%s %n' would crash a format-string API; here it is just text.
	h.type_text('Hi %s %n', ui)
	assert p.buf.str() == 'Hi %s %n'
	assert p.changed.last()
	// Longer than the buffer: the resize callback grows the V-owned buffer.
	long := 'x'.repeat(1000)
	h.type_text(long, ui)
	assert p.buf.str() == 'Hi %s %n' + long
	assert p.buf.len() == 1008
	// Backspace removes one character.
	h.press(imgui.chord(.backspace), ui)
	assert p.buf.len() == 1007
}

fn test_text_is_never_a_format_string() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	h.frame(fn (mut h testing.Harness) {
		imgui.text('100% %s %n %x')
		imgui.text_wrapped('%n%n%n%n wrapped '.repeat(20))
		imgui.text_colored(imgui.hex(0xff8800, false), '%s')
		imgui.text_disabled('%d')
		imgui.label_text('label %s', '%n value')
		imgui.bullet_text('%n')
		imgui.set_item_tooltip('%n')
	})
	size := imgui.calc_text_size('100% %s')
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
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &LayoutProbe{}
	items := []string{len: 1000, init: 'row ${index}'}
	ui := fn [mut p, items] (mut h testing.Harness) {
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
								h.record('cell ${i}:${c}')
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
			mut clip := imgui.ListClipper.new(items.len)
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
	h.run(3, ui)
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
	// The cells are laid out side by side and fully visible.
	assert h.item_names().len == 9
	assert h.overlaps() == []
	assert h.clipped() == []
	assert h.item('cell 0:0').max.x <= h.item('cell 0:1').min.x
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

struct GlyphProbe {
mut:
	codepoint u32
	visible   u32
	size      f32
}

fn test_freetype_font_and_bitfield_accessors() {
	mut h := testing.Harness.new(freetype: true)
	defer {
		h.free()
	}
	// Dear ImGui's own Roboto (build/cimgui): FreeType is tested without system fonts
	path := os.join_path(os.dir(os.dir(@FILE)), 'build', 'cimgui', 'imgui', 'misc', 'fonts',
		'Roboto-Medium.ttf')
	font := imgui.add_font_file(path, size_pixels: 16) or { panic('cannot load ${path}') }
	imgui.set_default_font(font)
	mut p := &GlyphProbe{}
	h.frame(fn [mut p] (mut h testing.Harness) {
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
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &SortProbe{}
	h.frame(fn [mut p] (mut h testing.Harness) {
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
}

// click_popup_target presses and releases mouse `button` over a button that has a
// context popup opened with `flags`, and reports whether the popup ever opened.
fn click_popup_target(button imgui.MouseButton, flags imgui.PopupFlags) bool {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &PopupProbe{}
	ui := fn [mut p, flags] (mut h testing.Harness) {
		imgui.button('target', size: imgui.vec2(100, 30))
		h.record('target')
		open := imgui.begin_popup_context_item(id: 'ctx', flags: flags)
		if open {
			imgui.text('menu')
			imgui.end_popup()
		}
		p.opened << open
	}
	h.mouse_move(imgui.vec2(-100, -100))
	h.frame(ui)
	h.click_item('target', ui, button: button)
	h.frame(ui)
	return true in p.opened
}

fn test_context_popup_opens_on_the_requested_button() {
	left := imgui.popup_flags_mouse_button_left
	assert click_popup_target(.left, left)
	assert !click_popup_target(.middle, left)
	assert !click_popup_target(.right, left)
	// The default is the right button.
	assert click_popup_target(.right, imgui.PopupFlags.no_reopen)
	assert !click_popup_target(.left, imgui.PopupFlags.no_reopen)
	assert click_popup_target(.middle, imgui.popup_flags_mouse_button_middle)
	// The button is a 2-bit value: left | right would be middle.
	assert u32(imgui.popup_flags_mouse_button_left | imgui.popup_flags_mouse_button_right) == u32(imgui.popup_flags_mouse_button_middle)
}

struct DockProbe {
mut:
	flags imgui.DockNodeFlags
}

fn test_private_dock_node_flags_combine_with_public_ones() {
	mut h := testing.Harness.new(config_flags: .docking_enable)
	defer {
		h.free()
	}
	// Internal flags (imgui_internal.h) are members of the public flag type.
	f := imgui.DockNodeFlags.dock_space | .no_resize
	assert u32(f) == u32(C.ImGuiDockNodeFlags_DockSpace) | u32(C.ImGuiDockNodeFlags_NoResize)
	b := imgui.ButtonFlags.mouse_button_left | .pressed_on_double_click
	assert u32(b) == u32(C.ImGuiButtonFlags_MouseButtonLeft) | u32(C.ImGuiButtonFlags_PressedOnDoubleClick)
	mut p := &DockProbe{}
	h.frame(fn [mut p] (mut h testing.Harness) {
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
	mut h := testing.Harness.new()
	defer {
		h.free()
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
	// an installed family, found with fontconfig (find_font)
	path := testing.system_font('sans-serif', 'add_font_file of a system font') or { return }
	assert imgui.add_font_file(path) != none
}

// test_generic_font_families: every generic family name finds a font, also where
// fontconfig is not there (Windows, macOS: the well-known files of each OS), and the
// aliases find what their families find.
fn test_generic_font_families() {
	for family in ['sans-serif', 'sans', 'serif', 'monospace', 'mono', 'Mono', 'SANS'] {
		path := testing.system_font(family, 'find_font of a generic family') or { continue }
		assert os.is_file(path), family
	}
	assert imgui.find_font('sans') == imgui.find_font('sans-serif')
	assert imgui.find_font('mono') == imgui.find_font('monospace')
}
