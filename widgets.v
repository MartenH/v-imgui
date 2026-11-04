module imgui

// Windows, layout and widgets. Labels and ids are V strings; '##' and '###' work as in
// Dear ImGui (the part after '##' is only used for the id).

// ---- windows

@[params]
pub struct WindowCfg {
pub:
	flags WindowFlags
}

// begin starts window `name`. Always call end(), even when it returns false (the window
// is collapsed or clipped).
pub fn begin(name string, cfg WindowCfg) bool {
	return C.igBegin(cstr(name), unsafe { nil }, cfg.flags)
}

// begin_closable is begin() with a close button that sets `open` to false.
pub fn begin_closable(name string, open &bool, cfg WindowCfg) bool {
	return C.igBegin(cstr(name), open, cfg.flags)
}

pub fn end() {
	C.igEnd()
}

@[params]
pub struct ChildCfg {
pub:
	size         Vec2 // 0: fill the remaining space on that axis
	child_flags  ChildFlags
	window_flags WindowFlags
}

// begin_child starts a scrolling region. Always call end_child().
pub fn begin_child(id string, cfg ChildCfg) bool {
	return C.igBeginChild_Str(cstr(id), cfg.size.c(), cfg.child_flags, cfg.window_flags)
}

pub fn end_child() {
	C.igEndChild()
}

// set_next_window_pos places the next window; `pivot` (0,0)=top-left .. (1,1)=bottom-right.
pub fn set_next_window_pos(pos Vec2, cond Cond, pivot Vec2) {
	C.igSetNextWindowPos(pos.c(), cond, pivot.c())
}

pub fn set_next_window_size(size Vec2, cond Cond) {
	C.igSetNextWindowSize(size.c(), cond)
}

pub fn set_next_window_focus() {
	C.igSetNextWindowFocus()
}

// set_next_window_fullscreen makes the next window cover the main viewport's work area
// (below the main menu bar); combine with WindowFlags for a borderless app window.
pub fn set_next_window_fullscreen() {
	vp := C.igGetMainViewport()
	C.igSetNextWindowPos(vp.WorkPos, .always, C.ImVec2_c{})
	C.igSetNextWindowSize(vp.WorkSize, .always)
}

// fullscreen_window_flags are the flags for a window that is the whole app.
pub const fullscreen_window_flags = WindowFlags.no_title_bar | .no_resize | .no_move | .no_collapse | .no_bring_to_front_on_focus | .no_saved_settings

pub fn window_size() Vec2 {
	return Vec2.from_c(C.igGetWindowSize())
}

pub fn window_pos() Vec2 {
	return Vec2.from_c(C.igGetWindowPos())
}

@[params]
pub struct FocusedCfg {
pub:
	flags FocusedFlags
}

@[params]
pub struct HoveredCfg {
pub:
	flags HoveredFlags
}

pub fn is_window_focused(cfg FocusedCfg) bool {
	return C.igIsWindowFocused(cfg.flags)
}

pub fn is_window_hovered(cfg HoveredCfg) bool {
	return C.igIsWindowHovered(cfg.flags)
}

// ---- layout

@[params]
pub struct SameLineCfg {
pub:
	offset_from_start_x f32
	spacing             f32 = -1
}

// same_line puts the next item on the same line as the previous one.
pub fn same_line(cfg SameLineCfg) {
	C.igSameLine(cfg.offset_from_start_x, cfg.spacing)
}

pub fn new_line() {
	C.igNewLine()
}

pub fn separator() {
	C.igSeparator()
}

pub fn spacing() {
	C.igSpacing()
}

pub fn dummy(size Vec2) {
	C.igDummy(size.c())
}

// indent moves following items right by `w` (0: the style's indent spacing).
pub fn indent(w f32) {
	C.igIndent(w)
}

pub fn unindent(w f32) {
	C.igUnindent(w)
}

pub fn begin_group() {
	C.igBeginGroup()
}

pub fn end_group() {
	C.igEndGroup()
}

// align_text_to_frame_padding lines text up with framed widgets on the same line.
pub fn align_text_to_frame_padding() {
	C.igAlignTextToFramePadding()
}

// push_item_width sets the width of following widgets (>0 pixels, <0 from the right
// edge). Pair with pop_item_width().
pub fn push_item_width(w f32) {
	C.igPushItemWidth(w)
}

pub fn pop_item_width() {
	C.igPopItemWidth()
}

pub fn set_next_item_width(w f32) {
	C.igSetNextItemWidth(w)
}

// content_region_avail is the space left in the current window or column.
pub fn content_region_avail() Vec2 {
	return Vec2.from_c(C.igGetContentRegionAvail())
}

pub fn cursor_pos() Vec2 {
	return Vec2.from_c(C.igGetCursorPos())
}

pub fn set_cursor_pos(p Vec2) {
	C.igSetCursorPos(p.c())
}

pub fn cursor_screen_pos() Vec2 {
	return Vec2.from_c(C.igGetCursorScreenPos())
}

pub fn set_cursor_screen_pos(p Vec2) {
	C.igSetCursorScreenPos(p.c())
}

pub fn frame_height() f32 {
	return C.igGetFrameHeight()
}

pub fn frame_height_with_spacing() f32 {
	return C.igGetFrameHeightWithSpacing()
}

// push_id scopes the ids of following widgets (for rows with equal labels).
pub fn push_id(id string) {
	C.igPushID_StrStr(cstr(id), cend(id))
}

pub fn push_id_int(id int) {
	C.igPushID_Int(i32(id))
}

pub fn pop_id() {
	C.igPopID()
}

pub fn get_id(id string) u32 {
	return C.igGetID_StrStr(cstr(id), cend(id))
}

// ---- style

pub fn push_style_color(idx Col, col Vec4) {
	C.igPushStyleColor_Vec4(idx, col.c())
}

pub fn pop_style_color(count int) {
	C.igPopStyleColor(i32(count))
}

pub fn push_style_var(idx StyleVar, v f32) {
	C.igPushStyleVar_Float(idx, v)
}

pub fn push_style_var_vec2(idx StyleVar, v Vec2) {
	C.igPushStyleVar_Vec2(idx, v.c())
}

pub fn pop_style_var(count int) {
	C.igPopStyleVar(i32(count))
}

// begin_disabled greys out and disables following widgets when `disabled`.
pub fn begin_disabled(disabled bool) {
	C.igBeginDisabled(disabled)
}

pub fn end_disabled() {
	C.igEndDisabled()
}

// ---- widgets

@[params]
pub struct ButtonCfg {
pub:
	size Vec2 // 0: fit the label
}

// button returns true on the frame the button is clicked (mouse released over it).
pub fn button(label string, cfg ButtonCfg) bool {
	return C.igButton(cstr(label), cfg.size.c())
}

pub fn small_button(label string) bool {
	return C.igSmallButton(cstr(label))
}

pub fn invisible_button(id string, size Vec2) bool {
	return C.igInvisibleButton(cstr(id), size.c(), unsafe { ButtonFlags(0) })
}

pub fn arrow_button(id string, dir Dir) bool {
	return C.igArrowButton(cstr(id), dir)
}

// checkbox toggles `v` when clicked and returns true then.
pub fn checkbox(label string, v &bool) bool {
	return C.igCheckbox(cstr(label), v)
}

pub fn radio_button(label string, active bool) bool {
	return C.igRadioButton_Bool(cstr(label), active)
}

@[params]
pub struct SelectableCfg {
pub:
	flags SelectableFlags
	size  Vec2
}

// selectable draws a selectable row; returns true when clicked.
pub fn selectable(label string, selected bool, cfg SelectableCfg) bool {
	return C.igSelectable_Bool(cstr(label), selected, cfg.flags, cfg.size.c())
}

// selectable_toggle flips `selected` when clicked.
pub fn selectable_toggle(label string, selected &bool, cfg SelectableCfg) bool {
	return C.igSelectable_BoolPtr(cstr(label), selected, cfg.flags, cfg.size.c())
}

// progress_bar draws a bar filled to `fraction` (0..1) with an optional overlay text.
pub fn progress_bar(fraction f32, size Vec2, overlay string) {
	C.igProgressBar(fraction, size.c(), opt_cstr(overlay))
}

pub fn bullet() {
	C.igBullet()
}

@[params]
pub struct SliderCfg {
pub:
	format string
	flags  SliderFlags
}

pub fn slider_float(label string, v &f32, min f32, max f32, cfg SliderCfg) bool {
	return C.igSliderFloat(cstr(label), v, min, max, if cfg.format == '' {
		c'%.3f'
	} else {
		cstr(cfg.format)
	}, cfg.flags)
}

pub fn slider_int(label string, v &int, min int, max int, cfg SliderCfg) bool {
	mut x := i32(*v)
	changed := C.igSliderInt(cstr(label), &x, i32(min), i32(max), if cfg.format == '' {
		c'%d'
	} else {
		cstr(cfg.format)
	}, cfg.flags)
	unsafe {
		*v = int(x)
	}
	return changed
}

pub fn drag_float(label string, v &f32, speed f32, min f32, max f32, cfg SliderCfg) bool {
	return C.igDragFloat(cstr(label), v, speed, min, max, if cfg.format == '' {
		c'%.3f'
	} else {
		cstr(cfg.format)
	}, cfg.flags)
}

pub fn input_int(label string, v &int) bool {
	mut x := i32(*v)
	changed := C.igInputInt(cstr(label), &x, 1, 100, unsafe { InputTextFlags(0) })
	unsafe {
		*v = int(x)
	}
	return changed
}

pub fn input_float(label string, v &f32) bool {
	return C.igInputFloat(cstr(label), v, 0, 0, c'%.3f', unsafe { InputTextFlags(0) })
}

// color_edit4 edits an RGBA colour (Vec4 has the layout of float[4]).
pub fn color_edit4(label string, col &Vec4) bool {
	return C.igColorEdit4(cstr(label), unsafe { &f32(col) }, unsafe { ColorEditFlags(0) })
}

// ---- combo

@[params]
pub struct ComboCfg {
pub:
	flags ComboFlags
}

// begin_combo opens a combo box showing `preview`; add selectable() items, then
// end_combo() (only when it returned true).
pub fn begin_combo(label string, preview string, cfg ComboCfg) bool {
	return C.igBeginCombo(cstr(label), cstr(preview), cfg.flags)
}

pub fn end_combo() {
	C.igEndCombo()
}

// combo picks one of `items` into `current`; returns true when it changed.
pub fn combo(label string, current &int, items []string) bool {
	cur := *current
	preview := if cur >= 0 && cur < items.len { items[cur] } else { '' }
	mut changed := false
	if C.igBeginCombo(cstr(label), cstr(preview), unsafe { ComboFlags(0) }) {
		for i, it in items {
			push_id_int(i)
			if selectable(it, i == cur) {
				unsafe {
					*current = i
				}
				changed = true
			}
			if i == cur {
				C.igSetItemDefaultFocus()
			}
			pop_id()
		}
		C.igEndCombo()
	}
	return changed
}

// ---- trees and headers

pub fn tree_node(label string) bool {
	return C.igTreeNode_Str(cstr(label))
}

@[params]
pub struct TreeCfg {
pub:
	flags TreeNodeFlags
}

pub fn tree_node_ex(label string, cfg TreeCfg) bool {
	return C.igTreeNodeEx_Str(cstr(label), cfg.flags)
}

pub fn tree_pop() {
	C.igTreePop()
}

pub fn collapsing_header(label string, cfg TreeCfg) bool {
	return C.igCollapsingHeader_TreeNodeFlags(cstr(label), cfg.flags)
}

pub fn set_next_item_open(open bool, cond Cond) {
	C.igSetNextItemOpen(open, cond)
}

// ---- tooltips

// set_item_tooltip shows `s` as a tooltip when the last item is hovered.
pub fn set_item_tooltip(s string) {
	if C.igBeginItemTooltip() {
		C.igTextUnformatted(cstr(s), cend(s))
		C.igEndTooltip()
	}
}

// begin_tooltip starts a tooltip window; end it with end_tooltip() when it returns true.
pub fn begin_tooltip() bool {
	return C.igBeginTooltip()
}

pub fn begin_item_tooltip() bool {
	return C.igBeginItemTooltip()
}

pub fn end_tooltip() {
	C.igEndTooltip()
}

// ---- item and mouse queries

pub fn is_item_hovered(cfg HoveredCfg) bool {
	return C.igIsItemHovered(cfg.flags)
}

pub fn is_item_clicked(button MouseButton) bool {
	return C.igIsItemClicked(button)
}

pub fn is_item_active() bool {
	return C.igIsItemActive()
}

pub fn is_item_focused() bool {
	return C.igIsItemFocused()
}

pub fn is_item_visible() bool {
	return C.igIsItemVisible()
}

pub fn is_item_edited() bool {
	return C.igIsItemEdited()
}

pub fn is_item_deactivated_after_edit() bool {
	return C.igIsItemDeactivatedAfterEdit()
}

pub fn item_rect_min() Vec2 {
	return Vec2.from_c(C.igGetItemRectMin())
}

pub fn item_rect_max() Vec2 {
	return Vec2.from_c(C.igGetItemRectMax())
}

pub fn item_rect_size() Vec2 {
	return Vec2.from_c(C.igGetItemRectSize())
}

pub fn set_item_default_focus() {
	C.igSetItemDefaultFocus()
}

// set_keyboard_focus_here focuses the next widget (offset 0) or a later one.
pub fn set_keyboard_focus_here(offset int) {
	C.igSetKeyboardFocusHere(i32(offset))
}

pub fn is_mouse_clicked(button MouseButton) bool {
	return C.igIsMouseClicked_Bool(button, false)
}

pub fn is_mouse_double_clicked(button MouseButton) bool {
	return C.igIsMouseDoubleClicked_Nil(button)
}

pub fn mouse_pos() Vec2 {
	return Vec2.from_c(C.igGetMousePos())
}

// ---- keyboard

// chord combines modifier keys and a key: chord(.mod_ctrl, .s) is Ctrl+S.
pub fn chord(keys ...Key) i32 {
	mut c := i32(0)
	for k in keys {
		c |= i32(k)
	}
	return c
}

pub fn is_key_pressed(key Key) bool {
	return C.igIsKeyPressed_Bool(key, true)
}

pub fn is_key_down(key Key) bool {
	return C.igIsKeyDown_Nil(key)
}

@[params]
pub struct ShortcutCfg {
pub:
	flags InputFlags // e.g. .route_global to fire from anywhere in the app
}

// shortcut returns true when `key_chord` (see chord()) is pressed and routed to the
// current window (or anywhere, with flags: .route_global).
pub fn shortcut(key_chord i32, cfg ShortcutCfg) bool {
	return C.igShortcut_Nil(key_chord, cfg.flags)
}

// ---- scrolling

pub fn scroll_y() f32 {
	return C.igGetScrollY()
}

pub fn scroll_max_y() f32 {
	return C.igGetScrollMaxY()
}

pub fn set_scroll_y(y f32) {
	C.igSetScrollY_Float(y)
}

// set_scroll_here_y scrolls so the cursor is at `ratio` of the view (0 top, 1 bottom).
pub fn set_scroll_here_y(ratio f32) {
	C.igSetScrollHereY(ratio)
}

// ---- clipboard

pub fn set_clipboard_text(s string) {
	C.igSetClipboardText(cstr(s))
}

pub fn clipboard_text() string {
	return vstring(C.igGetClipboardText())
}

// ---- list clipper

// ListClipper lays out only the visible rows of a long list:
//
//   mut clip := imgui.ListClipper.new(items.len)
//   for clip.step() {
//       for i in clip.start() .. clip.end() { imgui.text(items[i]) }
//   }
//   clip.free()
pub struct ListClipper {
mut:
	ptr &C.ImGuiListClipper
}

// ListClipper.new starts clipping `count` rows of height `row_height` (<=0: measured
// from the first row).
pub fn ListClipper.new(count int, row_height f32) ListClipper {
	ptr := C.ImGuiListClipper_ImGuiListClipper()
	C.ImGuiListClipper_Begin(ptr, i32(count), if row_height > 0 { row_height } else { -1 })
	return ListClipper{ptr}
}

// raw returns the ImGuiListClipper, for calling cimgui directly.
pub fn (l &ListClipper) raw() &C.ImGuiListClipper {
	return l.ptr
}

pub fn (mut l ListClipper) step() bool {
	return C.ImGuiListClipper_Step(l.ptr)
}

pub fn (l &ListClipper) start() int {
	return int(l.ptr.DisplayStart)
}

pub fn (l &ListClipper) end() int {
	return int(l.ptr.DisplayEnd)
}

// free ends the clipper and frees it.
pub fn (mut l ListClipper) free() {
	if l.ptr != unsafe { nil } {
		C.ImGuiListClipper_End(l.ptr)
		C.ImGuiListClipper_destroy(l.ptr)
		l.ptr = unsafe { nil }
	}
}
