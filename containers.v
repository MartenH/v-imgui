module imgui

// Tables, tab bars, popups and menus. A begin_*() that returns bool needs its end_*()
// only when it returned true (unlike begin()/begin_child(), whose end is always needed).

// ---- tables

@[params]
pub struct TableCfg {
pub:
	flags       TableFlags
	outer_size  Vec2
	inner_width f32
}

// begin_table starts a table with `columns` columns.
pub fn begin_table(id string, columns int, cfg TableCfg) bool {
	return C.igBeginTable(cstr(id), i32(columns), cfg.flags, cfg.outer_size.c(), cfg.inner_width)
}

pub fn end_table() {
	C.igEndTable()
}

@[params]
pub struct ColumnCfg {
pub:
	flags   TableColumnFlags
	width   f32 // fixed width, or stretch weight with .width_stretch
	user_id u32 // reported back in sort specs
}

pub fn table_setup_column(label string, cfg ColumnCfg) {
	C.igTableSetupColumn(cstr(label), cfg.flags, cfg.width, cfg.user_id)
}

// table_setup_scroll_freeze keeps the first `cols` columns and `rows` rows visible.
pub fn table_setup_scroll_freeze(cols int, rows int) {
	C.igTableSetupScrollFreeze(i32(cols), i32(rows))
}

pub fn table_headers_row() {
	C.igTableHeadersRow()
}

@[params]
pub struct RowCfg {
pub:
	flags      TableRowFlags
	min_height f32
}

pub fn table_next_row(cfg RowCfg) {
	C.igTableNextRow(cfg.flags, cfg.min_height)
}

// table_next_column moves to the next cell; false when it is not visible.
pub fn table_next_column() bool {
	return C.igTableNextColumn()
}

pub fn table_set_column_index(i int) bool {
	return C.igTableSetColumnIndex(i32(i))
}

pub struct SortSpec {
pub:
	column_index int
	user_id      u32
	ascending    bool
}

// table_sort_specs returns the sort order when it changed since the last call (call
// it after the columns are set up); none when the table is not sortable or unchanged.
pub fn table_sort_specs() ?[]SortSpec {
	specs := C.igTableGetSortSpecs()
	if specs == unsafe { nil } || !specs.SpecsDirty {
		return none
	}
	mut out := []SortSpec{cap: int(specs.SpecsCount)}
	// Specs is a `const ImGuiTableColumnSortSpecs*`; V cannot declare const.
	all := C.vimgui_unconst_ImGuiTableColumnSortSpecs(specs.Specs)
	for i in 0 .. int(specs.SpecsCount) {
		s := unsafe { &all[i] }
		out << SortSpec{
			column_index: int(s.ColumnIndex)
			user_id:      s.ColumnUserID
			// SortDirection is 1 byte in C++ but int-sized in cimgui's C mode, so it is
			// read through its accessor (the C field would include padding bytes).
			ascending:    s.get_sort_direction() == .ascending
		}
	}
	unsafe {
		specs.SpecsDirty = false
	}
	return out
}

// ---- tab bars

@[params]
pub struct TabBarCfg {
pub:
	flags TabBarFlags
}

pub fn begin_tab_bar(id string, cfg TabBarCfg) bool {
	return C.igBeginTabBar(cstr(id), cfg.flags)
}

pub fn end_tab_bar() {
	C.igEndTabBar()
}

@[params]
pub struct TabItemCfg {
pub:
	flags TabItemFlags
}

// begin_tab_item returns true while the tab is selected; then call end_tab_item().
pub fn begin_tab_item(label string, cfg TabItemCfg) bool {
	return C.igBeginTabItem(cstr(label), unsafe { nil }, cfg.flags)
}

// begin_tab_item_closable shows a close button that sets `open` to false.
pub fn begin_tab_item_closable(label string, open &bool, cfg TabItemCfg) bool {
	return C.igBeginTabItem(cstr(label), open, cfg.flags)
}

pub fn end_tab_item() {
	C.igEndTabItem()
}

pub fn tab_item_button(label string, cfg TabItemCfg) bool {
	return C.igTabItemButton(cstr(label), cfg.flags)
}

// ---- popups

@[params]
pub struct PopupCfg {
pub:
	// For begin_popup_context_*(), the mouse button is a value, not a set of bits: pass
	// one of popup_flags_mouse_button_left / _right / _middle (none: right).
	flags PopupFlags
}

// open_popup marks popup `id` as open; draw it with begin_popup(id) every frame.
pub fn open_popup(id string, cfg PopupCfg) {
	C.igOpenPopup_Str(cstr(id), cfg.flags)
}

// begin_popup draws popup `id` while it is open; call end_popup() when it returns true.
pub fn begin_popup(id string, cfg WindowCfg) bool {
	return C.igBeginPopup(cstr(id), cfg.flags)
}

// begin_popup_modal starts a modal dialog (blocks the rest of the UI).
pub fn begin_popup_modal(name string, cfg WindowCfg) bool {
	return C.igBeginPopupModal(cstr(name), unsafe { nil }, cfg.flags)
}

// begin_popup_modal_closable is begin_popup_modal() with a close button. Dear ImGui
// sets `open` to false while the popup is not open: set it to true when you open it.
pub fn begin_popup_modal_closable(name string, open &bool, cfg WindowCfg) bool {
	return C.igBeginPopupModal(cstr(name), open, cfg.flags)
}

// begin_popup_context_item opens on a right-click of the last item ('' id: the item's);
// another button with e.g. `flags: imgui.popup_flags_mouse_button_left`.
pub fn begin_popup_context_item(id string, cfg PopupCfg) bool {
	// Dear ImGui treats no mouse button as the right button.
	return C.igBeginPopupContextItem(opt_cstr(id), cfg.flags)
}

// begin_popup_context_window opens on a right-click in the current window (see
// begin_popup_context_item for other buttons).
pub fn begin_popup_context_window(id string, cfg PopupCfg) bool {
	return C.igBeginPopupContextWindow(opt_cstr(id), cfg.flags)
}

pub fn end_popup() {
	C.igEndPopup()
}

pub fn close_current_popup() {
	C.igCloseCurrentPopup()
}

pub fn is_popup_open(id string) bool {
	return C.igIsPopupOpen_Str(cstr(id), unsafe { PopupFlags(0) })
}

// ---- menus

pub fn begin_main_menu_bar() bool {
	return C.igBeginMainMenuBar()
}

pub fn end_main_menu_bar() {
	C.igEndMainMenuBar()
}

// begin_menu_bar needs WindowFlags.menu_bar on the window.
pub fn begin_menu_bar() bool {
	return C.igBeginMenuBar()
}

pub fn end_menu_bar() {
	C.igEndMenuBar()
}

pub fn begin_menu(label string, enabled bool) bool {
	return C.igBeginMenu(cstr(label), enabled)
}

pub fn end_menu() {
	C.igEndMenu()
}

@[params]
pub struct MenuItemCfg {
pub:
	shortcut string // only displayed; handle the key with shortcut()
	selected bool
	enabled  bool = true
}

// menu_item returns true when the item is activated.
pub fn menu_item(label string, cfg MenuItemCfg) bool {
	return C.igMenuItem_Bool(cstr(label), opt_cstr(cfg.shortcut), cfg.selected, cfg.enabled)
}

// menu_item_toggle flips `selected` when activated.
pub fn menu_item_toggle(label string, selected &bool, cfg MenuItemCfg) bool {
	return C.igMenuItem_BoolPtr(cstr(label), opt_cstr(cfg.shortcut), selected, cfg.enabled)
}
