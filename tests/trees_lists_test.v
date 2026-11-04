// Tests of group trees_lists: tree nodes, tree pushes and closable headers; combo and
// list boxes; multi-select with the selection storages; ImGuiStorage and the state
// storage; ImGuiTextFilter, ImGuiTextRange and ImGuiTextBuffer. Every wrapper is called
// in a headless frame (so Dear ImGui's asserts check its use) and its effect is checked.
module main

import imgui
import imgui.testing

// ---- trees

struct TreeIdProbe {
mut:
	open     map[string]bool
	toggled  map[string]int
	ids      map[string]u32
	stored   map[string]bool
	spacing  f32
	x        map[string]f32
	visible  bool = true
	always   bool = true
	header   bool
	obj      int
	label_cb string = 'node 100%d %s'
}

fn test_tree_nodes_with_ids() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &TreeIdProbe{}
	ui := fn [mut p] (mut h testing.Harness) {
		// the label changes every frame; the id does not
		p.open['id'] = imgui.tree_node_id('stable', '${p.label_cb} ${imgui.frame_count()}')
		r := h.record('id')
		p.ids['id'] = r.id
		p.ids['get_id stable'] = imgui.get_id('stable')
		if imgui.is_item_toggled_open() {
			p.toggled['id']++
		}
		if p.open['id'] {
			p.x['child'] = imgui.cursor_pos().x
			imgui.text('child')
			imgui.tree_pop()
		}
		p.x['after'] = imgui.cursor_pos().x
		p.open['ptr'] = imgui.tree_node_ptr(voidptr(&p.obj), 'pointer node')
		h.record('ptr')
		p.ids['ptr'] = h.item('ptr').id
		if imgui.is_item_toggled_open() {
			p.toggled['ptr']++
		}
		if p.open['ptr'] {
			imgui.tree_pop()
		}
		p.ids['get_id ex'] = imgui.get_id('ex')
		p.open['ex'] = imgui.tree_node_ex_id('ex', '50% done', flags: .default_open)
		p.ids['ex'] = h.record('ex').id
		if p.open['ex'] {
			imgui.tree_pop()
		}
		p.open['ex_ptr'] = imgui.tree_node_ex_ptr(voidptr(&p.open), 'leaf %s',
			flags: .leaf | .no_tree_push_on_open
		)
		p.ids['ex_ptr'] = h.record('ex_ptr').id
		p.spacing = imgui.tree_node_to_label_spacing()
	}
	h.frame(ui)
	assert !p.open['id']
	assert p.ids['id'] != 0 && p.ids['id'] == p.ids['get_id stable']
	assert p.ids['ex'] == p.ids['get_id ex']
	assert p.ids['ptr'] != 0 && p.ids['ptr'] != p.ids['id']
	assert p.ids['ex_ptr'] != 0 && p.ids['ex_ptr'] != p.ids['ptr']
	assert p.open['ex']
	// a leaf with no_tree_push_on_open is "open" and needs no tree_pop()
	assert p.open['ex_ptr']
	assert !p.open['ptr']
	fs := imgui.font_size()
	assert p.spacing == fs + 2 * imgui.style().FramePadding.x
	// the label is text, not a format: '%d %s' would have read missing arguments
	h.click_item('id', ui)
	assert p.open['id']
	assert p.toggled['id'] == 1
	assert p.x['child'] > p.x['after']
	h.click_item('ptr', ui)
	assert p.open['ptr']
	assert p.toggled['ptr'] == 1
	h.click_item('id', ui)
	assert !p.open['id']
	assert p.toggled['id'] == 2
}

fn test_tree_push_storage_id_and_open_state() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &TreeIdProbe{}
	ui := fn [mut p] (mut h testing.Harness) {
		p.x['outside'] = imgui.cursor_pos().x
		p.ids['outside'] = imgui.get_id('x')
		imgui.tree_push('scope')
		p.x['inside'] = imgui.cursor_pos().x
		p.ids['inside'] = imgui.get_id('x')
		imgui.tree_pop()
		imgui.tree_push_ptr(voidptr(&p.obj))
		p.x['inside ptr'] = imgui.cursor_pos().x
		p.ids['inside ptr'] = imgui.get_id('x')
		imgui.tree_pop()
		p.x['after'] = imgui.cursor_pos().x
		// two nodes sharing one open state through a storage id
		shared_id := imgui.get_id('shared state')
		p.ids['shared'] = shared_id
		imgui.set_next_item_storage_id(shared_id)
		p.open['a'] = imgui.tree_node('node a')
		h.record('a')
		if p.open['a'] {
			imgui.tree_pop()
		}
		imgui.set_next_item_storage_id(shared_id)
		p.open['b'] = imgui.tree_node('node b')
		if p.open['b'] {
			imgui.tree_pop()
		}
		p.stored['shared'] = imgui.tree_node_get_open(shared_id)
		p.stored['own a'] = imgui.tree_node_get_open(imgui.get_id('node a'))
	}
	h.frame(ui)
	assert p.x['inside'] > p.x['outside']
	assert p.x['inside ptr'] == p.x['inside']
	assert p.x['after'] == p.x['outside']
	assert p.ids['inside'] != p.ids['outside']
	assert p.ids['inside ptr'] != p.ids['outside'] && p.ids['inside ptr'] != p.ids['inside']
	assert !p.open['a'] && !p.open['b'] && !p.stored['shared']
	h.click_item('a', ui)
	h.frame(ui)
	assert p.open['a'] && p.open['b']
	assert p.stored['shared']
	assert !p.stored['own a']
}

fn test_collapsing_header_closable() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &TreeIdProbe{}
	ui := fn [mut p] (mut h testing.Harness) {
		p.header = imgui.collapsing_header_closable('closable', &p.visible)
		if p.visible {
			h.record('header')
		}
		p.open['plain'] = imgui.collapsing_header_closable('open one', &p.always,
			flags: .default_open
		)
	}
	h.frame(ui)
	assert !p.header && p.visible
	assert p.open['plain']
	h.click_item('header', ui)
	h.frame(ui)
	assert p.header && p.visible
	// the close button is at the right end of the header
	r := h.item('header')
	st := imgui.style()
	fs := imgui.font_size()
	h.click(imgui.vec2(r.max.x - st.FramePadding.x - fs / 2, r.min.y + st.FramePadding.y + fs / 2),
		ui)
	assert !p.visible
	h.frame(ui)
	assert !p.header
}

// ---- combo and list box

struct Names {
	names []string
mut:
	calls int
}

// names_getter returns item `idx` of the Names behind user_data; a top-level function
// usable as a C callback.
fn names_getter(user_data voidptr, idx i32) &char {
	mut n := unsafe { &Names(user_data) }
	n.calls++
	if idx < 0 || idx >= n.names.len {
		return c''
	}
	return &char(n.names[idx].str)
}

struct ListProbe {
mut:
	cur     [2]int // array, getter
	changed [2]int
	box     bool
	box_sel int = -1
}

fn test_combo_keyboard_selection() {
	mut h := testing.Harness.new(config_flags: .nav_enable_keyboard)
	defer {
		h.free()
	}
	mut p := &ListProbe{}
	mut names := &Names{
		names: ['zero', 'one', 'two %s']
	}
	ui := fn [mut p, mut names] (mut h testing.Harness) {
		if imgui.combo('array', &p.cur[0], ['a', 'b', 'c%d'], popup_max_height_in_items: 5) {
			p.changed[0]++
		}
		h.record('array')
		if imgui.combo_getter('getter', &p.cur[1], names_getter, names, names.names.len) {
			p.changed[1]++
		}
		h.record('getter')
	}
	for k, name in ['array', 'getter'] {
		h.frame(ui)
		h.click_item(name, ui)
		h.frame(ui)
		h.press(imgui.chord(.down_arrow), ui)
		h.press(imgui.chord(.down_arrow), ui)
		h.press(imgui.chord(.enter), ui)
		assert p.cur[k] == 2, name
		assert p.changed[k] == 1, name
	}
	assert names.calls > 0
}

fn test_list_boxes() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &ListProbe{}
	mut names := &Names{
		names: ['zero', 'one', 'two', 'three']
	}
	ui := fn [mut p, mut names] (mut h testing.Harness) {
		if imgui.list_box('array', &p.cur[0], ['a', 'b%s', 'c', 'd'], height_in_items: 4) {
			p.changed[0]++
		}
		h.record('array')
		if imgui.list_box_getter('getter', &p.cur[1], names_getter, names, names.names.len) {
			p.changed[1]++
		}
		h.record('getter')
		p.box = imgui.begin_list_box('custom', size: imgui.vec2(150, 80))
		if p.box {
			for i in 0 .. 3 {
				if imgui.selectable('row ${i}', p.box_sel == i) {
					p.box_sel = i
				}
				h.record('row ${i}')
			}
			imgui.end_list_box()
		}
		h.record('custom')
	}
	h.frame(ui)
	assert p.box
	// the item includes the label on the right
	assert h.item('custom').size().y == 80 && h.item('custom').size().x > 150
	assert h.item('array').size().y > 3 * imgui.font_size()
	// rows of a list box start at the frame padding, one text line and spacing apart
	st := imgui.style()
	fs := imgui.font_size()
	row_y := fn [st, fs] (r testing.ItemRect, k int) f32 {
		return r.min.y + st.FramePadding.y + k * (fs + st.ItemSpacing.y) + fs / 2
	}
	for k, name in ['array', 'getter'] {
		r := h.item(name)
		h.click(imgui.vec2(r.min.x + 20, row_y(r, 2)), ui)
		assert p.cur[k] == 2, name
		assert p.changed[k] == 1, name
		h.click(imgui.vec2(r.min.x + 20, row_y(r, 1)), ui)
		assert p.cur[k] == 1, name
		assert p.changed[k] == 2, name
	}
	h.click_item('row 1', ui)
	assert p.box_sel == 1
	assert names.calls > 0
}

// ---- multi-select

struct MultiProbe {
mut:
	toggled   []int
	requests  []imgui.SelectionRequest
	begin_req []imgui.SelectionRequest
}

const n_items = 6

fn multi_ui(mut sel imgui.SelectionBasicStorage, mut p MultiProbe, mut h testing.Harness) {
	ms := imgui.begin_multi_select(.clear_on_escape,
		selection_size: sel.size()
		items_count:    n_items
	)
	if ms.Requests.Size > 0 {
		p.begin_req = ms.requests()
	}
	sel.apply_requests(ms)
	for i in 0 .. n_items {
		imgui.set_next_item_selection_user_data(i)
		imgui.selectable('item ${i}', sel.contains(sel.storage_id_from_index(i)))
		h.record('item ${i}')
		if imgui.is_item_toggled_selection() {
			p.toggled << i
		}
	}
	end := imgui.end_multi_select()
	if end.Requests.Size > 0 {
		p.requests = end.requests()
	}
	sel.apply_requests(end)
}

fn test_multi_select_basic_storage() {
	mut h := testing.Harness.new(config_flags: .nav_enable_keyboard)
	defer {
		h.free()
	}
	mut sel := imgui.SelectionBasicStorage.new()
	defer {
		sel.free()
	}
	mut p := &MultiProbe{}
	ui := fn [mut sel, mut p] (mut h testing.Harness) {
		multi_ui(mut sel, mut p, mut h)
	}
	h.frame(ui)
	assert sel.size() == 0
	p.toggled.clear()
	h.click_item('item 1', ui)
	assert sel.size() == 1 && sel.contains(1)
	// (keyboard navigation may also land on item 0 when the window gets focus)
	assert 1 in p.toggled && p.toggled.all(it <= 1)
	assert p.requests.any(it.typ == .set_range && it.selected && it.range_first_item == 1
		&& it.range_last_item == 1)
	// Ctrl+click adds an item
	h.key_down(.mod_ctrl)
	h.click_item('item 3', ui)
	h.key_up(.mod_ctrl)
	h.frame(ui)
	assert sel.size() == 2 && sel.contains(1) && sel.contains(3)
	mut ids := sel.selected_ids()
	ids.sort()
	assert ids == [u32(1), 3]
	// Shift+click selects the range from the last clicked item
	h.key_down(.mod_shift)
	h.click_item('item 5', ui)
	h.key_up(.mod_shift)
	h.frame(ui)
	assert sel.contains(3) && sel.contains(4) && sel.contains(5)
	// Ctrl+A arrives as a request of begin_multi_select
	h.press(imgui.chord(.mod_ctrl, .a), ui)
	assert sel.size() == n_items
	assert p.begin_req.len == 1 && p.begin_req[0].typ == .set_all && p.begin_req[0].selected
	// iterate by hand
	mut it := unsafe { nil }
	mut seen := []u32{}
	for {
		id := sel.next_selected_item(&it) or { break }
		seen << id
	}
	assert seen.len == n_items
	// editing from code
	sel.set_item_selected(0, false)
	assert !sel.contains(0) && sel.size() == n_items - 1
	mut other := imgui.SelectionBasicStorage.new(preserve_order: true)
	defer {
		other.free()
	}
	other.set_item_selected(4, true)
	other.set_item_selected(2, true)
	assert other.selected_ids() == [u32(4), 2]
	sel.swap(mut other)
	assert sel.size() == 2 && other.size() == n_items - 1
	assert sel.raw().PreserveOrder == false
	sel.clear()
	assert sel.size() == 0 && !sel.contains(4)
	h.frame(ui)
	assert sel.size() == 0
}

// ids_from_index is a selection adapter: item `idx` has the id 100 + idx.
fn ids_from_index(_ &C.ImGuiSelectionBasicStorage, idx i32) u32 {
	return u32(100 + idx)
}

fn test_selection_adapter() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut data := 7
	mut sel := imgui.SelectionBasicStorage.new(adapter: ids_from_index, user_data: &data)
	defer {
		sel.free()
		sel.free() // a second free does nothing
	}
	assert sel.raw().UserData == voidptr(&data)
	assert sel.storage_id_from_index(3) == 103
	mut p := &MultiProbe{}
	ui := fn [mut sel, mut p] (mut h testing.Harness) {
		multi_ui(mut sel, mut p, mut h)
	}
	h.frame(ui)
	h.click_item('item 2', ui)
	assert sel.contains(102) && !sel.contains(2)
}

struct ExtSel {
mut:
	selected [n_items]bool
	calls    int
}

// ext_set_selected is the adapter of a SelectionExternalStorage over an ExtSel.
fn ext_set_selected(self &C.ImGuiSelectionExternalStorage, idx i32, selected bool) {
	mut d := unsafe { &ExtSel(self.UserData) }
	d.calls++
	if idx >= 0 && idx < n_items {
		d.selected[idx] = selected
	}
}

fn test_multi_select_external_storage() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut data := &ExtSel{}
	mut ext := imgui.SelectionExternalStorage.new(ext_set_selected, user_data: data)
	defer {
		ext.free()
		ext.free()
	}
	assert ext.raw().UserData == voidptr(data)
	ui := fn [mut ext, mut data] (mut h testing.Harness) {
		mut count := 0
		for s in data.selected {
			if s {
				count++
			}
		}
		ms := imgui.begin_multi_select(unsafe { imgui.MultiSelectFlags(0) },
			selection_size: count
			items_count:    n_items
		)
		ext.apply_requests(ms)
		for i in 0 .. n_items {
			imgui.set_next_item_selection_user_data(i)
			imgui.selectable('ext ${i}', data.selected[i])
			h.record('ext ${i}')
		}
		ext.apply_requests(imgui.end_multi_select())
	}
	h.frame(ui)
	h.click_item('ext 4', ui)
	assert data.selected[4]
	assert data.selected.filter(it).len == 1
	h.key_down(.mod_shift)
	h.click_item('ext 2', ui)
	h.key_up(.mod_shift)
	h.frame(ui)
	assert data.selected[2] && data.selected[3] && data.selected[4]
	assert !data.selected[1] && !data.selected[5]
	assert data.calls > 0
}

// ---- ImGuiStorage

struct StorageProbe {
mut:
	key        u32
	open_after bool
	same       bool
	window_st  int
}

fn test_storage_values() {
	mut st := imgui.Storage.new()
	defer {
		st.free()
		st.free()
	}
	s := st.raw()
	assert s.get_int(1) == 0
	assert s.get_int(1, default_val: -5) == -5
	s.set_int(1, 42)
	assert s.get_int(1) == 42
	assert !s.get_bool(2)
	assert s.get_bool(2, default_val: true)
	s.set_bool(2, true)
	assert s.get_bool(2)
	assert s.get_float(3, default_val: 1.5) == 1.5
	s.set_float(3, 2.25)
	assert s.get_float(3) == 2.25
	mut target := 9
	assert s.get_void_ptr(4) == unsafe { nil }
	s.set_void_ptr(4, &target)
	assert s.get_void_ptr(4) == voidptr(&target)
	// references: added with the default, and writes go to the storage
	ir := s.get_int_ref(10, default_val: 3)
	assert *ir == 3
	unsafe {
		*ir = 30
	}
	assert s.get_int(10) == 30
	br := s.get_bool_ref(11, default_val: true)
	assert *br
	unsafe {
		*br = false
	}
	assert !s.get_bool(11, default_val: true)
	fr := s.get_float_ref(12, default_val: 0.5)
	assert *fr == 0.5
	unsafe {
		*fr = 4
	}
	assert s.get_float(12) == 4
	pr := s.get_void_ptr_ref(13, default_val: &target)
	assert *pr == voidptr(&target)
	unsafe {
		*pr = nil
	}
	assert s.get_void_ptr(13) == unsafe { nil }
	assert s.Data.Size == 8
	// entries added out of order are found again after build_sort_by_key
	unsafe {
		tmp := s.Data.Data[0]
		s.Data.Data[0] = s.Data.Data[7]
		s.Data.Data[7] = tmp
	}
	assert unsafe { s.Data.Data[0].key } == 13
	s.build_sort_by_key()
	assert unsafe { s.Data.Data[0].key } == 1 && unsafe { s.Data.Data[7].key } == 13
	assert s.get_int(1) == 42
	s.set_all_int(7)
	assert s.get_int(1) == 7 && s.get_int(10) == 7
	s.clear()
	assert s.Data.Size == 0
	assert s.get_int(1) == 0
}

fn test_state_storage() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut st := imgui.Storage.new()
	defer {
		st.free()
	}
	mut p := &StorageProbe{}
	ui := fn [mut st, mut p] (mut h testing.Harness) {
		// the window's own storage keeps values across frames
		ws := imgui.state_storage()
		counter := imgui.get_id('frames seen')
		ws.set_int(counter, ws.get_int(counter) + 1)
		p.window_st = ws.get_int(counter)
		// a V storage holds the tree node state while it is set
		prev := imgui.state_storage()
		imgui.set_state_storage(st.raw())
		p.same = imgui.state_storage() == st.raw()
		p.key = imgui.get_id('kept')
		imgui.set_next_item_open(true, .once)
		if imgui.tree_node('kept') {
			imgui.tree_pop()
		}
		p.open_after = imgui.tree_node_get_open(p.key)
		imgui.set_state_storage(prev)
	}
	h.run(3, ui)
	assert p.window_st == 3
	assert p.same
	assert p.open_after
	assert st.raw().get_int(p.key) == 1
	// closing every node of the storage
	st.raw().set_all_int(0)
	h.frame(ui)
	assert !p.open_after
}

// ---- ImGuiTextFilter, ImGuiTextRange, ImGuiTextBuffer

struct FilterProbe {
mut:
	changed int
	passed  []string
}

fn test_text_filter() {
	mut f := imgui.TextFilter.new(default_filter: '-bar,foo')
	defer {
		f.free()
		f.free()
	}
	assert f.text() == '-bar,foo'
	assert f.is_active()
	assert f.pass_filter('a FOO b')
	assert !f.pass_filter('foo bar')
	assert !f.pass_filter('baz')
	assert f.raw().Filters.Size == 2
	f.clear()
	assert !f.is_active() && f.text() == ''
	assert f.pass_filter('anything')
	f.set_text('x%sy')
	assert f.pass_filter('ax%sya') && !f.pass_filter('xy')
	// edit InputBuf directly, then build
	unsafe {
		f.raw().InputBuf[0] = char(`q`)
		f.raw().InputBuf[1] = 0
	}
	f.build()
	assert f.pass_filter('quux') && !f.pass_filter('ax%sya')
	f.clear()

	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &FilterProbe{}
	ui := fn [mut f, mut p] (mut h testing.Harness) {
		if f.draw(label: '##find', width: 200) {
			p.changed++
		}
		h.record('find')
		p.passed = ['apple', 'banana', 'cherry'].filter(f.pass_filter(it))
	}
	h.frame(ui)
	assert h.item('find').size().x == 200
	assert p.passed.len == 3
	h.click_item('find', ui)
	h.type_text('an', ui)
	assert p.changed == 1
	assert f.text() == 'an'
	assert p.passed == ['banana']
	mut d := imgui.TextFilter.new()
	defer {
		d.free()
	}
	assert !d.is_active()
	h.frame(fn [mut d] (mut h testing.Harness) {
		d.draw()
		h.record('default')
	})
	assert h.item('default').size().x > 0
}

fn test_text_range() {
	src := 'a,b%s,,c,'
	r := imgui.text_range(src)
	assert r.str() == src
	assert !r.empty()
	parts := r.split(`,`)
	assert parts.map(it.str()) == ['a', 'b%s', '', 'c']
	assert parts[2].empty() && !parts[1].empty()
	assert imgui.text_range('').empty()
	assert imgui.text_range('').split(`,`).len == 0
	assert imgui.text_range('abc').split(`;`).map(it.str()) == ['abc']
}

fn test_gui_text_buffer() {
	mut b := imgui.GuiTextBuffer.new()
	defer {
		b.free()
		b.free()
	}
	assert b.empty() && b.size() == 0 && b.str() == ''
	assert unsafe { b.c_str().vstring() } == ''
	b.append('hello %d')
	b.append('')
	b.append(' world')
	assert !b.empty()
	assert b.size() == 14
	assert b.str() == 'hello %d world'
	assert unsafe { b.c_str().vstring() } == 'hello %d world'
	assert u64(b.end()) - u64(b.begin()) == 14
	assert unsafe { *b.end() } == 0
	b.reserve(100)
	assert b.raw().Buf.Capacity >= 100
	assert b.str() == 'hello %d world'
	b.resize(5)
	assert b.size() == 5 && b.str() == 'hello'
	b.clear()
	assert b.empty() && b.raw().Buf.Capacity == 0
	// the buffer can be drawn in a frame
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	b.append('log line')
	h.frame(fn [b] (mut h testing.Harness) {
		imgui.text(b.str())
		h.record('log')
	})
	assert h.item('log').size().x > 0
}
