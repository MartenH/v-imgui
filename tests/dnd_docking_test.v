// Tests of group dnd_docking: drag and drop with payloads, dock spaces, window classes
// and dock ids, viewports, and multi-viewport platform windows through a fake platform
// backend (headless). tests/dnd_docking_host_test.v runs multi-viewport with real
// GLFW windows when a display is available.
module main

import os
import imgui
import imgui.testing

// panic_case_env names the wrapper misuse that this test binary, started again by
// test_set_drag_drop_payload_panics_on_misuse, commits before running any test.
const panic_case_env = 'VIMGUI_DND_PANIC_CASE'

fn testsuite_begin() {
	match os.getenv(panic_case_env) {
		'cond' {
			// Dear ImGui aborts on .first_use_ever and .appearing; the wrapper panics first.
			imgui.set_drag_drop_payload('X', [u8(1)], cond: .appearing)
			exit(0)
		}
		'type' {
			imgui.set_drag_drop_payload('T'.repeat(imgui.max_payload_type_len + 1), [])
			exit(0)
		}
		else {}
	}
}

// drag_and_hover drags from `from` to `to` like h.drag(), but hovers `to` for 3 more
// frames with the button held before releasing it.
fn drag_and_hover(mut h testing.Harness, from imgui.Vec2, to imgui.Vec2, ui testing.UiFn) {
	h.mouse_move(from)
	h.frame(ui)
	h.mouse_down(.left)
	h.frame(ui)
	for i in 1 .. 9 {
		t := f32(i) / 8
		h.mouse_move(imgui.vec2(from.x + (to.x - from.x) * t, from.y + (to.y - from.y) * t))
		h.frame(ui)
	}
	h.run(3, ui)
	h.mouse_up(.left)
	h.frame(ui)
}

// drag_drop_tooltip reports whether Dear ImGui has created the preview tooltip window
// of a drag source.
fn drag_drop_tooltip() bool {
	return C.igFindWindowByName(c'##Tooltip_DragDrop_00') != unsafe { nil }
}

struct Point {
	x int
	y int
}

struct DndProbe {
mut:
	source_frames int
	target_frames int
	accepted      []bool // set_drag_drop_payload's result, per source frame
	delivered     [][]u8
	types         []string
	previews      []bool
	deliveries    []bool
	wrong_type    int
	peeked        []string
	peek_is_item  []bool
	peek_is_other []bool
	points        []Point
	bad_size      int
	counter       int
	once_start    int // the counter of the frame the 'once' drag started in
	once_values   []int
	always_start  int // the counter of the frame the 'always' drag started in
	last_held     int // the counter of the last frame the 'always' source was submitted
	always_values []int
	empty         [][]u8
}

fn test_drag_and_drop_delivers_bytes() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &DndProbe{}
	ui := fn [mut p] (mut h testing.Harness) {
		imgui.button('src', size: imgui.vec2(100, 40))
		h.record('src')
		if imgui.begin_drag_drop_source() {
			p.source_frames++
			p.accepted << imgui.set_drag_drop_payload('ITEM', [u8(1), 2, 3])
			imgui.text('moving')
			imgui.end_drag_drop_source()
		}
		imgui.dummy(imgui.vec2(10, 60))
		imgui.button('dst', size: imgui.vec2(100, 40))
		h.record('dst')
		if imgui.begin_drag_drop_target() {
			p.target_frames++
			if _ := imgui.accept_drag_drop_payload('OTHER') {
				p.wrong_type++
			}
			if pl := imgui.accept_drag_drop_payload('ITEM') {
				p.delivered << pl.data()
				p.types << pl.data_type()
				p.previews << pl.is_preview()
				p.deliveries << pl.is_delivery()
			}
			imgui.end_drag_drop_target()
		}
		if pl := imgui.drag_drop_payload() {
			p.peeked << pl.data_type()
			p.peek_is_item << pl.is_data_type('ITEM')
			p.peek_is_other << pl.is_data_type('OTHER')
		}
	}
	h.mouse_move(imgui.vec2(-100, -100))
	h.frame(ui)
	src, dst := h.item('src'), h.item('dst')
	assert !src.overlaps(dst)
	assert !drag_drop_tooltip()
	h.drag(src.center(), dst.center(), ui, steps: 8)
	// A source without .source_no_preview_tooltip shows a preview tooltip.
	assert drag_drop_tooltip()
	h.frame(ui)
	assert p.source_frames > 0
	assert p.target_frames > 0
	assert p.wrong_type == 0
	// Without .accept_before_delivery the payload is returned once: on the drop.
	assert p.delivered == [[u8(1), 2, 3]]
	assert p.types == ['ITEM']
	assert p.deliveries == [true]
	assert p.previews == [true]
	// The source learns that a target accepts it while it hovers the target.
	assert p.accepted.first() == false
	assert true in p.accepted
	// Anyone can peek at the drag in progress; afterwards there is none.
	assert p.peeked.len > 0 && p.peeked.all(it == 'ITEM')
	assert p.peek_is_item.all(it)
	assert p.peek_is_other.len == p.peek_is_item.len && !p.peek_is_other.any(it)
	assert imgui.drag_drop_payload() == none
}

fn test_drag_and_drop_typed_values_preview_and_cond() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &DndProbe{}
	ui := fn [mut p] (mut h testing.Harness) {
		p.counter++
		imgui.button('src', size: imgui.vec2(100, 40))
		h.record('src')
		if imgui.begin_drag_drop_source(flags: .source_no_preview_tooltip) {
			imgui.set_drag_drop_payload_value('POINT', Point{3, -4})
			imgui.end_drag_drop_source()
		}
		imgui.button('once', size: imgui.vec2(100, 40))
		h.record('once')
		if imgui.begin_drag_drop_source() {
			if p.once_start == 0 {
				p.once_start = p.counter
			}
			// .once copies the data only when the drag starts.
			imgui.set_drag_drop_payload_value('COUNT', p.counter, cond: .once)
			imgui.end_drag_drop_source()
		}
		imgui.button('always', size: imgui.vec2(100, 40))
		h.record('always')
		if imgui.begin_drag_drop_source() {
			if p.always_start == 0 {
				p.always_start = p.counter
			}
			p.last_held = p.counter
			// The default (.always) copies the data every frame.
			imgui.set_drag_drop_payload_value('LAST', p.counter)
			imgui.end_drag_drop_source()
		}
		imgui.button('empty', size: imgui.vec2(100, 40))
		h.record('empty')
		if imgui.begin_drag_drop_source() {
			imgui.set_drag_drop_payload('EMPTY', [])
			imgui.end_drag_drop_source()
		}
		imgui.dummy(imgui.vec2(10, 60))
		imgui.button('dst', size: imgui.vec2(100, 40))
		h.record('dst')
		if imgui.begin_drag_drop_target() {
			if pl := imgui.accept_drag_drop_payload('POINT', flags: .accept_before_delivery) {
				p.previews << pl.is_preview()
				p.deliveries << pl.is_delivery()
				if pl.is_delivery() {
					p.points << pl.value[Point]() or { Point{} }
					if _ := pl.value[u8]() {
						p.bad_size++
					}
				}
			}
			if pl := imgui.accept_drag_drop_payload('COUNT') {
				p.once_values << pl.value[int]() or { -1 }
			}
			if pl := imgui.accept_drag_drop_payload('LAST') {
				p.always_values << pl.value[int]() or { -1 }
			}
			if pl := imgui.accept_drag_drop_payload('EMPTY') {
				p.empty << pl.data()
			}
			imgui.end_drag_drop_target()
		}
	}
	h.mouse_move(imgui.vec2(-100, -100))
	h.frame(ui)
	dst := h.item('dst')
	drag_and_hover(mut h, h.item('src').center(), dst.center(), ui)
	// .source_no_preview_tooltip: no preview tooltip was ever created.
	assert !drag_drop_tooltip()
	// Hovering before the drop: previews without delivery, then the delivery.
	assert p.deliveries.len > 2
	assert p.deliveries.last()
	assert p.deliveries[..p.deliveries.len - 1].all(!it)
	assert p.previews.last()
	// The first accepting frame is no preview yet (the target must have accepted the
	// payload the frame before), the hovering frames after it are.
	assert !p.previews.first()
	assert p.previews[..p.previews.len - 1].any(it)
	assert p.points == [Point{3, -4}]
	assert p.bad_size == 0

	h.drag(h.item('once').center(), dst.center(), ui, steps: 8)
	// .once: the value of the frame the drag started in, not of a later one.
	assert p.once_start > 0
	assert p.once_values == [p.once_start]

	h.drag(h.item('always').center(), dst.center(), ui, steps: 8)
	// .always: the value of the last frame the source was submitted (the button is held),
	// which is later than the start of the drag.
	assert p.always_values == [p.last_held]
	assert p.last_held > p.always_start

	h.drag(h.item('empty').center(), dst.center(), ui, steps: 8)
	assert p.empty == [[]u8{}]
}

struct DockProbe {
mut:
	ds           u32
	ds_ret       u32
	docked       bool
	dock_id      u32
	docked_size  imgui.Vec2
	float_docked bool
	float_id     u32
	vp_ds        u32
	vp_ds_custom u32
	full_docked  bool
	full_size    imgui.Vec2
	class_id     u32
	node_class   u32
}

fn test_dock_space_and_dock_ids() {
	mut h := testing.Harness.new(window: false, config_flags: .docking_enable)
	defer {
		h.free()
	}
	mut p := &DockProbe{}
	ui := fn [mut p] (mut h testing.Harness) {
		imgui.set_next_window_pos(imgui.vec2(0, 0), .always, imgui.vec2(0, 0))
		imgui.set_next_window_size(imgui.vec2(700, 500), .always)
		imgui.begin('host', flags: .no_saved_settings)
		p.ds = imgui.get_id('dockspace')
		p.ds_ret = imgui.dock_space(p.ds,
			size:         imgui.vec2(500, 300)
			window_class: imgui.WindowClass{
				class_id: 7
			}
		)
		imgui.end()
		if p.ds != 0 {
			imgui.set_next_window_dock_id(p.ds, cond: .always)
		}
		imgui.set_next_window_class(imgui.WindowClass{
			class_id: 7
		})
		imgui.begin('docked', flags: .no_saved_settings)
		p.docked = imgui.is_window_docked()
		p.dock_id = imgui.window_dock_id()
		p.docked_size = imgui.window_size()
		p.class_id = C.igGetCurrentWindow().WindowClass.ClassId
		imgui.end()
		imgui.set_next_window_pos(imgui.vec2(10, 420), .always, imgui.vec2(0, 0))
		imgui.begin('floating', flags: .no_saved_settings)
		p.float_docked = imgui.is_window_docked()
		p.float_id = imgui.window_dock_id()
		imgui.end()
		if p.ds != 0 {
			node := C.igDockBuilderGetNode(p.ds)
			if node != unsafe { nil } {
				p.node_class = node.WindowClass.ClassId
			}
		}
	}
	h.run(4, ui)
	assert p.ds != 0
	assert p.ds_ret == p.ds
	assert p.docked
	assert p.dock_id == p.ds // the dock space's only node
	assert p.docked_size == imgui.vec2(500, 300)
	assert !p.float_docked
	assert p.float_id == 0
	assert p.class_id == 7
	assert p.node_class == 7 // a node takes the class of the window docked into it
}

fn test_dock_space_over_viewport() {
	mut h := testing.Harness.new(window: false, config_flags: .docking_enable)
	defer {
		h.free()
	}
	mut p := &DockProbe{}
	ui := fn [mut p] (mut h testing.Harness) {
		p.vp_ds = imgui.dock_space_over_viewport(flags: .passthru_central_node)
		if p.vp_ds != 0 {
			imgui.set_next_window_dock_id(p.vp_ds)
		}
		imgui.begin('full', flags: .no_saved_settings)
		p.full_docked = imgui.is_window_docked()
		p.full_size = imgui.window_size()
		imgui.end()
	}
	h.run(4, ui)
	assert p.vp_ds != 0
	assert p.full_docked
	// The dock space covers the main viewport's work area.
	assert p.full_size == imgui.vec2(800, 600)
}

fn test_dock_space_over_viewport_with_options() {
	mut h := testing.Harness.new(window: false, config_flags: .docking_enable)
	defer {
		h.free()
	}
	mut p := &DockProbe{}
	ui := fn [mut p] (mut h testing.Harness) {
		p.vp_ds_custom = imgui.dock_space_over_viewport(
			dockspace_id: 1234
			viewport:     C.igGetMainViewport()
			window_class: imgui.WindowClass{
				class_id:                9
				docking_allow_unclassed: false
			}
		)
		imgui.set_next_window_dock_id(1234, cond: .first_use_ever)
		imgui.set_next_window_class(imgui.WindowClass{
			class_id: 9
		})
		imgui.begin('classed', flags: .no_saved_settings)
		p.full_docked = imgui.is_window_docked()
		p.dock_id = imgui.window_dock_id()
		imgui.end()
		node := C.igDockBuilderGetNode(1234)
		if node != unsafe { nil } {
			p.node_class = node.WindowClass.ClassId
		}
	}
	h.run(4, ui)
	assert p.vp_ds_custom == 1234
	assert p.node_class == 9 // the docked window's class (see test_dock_space_class_and_flags_reach_the_node)
	assert p.full_docked
	assert p.dock_id == 1234
}

struct DockNodeProbe {
mut:
	ds         u32
	vp_ds      u32
	class      imgui.WindowClass
	flags      imgui.DockNodeFlags
	vp_class   imgui.WindowClass
	vp_flags   imgui.DockNodeFlags
	vp_host_bg bool // the over-viewport host window draws a background
}

// dock_node reads the class and the flags given to a dock space from its node. Call it
// right after the dock space, when no window is docked into it: the node takes the
// class of the first window docked into it.
fn dock_node(id u32) (imgui.WindowClass, imgui.DockNodeFlags) {
	node := C.igDockBuilderGetNode(id)
	assert node != unsafe { nil }
	assert node.Windows.Size == 0
	return imgui.WindowClass.from_c(node.WindowClass), node.SharedFlags
}

fn test_dock_space_class_and_flags_reach_the_node() {
	mut h := testing.Harness.new(window: false, config_flags: .docking_enable)
	defer {
		h.free()
	}
	wc := imgui.WindowClass{
		class_id:                11
		docking_allow_unclassed: false
		docking_always_tab_bar:  true
	}
	vp_wc := imgui.WindowClass{
		class_id:                9
		docking_allow_unclassed: false
	}
	mut p := &DockNodeProbe{}
	ui := fn [mut p, wc, vp_wc] (mut h testing.Harness) {
		p.vp_ds = imgui.dock_space_over_viewport(
			dockspace_id: 4321
			flags:        .passthru_central_node | .no_docking_split
			window_class: vp_wc
		)
		p.vp_class, p.vp_flags = dock_node(p.vp_ds)
		node := C.igDockBuilderGetNode(p.vp_ds)
		p.vp_host_bg = !node.HostWindow.ParentWindow.Flags.has(.no_background)
		imgui.set_next_window_pos(imgui.vec2(0, 0), .always, imgui.vec2(0, 0))
		imgui.set_next_window_size(imgui.vec2(400, 300), .always)
		imgui.begin('host', flags: .no_saved_settings)
		p.ds = imgui.dock_space(imgui.get_id('empty'),
			flags:        .no_undocking | .auto_hide_tab_bar
			window_class: wc
		)
		p.class, p.flags = dock_node(p.ds)
		imgui.end()
	}
	h.run(3, ui)
	assert p.ds != 0
	assert p.class == wc
	assert p.flags == .no_undocking | .auto_hide_tab_bar
	assert p.vp_ds == 4321
	assert p.vp_class == vp_wc
	assert p.vp_flags == .passthru_central_node | .no_docking_split
	// .passthru_central_node: the host window covering the viewport has no background.
	assert !p.vp_host_bg

	// Flags without a class: the node gets the default class, and without
	// .passthru_central_node the host window has a background.
	ui2 := fn [mut p] (mut h testing.Harness) {
		p.vp_ds = imgui.dock_space_over_viewport(dockspace_id: 4321, flags: .no_resize)
		p.vp_class, p.vp_flags = dock_node(p.vp_ds)
		node := C.igDockBuilderGetNode(p.vp_ds)
		p.vp_host_bg = !node.HostWindow.ParentWindow.Flags.has(.no_background)
		imgui.begin('host', flags: .no_saved_settings)
		p.ds = imgui.dock_space(imgui.get_id('empty'), flags: .no_docking_split)
		p.class, p.flags = dock_node(p.ds)
		imgui.end()
	}
	h.run(2, ui2)
	assert p.class == imgui.WindowClass{}
	assert p.flags == .no_docking_split
	assert p.vp_class == imgui.WindowClass{}
	assert p.vp_flags == .no_resize
	assert p.vp_host_bg
}

struct DockCondProbe {
mut:
	ds     u32
	frame  int
	cond   imgui.Cond
	docked []bool
}

// The cond of set_next_window_dock_id: the window is docked on frames 0-2, undocked on
// frame 3 (dock id 0, .always) and asked to dock again with `cond` from frame 4 on.
fn dock_with_cond(cond imgui.Cond) []bool {
	mut h := testing.Harness.new(window: false, config_flags: .docking_enable)
	defer {
		h.free()
	}
	mut p := &DockCondProbe{
		cond: cond
	}
	ui := fn [mut p] (mut h testing.Harness) {
		imgui.set_next_window_pos(imgui.vec2(0, 0), .always, imgui.vec2(0, 0))
		imgui.set_next_window_size(imgui.vec2(500, 400), .always)
		imgui.begin('host', flags: .no_saved_settings)
		p.ds = imgui.dock_space(imgui.get_id('dockspace'))
		imgui.end()
		if p.frame == 3 {
			imgui.set_next_window_dock_id(0, cond: .always)
		} else {
			imgui.set_next_window_dock_id(p.ds, cond: p.cond)
		}
		imgui.begin('window', flags: .no_saved_settings)
		p.docked << imgui.is_window_docked()
		imgui.end()
		p.frame++
	}
	h.run(7, ui)
	return p.docked.clone()
}

fn test_set_next_window_dock_id_cond() {
	// .always docks it again after it was undocked; .first_use_ever and .once only
	// the first time.
	always := dock_with_cond(.always)
	assert always[1..3].all(it)
	assert !always[3]
	assert always.last()
	for cond in [imgui.Cond.first_use_ever, .once] {
		docked := dock_with_cond(cond)
		assert docked[1..3].all(it), '${cond}'
		assert !docked[3..].any(it), '${cond}'
	}
}

fn test_set_drag_drop_payload_panics_on_misuse() {
	for case, want in {
		'cond': 'cond must be .none, .always or .once, not .appearing'
		'type': 'is longer than 32 bytes'
	} {
		os.setenv(panic_case_env, case, true)
		res := os.exec([os.executable()])
		os.unsetenv(panic_case_env)
		assert res.exit_code != 0, case
		assert res.output.contains('imgui.set_drag_drop_payload: '), res.output
		assert res.output.contains(want), res.output
	}
}

fn test_window_class_defaults_match_cpp() {
	c := C.ImGuiWindowClass_ImGuiWindowClass()
	assert imgui.WindowClass.from_c(*c) == imgui.WindowClass{}
	C.ImGuiWindowClass_destroy(c)
	icon := 42
	wc := imgui.WindowClass{
		class_id:                      3
		parent_viewport_id:            0
		focus_route_parent_window_id:  5
		viewport_flags_override_set:   .no_decoration | .top_most
		viewport_flags_override_clear: .no_task_bar_icon
		tab_item_flags_override_set:   .leading
		dock_node_flags_override_set:  .no_undocking
		docking_always_tab_bar:        true
		docking_allow_unclassed:       false
		platform_icon_data:            voidptr(&icon)
	}
	assert imgui.WindowClass.from_c(wc.c()) == wc
	assert wc.c().PlatformIconData == voidptr(&icon)
	m := C.ImGuiPlatformMonitor_ImGuiPlatformMonitor()
	assert imgui.PlatformMonitor.from_c(*m) == imgui.PlatformMonitor{}
	C.ImGuiPlatformMonitor_destroy(m)
	d := C.ImGuiPlatformImeData_ImGuiPlatformImeData()
	assert imgui.PlatformImeData.from_c(*d) == imgui.PlatformImeData{}
	C.ImGuiPlatformImeData_destroy(d)
	ime := imgui.PlatformImeData{true, true, imgui.vec2(1, 2), 14, 9}
	assert imgui.PlatformImeData.from_c(ime.c()) == ime
	mon := imgui.PlatformMonitor{imgui.vec2(0, 0), imgui.vec2(10, 20), imgui.vec2(0, 1), imgui.vec2(10, 19), 2, unsafe { nil }}
	assert imgui.PlatformMonitor.from_c(mon.c()) == mon
}

struct ViewportProbe {
mut:
	window_vp    []u32
	forced_vp    []u32
	menu         bool
	outside_vp   u32
	outside_name string
	outside_pos  imgui.Vec2
	outside_size imgui.Vec2
	guest_vp     u32
}

fn test_viewports_without_multi_viewport() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut main_vp := C.igGetMainViewport()
	main_id := main_vp.ID
	mut p := &ViewportProbe{}
	ui := fn [mut p, main_id] (mut h testing.Harness) {
		p.window_vp << imgui.window_viewport().ID
		if p.menu && imgui.begin_main_menu_bar() {
			imgui.end_main_menu_bar()
		}
		imgui.set_next_window_viewport(main_id)
		imgui.begin('forced', flags: .no_saved_settings)
		p.forced_vp << imgui.window_viewport().ID
		imgui.end()
	}
	h.frame(ui)
	// Without multi-viewport these do nothing, but they are valid after every frame.
	imgui.update_platform_windows()
	imgui.render_platform_windows_default()
	assert p.window_vp == [main_id]
	assert p.forced_vp == [main_id]
	pio := imgui.platform_io()
	assert pio.viewports().map(it.ID) == [main_id]
	assert pio.monitors() == []
	assert main_vp.pos() == imgui.vec2(0, 0)
	assert main_vp.size() == imgui.vec2(800, 600)
	assert main_vp.center() == imgui.vec2(400, 300)
	assert main_vp.work_pos() == imgui.vec2(0, 0)
	assert main_vp.work_size() == imgui.vec2(800, 600)
	assert main_vp.work_center() == main_vp.center()
	assert main_vp.debug_name() == 'n/a' // no window owns the main viewport
	if vp := imgui.find_viewport_by_id(main_id) {
		assert vp.ID == main_id
	} else {
		assert false, 'main viewport not found by id'
	}
	assert imgui.find_viewport_by_id(0xdeadbeef) == none
	marker, other := 1, 2
	main_vp.PlatformHandle = voidptr(&marker)
	if vp := imgui.find_viewport_by_platform_handle(voidptr(&marker)) {
		assert vp.ID == main_id
	} else {
		assert false, 'main viewport not found by its platform handle'
	}
	assert imgui.find_viewport_by_platform_handle(voidptr(&other)) == none
	// A main menu bar takes its height off the work area.
	p.menu = true
	h.run(2, ui)
	assert main_vp.work_pos().y > 0
	assert main_vp.work_size().y == 600 - main_vp.work_pos().y
	assert main_vp.work_center().y > main_vp.center().y
	// destroy_platform_windows() lets go of the platform handles.
	imgui.destroy_platform_windows()
	assert imgui.find_viewport_by_platform_handle(voidptr(&marker)) == none
}

// A fake platform backend: it records what Dear ImGui asks of it. It is reached through
// io.UserData, as the callbacks are plain C functions.
struct FakePlatform {
mut:
	created       []u32
	destroyed     []u32
	shown         []u32
	titles        []string
	positions     []imgui.Vec2
	sizes         []imgui.Vec2
	renders       []u32
	render_args   []voidptr
	renderer_args []voidptr
	swaps         int
	ime           []imgui.PlatformImeData
}

fn fake() &FakePlatform {
	return unsafe { &FakePlatform(imgui.io().UserData) }
}

fn fake_create_window(mut vp C.ImGuiViewport) {
	mut f := fake()
	f.created << vp.ID
	vp.PlatformUserData = voidptr(f)
	vp.PlatformHandle = voidptr(&vp)
}

fn fake_destroy_window(mut vp C.ImGuiViewport) {
	mut f := fake()
	f.destroyed << vp.ID
	vp.PlatformUserData = unsafe { nil }
}

fn fake_show_window(vp &C.ImGuiViewport) {
	mut f := fake()
	f.shown << vp.ID
}

fn fake_set_window_pos(_ &C.ImGuiViewport, pos C.ImVec2_c) {
	mut f := fake()
	f.positions << imgui.Vec2.from_c(pos)
}

fn fake_get_window_pos(vp &C.ImGuiViewport) C.ImVec2_c {
	return vp.Pos
}

fn fake_set_window_size(_ &C.ImGuiViewport, size C.ImVec2_c) {
	mut f := fake()
	f.sizes << imgui.Vec2.from_c(size)
}

fn fake_get_window_size(vp &C.ImGuiViewport) C.ImVec2_c {
	return vp.Size
}

fn fake_set_window_title(_ &C.ImGuiViewport, title &char) {
	mut f := fake()
	f.titles << unsafe { cstring_to_vstring(title) }
}

fn fake_render_window(vp &C.ImGuiViewport, arg voidptr) {
	mut f := fake()
	f.renders << vp.ID
	f.render_args << arg
}

fn fake_renderer_render_window(_ &C.ImGuiViewport, arg voidptr) {
	mut f := fake()
	f.renderer_args << arg
}

fn fake_swap_buffers(_ &C.ImGuiViewport, _ voidptr) {
	mut f := fake()
	f.swaps++
}

fn fake_set_ime_data(_ &C.ImGuiContext, _ &C.ImGuiViewport, data &C.ImGuiPlatformImeData) {
	mut f := fake()
	f.ime << imgui.PlatformImeData.from_c(*data)
}

// install_fake_platform makes the current context think it has a platform and a
// renderer backend with multi-viewport support, on one 1920x1080 monitor.
fn install_fake_platform(mut f FakePlatform) {
	mut gio := imgui.io()
	gio.UserData = voidptr(f)
	gio.BackendFlags = gio.BackendFlags | .platform_has_viewports | .renderer_has_viewports
	mut pio := imgui.platform_io()
	pio.Platform_CreateWindow = voidptr(fake_create_window)
	pio.Platform_DestroyWindow = voidptr(fake_destroy_window)
	pio.Platform_ShowWindow = voidptr(fake_show_window)
	pio.Platform_SetWindowPos = voidptr(fake_set_window_pos)
	pio.Platform_GetWindowPos = voidptr(fake_get_window_pos)
	pio.Platform_SetWindowSize = voidptr(fake_set_window_size)
	pio.Platform_GetWindowSize = voidptr(fake_get_window_size)
	pio.Platform_SetWindowTitle = voidptr(fake_set_window_title)
	pio.Platform_RenderWindow = voidptr(fake_render_window)
	pio.Renderer_RenderWindow = voidptr(fake_renderer_render_window)
	pio.Platform_SwapBuffers = voidptr(fake_swap_buffers)
	// Dear ImGui frees the monitor list with its allocator.
	mon := unsafe { &C.ImGuiPlatformMonitor(C.igMemAlloc(sizeof(C.ImGuiPlatformMonitor))) }
	unsafe {
		*mon = imgui.PlatformMonitor{
			main_size: imgui.vec2(1920, 1080)
			work_size: imgui.vec2(1920, 1040)
		}.c()
	}
	pio.Monitors.Data = mon
	pio.Monitors.Size = 1
	pio.Monitors.Capacity = 1
	mut main_vp := C.igGetMainViewport()
	main_vp.PlatformHandle = voidptr(f)
}

fn test_multi_viewport_with_a_fake_platform() {
	mut h := testing.Harness.new(window: false, config_flags: .viewports_enable)
	defer {
		h.free()
	}
	mut f := &FakePlatform{}
	install_fake_platform(mut f)
	main_id := C.igGetMainViewport().ID
	mut p := &ViewportProbe{}
	ui := fn [mut p, main_id] (mut h testing.Harness) {
		imgui.set_next_window_pos(imgui.vec2(20, 20), .always, imgui.vec2(0, 0))
		imgui.begin('inside', flags: .no_saved_settings)
		p.window_vp << imgui.window_viewport().ID
		imgui.end()
		// Outside the main viewport (800x600): it gets a viewport of its own.
		imgui.set_next_window_pos(imgui.vec2(1000, 100), .always, imgui.vec2(0, 0))
		imgui.set_next_window_size(imgui.vec2(200, 100), .always)
		imgui.begin('outside', flags: .no_saved_settings)
		vp := imgui.window_viewport()
		p.outside_vp = vp.ID
		p.outside_name = vp.debug_name()
		p.outside_pos = vp.pos()
		p.outside_size = vp.size()
		imgui.end()
		if p.outside_vp != main_id {
			// A window inside the main viewport's area, put into the other viewport.
			imgui.set_next_window_viewport(p.outside_vp)
			imgui.set_next_window_pos(imgui.vec2(1010, 110), .always, imgui.vec2(0, 0))
			imgui.begin('guest', flags: .no_saved_settings)
			p.guest_vp = imgui.window_viewport().ID
			imgui.end()
		}
	}
	platform_arg := voidptr(&p)
	renderer_arg := voidptr(&f)
	for _ in 0 .. 4 {
		h.frame(ui)
		imgui.update_platform_windows()
		imgui.render_platform_windows_default(
			platform_render_arg: platform_arg
			renderer_render_arg: renderer_arg
		)
	}
	pio := imgui.platform_io()
	assert pio.monitors().len == 1
	assert pio.monitors()[0].main_size == imgui.vec2(1920, 1080)
	assert p.window_vp.all(it == main_id)
	assert p.outside_vp != main_id
	assert p.outside_name == 'outside'
	assert p.outside_pos == imgui.vec2(1000, 100)
	assert p.outside_size == imgui.vec2(200, 100)
	assert p.guest_vp == p.outside_vp
	assert pio.viewports().map(it.ID) == [main_id, p.outside_vp]
	// update_platform_windows() created and showed one platform window, at the
	// viewport's place, with the window's title.
	assert f.created == [p.outside_vp]
	assert f.shown == [p.outside_vp]
	assert imgui.vec2(1000, 100) in f.positions
	assert imgui.vec2(200, 100) in f.sizes
	assert 'outside' in f.titles
	// render_platform_windows_default() drew and presented it (not the main viewport)
	// with the given arguments.
	assert f.renders.len > 0 && f.renders.all(it == p.outside_vp)
	assert f.render_args.all(it == platform_arg)
	assert f.renderer_args.len == f.renders.len && f.renderer_args.all(it == renderer_arg)
	assert f.swaps == f.renders.len
	vp := imgui.find_viewport_by_id(p.outside_vp) or { panic('no viewport ${p.outside_vp}') }
	assert vp.PlatformWindowCreated
	found := imgui.find_viewport_by_platform_handle(vp.PlatformHandle) or {
		panic('viewport not found by its platform handle')
	}
	assert found.ID == p.outside_vp
	// destroy_platform_windows() destroys them all, the main viewport's too.
	imgui.destroy_platform_windows()
	assert p.outside_vp in f.destroyed
	assert main_id in f.destroyed
	assert !vp.PlatformWindowCreated
}

struct ViewportDockProbe {
mut:
	outside_vp  u32
	ds          u32
	docked      bool
	docked_vp   u32
	docked_pos  imgui.Vec2
	docked_size imgui.Vec2
}

fn test_dock_space_over_a_secondary_viewport() {
	mut h := testing.Harness.new(
		window:       false
		config_flags: .viewports_enable | .docking_enable
	)
	defer {
		h.free()
	}
	mut f := &FakePlatform{}
	install_fake_platform(mut f)
	main_id := C.igGetMainViewport().ID
	mut p := &ViewportDockProbe{}
	ui := fn [mut p, main_id] (mut h testing.Harness) {
		// Outside the main viewport (800x600): it gets a viewport of its own.
		imgui.set_next_window_pos(imgui.vec2(1000, 100), .always, imgui.vec2(0, 0))
		imgui.set_next_window_size(imgui.vec2(400, 300), .always)
		imgui.begin('outside', flags: .no_saved_settings | .no_docking)
		p.outside_vp = imgui.window_viewport().ID
		imgui.end()
		if p.outside_vp == main_id {
			return
		}
		vp := imgui.find_viewport_by_id(p.outside_vp) or { return }
		p.ds = imgui.dock_space_over_viewport(dockspace_id: 555, viewport: vp)
		imgui.set_next_window_dock_id(p.ds)
		imgui.begin('docked', flags: .no_saved_settings)
		p.docked = imgui.is_window_docked()
		p.docked_vp = imgui.window_viewport().ID
		p.docked_pos = imgui.window_pos()
		p.docked_size = imgui.window_size()
		imgui.end()
	}
	for _ in 0 .. 5 {
		h.frame(ui)
		imgui.update_platform_windows()
	}
	assert p.outside_vp != main_id
	assert p.ds == 555
	assert p.docked
	// The dock space covers the given viewport, so the window docked into it is there.
	assert p.docked_vp == p.outside_vp
	assert p.docked_pos == imgui.vec2(1000, 100)
	assert p.docked_size == imgui.vec2(400, 300)
	imgui.destroy_platform_windows()
}

struct ImeProbe {
mut:
	text imgui.TextBuffer
}

fn test_platform_ime_data_reaches_the_platform() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut f := &FakePlatform{}
	mut gio := imgui.io()
	gio.UserData = voidptr(f)
	mut pio := imgui.platform_io()
	pio.Platform_SetImeDataFn = voidptr(fake_set_ime_data)
	mut p := &ImeProbe{
		text: imgui.TextBuffer.new('')
	}
	ui := fn [mut p] (mut h testing.Harness) {
		imgui.input_text('field', mut p.text)
		h.record('field')
	}
	h.frame(ui)
	h.click_item('field', ui)
	h.frame(ui)
	assert f.ime.len > 0
	last := f.ime.last()
	assert last.want_text_input
	assert last.want_visible
	assert h.item('field').contains(last.input_pos)
	assert last.input_line_height > 0
	assert last.viewport_id == C.igGetMainViewport().ID
	pio.Platform_SetImeDataFn = unsafe { nil }
}
