module imgui

// Text. Every function here draws V strings as plain text: they are passed to Dear
// ImGui as (begin, end) pointers or as the argument of a constant "%.*s" format, never
// as a format string, so '%' in user data is printed as is.

// text draws `s` (may contain newlines).
pub fn text(s string) {
	C.igTextUnformatted(cstr(s), cend(s))
}

// text_wrapped draws `s` wrapped at the right edge of the window or column.
pub fn text_wrapped(s string) {
	C.igPushTextWrapPos(0)
	C.igTextUnformatted(cstr(s), cend(s))
	C.igPopTextWrapPos()
}

// text_wrapped_at draws `s` wrapped at local x position `wrap_x` (0: the window edge).
pub fn text_wrapped_at(s string, wrap_x f32) {
	C.igPushTextWrapPos(wrap_x)
	C.igTextUnformatted(cstr(s), cend(s))
	C.igPopTextWrapPos()
}

// text_colored draws `s` in colour `col`.
pub fn text_colored(col Vec4, s string) {
	C.igPushStyleColor_Vec4(.text, col.c())
	C.igTextUnformatted(cstr(s), cend(s))
	C.igPopStyleColor(1)
}

// text_disabled draws `s` in the style's disabled-text colour.
pub fn text_disabled(s string) {
	C.igPushStyleColor_Vec4(.text, *C.igGetStyleColorVec4(.text_disabled))
	C.igTextUnformatted(cstr(s), cend(s))
	C.igPopStyleColor(1)
}

// label_text draws `value` with `label` on the right, like a read-only field.
pub fn label_text(label string, value string) {
	C.igLabelText(cstr(label), c'%.*s', i32(value.len), value.str)
}

// bullet_text draws a bullet and `s`.
pub fn bullet_text(s string) {
	C.igBulletText(c'%.*s', i32(s.len), s.str)
}

// separator_text draws a horizontal line with `label` in it.
pub fn separator_text(label string) {
	C.igSeparatorText(cstr(label))
}

// text_link draws `label` as a hyperlink-styled text and returns true when clicked.
pub fn text_link(label string) bool {
	return C.igTextLink(cstr(label))
}

// text_link_open_url draws a link that opens `url` (default: `label`) in the browser
// through the platform backend (GLFW: xdg-open on Linux).
pub fn text_link_open_url(label string, url string) bool {
	return C.igTextLinkOpenURL(cstr(label), opt_cstr(url))
}

// push_text_wrap_pos makes following text wrap at local x `wrap_x` (0: window edge,
// <0: no wrapping). Pair with pop_text_wrap_pos().
pub fn push_text_wrap_pos(wrap_x f32) {
	C.igPushTextWrapPos(wrap_x)
}

// pop_text_wrap_pos undoes the last push_text_wrap_pos().
pub fn pop_text_wrap_pos() {
	C.igPopTextWrapPos()
}

// calc_text_size measures `s` in the current font; wrap_width > 0 wraps it.
pub fn calc_text_size(s string, wrap_width f32) Vec2 {
	return Vec2.from_c(C.igCalcTextSize(cstr(s), cend(s), false, if wrap_width > 0 {
		wrap_width
	} else {
		-1
	}))
}

// text_line_height is the height of one line of text in the current font.
pub fn text_line_height() f32 {
	return C.igGetTextLineHeight()
}

// text_line_height_with_spacing is text_line_height plus the item spacing.
pub fn text_line_height_with_spacing() f32 {
	return C.igGetTextLineHeightWithSpacing()
}

// font_size is the current font size in pixels (DPI scale included).
pub fn font_size() f32 {
	return C.igGetFontSize()
}

// push_font makes `font` current at `size` (0: keep the current size). Pair with
// pop_font(). Fonts come from App.fonts or add_font_file().
pub fn push_font(font &C.ImFont, size f32) {
	C.igPushFont(font, size)
}

// pop_font undoes the last push_font().
pub fn pop_font() {
	C.igPopFont()
}
