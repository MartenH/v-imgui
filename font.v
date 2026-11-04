module imgui

// Fonts at run time: ImFont (a loaded font, usable at any size), ImFontBaked (a font at
// one size, valid for the current frame only) and ImFontGlyph. Dear ImGui owns all of
// them; the methods are on the C types, which font(), font_baked() and the FontAtlas
// add_* methods return.
//
// Code points are runes. ImWchar is 16 bits in this build: code points above U+FFFF
// (unicode_codepoint_max) are drawn and measured as U+FFFD, and are never "in" a font.

// font returns the current font (ImGui::GetFont), the one set by push_font(); call it
// inside a frame.
pub fn font() &C.ImFont {
	return C.igGetFont()
}

// font_baked returns the current font at the current size (ImGui::GetFontBaked, the
// same as font().font_baked(font_size())). Valid for the current frame only.
pub fn font_baked() &C.ImFontBaked {
	return C.igGetFontBaked()
}

// show_font_selector draws a combo box listing the loaded fonts; choosing one makes it
// the default font (io().FontDefault).
pub fn show_font_selector(label string) {
	C.igShowFontSelector(cstr(label))
}

// ---- ImFont

// is_glyph_in_font reports whether one of the font's sources has a glyph for `c`
// (after add_remap_char remapping).
pub fn (f &C.ImFont) is_glyph_in_font(c rune) bool {
	w := wchar(c) or { return false }
	return C.ImFont_IsGlyphInFont(f, w)
}

// is_loaded reports whether the font belongs to an atlas (false after it was removed
// from it).
pub fn (f &C.ImFont) is_loaded() bool {
	return C.ImFont_IsLoaded(f)
}

// debug_name returns the font's name: FontConfig.name, the file name, or '<unknown>'
// (ImFont::GetDebugName).
pub fn (f &C.ImFont) debug_name() string {
	return vstring(C.ImFont_GetDebugName(f))
}

@[params]
pub struct FontFontBakedCfg {
pub:
	density f32 = -1 // rasterizer density; < 0: the font's current one
}

// font_baked returns the font baked at `font_size` pixels (rounded like push_font does),
// creating it when needed (ImFont::GetFontBaked). It is valid for the current frame
// only. none when `font_size` is not > 0, the font is not loaded, or its sizes are
// locked (FontFlags.lock_baked_sizes) and this one is not baked.
pub fn (f &C.ImFont) font_baked(font_size f32, cfg FontFontBakedCfg) ?&C.ImFontBaked {
	if !(font_size > 0) || f.OwnerAtlas == unsafe { nil } {
		return none
	}
	b := C.ImFont_GetFontBaked(f, font_size, cfg.density)
	if b == unsafe { nil } {
		return none
	}
	return b
}

// calc_text_size_a measures `text` drawn at `size` pixels (ImFont::CalcTextSizeA).
// Lines are wrapped at `wrap_width` pixels (0: no wrapping), and measuring stops at a
// line wider than `max_width` (math.max_f32: never). It returns the size and the byte
// offset in `text` where measuring stopped (`text.len` when all of it was measured).
pub fn (f &C.ImFont) calc_text_size_a(size f32, max_width f32, wrap_width f32, text string) (Vec2, int) {
	mut remaining := &char(unsafe { nil })
	v := C.ImFont_CalcTextSizeA(f, size, max_width, wrap_width, cstr(text), cend(text),
		voidptr(&remaining))
	offset := if remaining == unsafe { nil } {
		text.len
	} else {
		int(unsafe { &u8(remaining) - text.str })
	}
	return Vec2.from_c(v), offset
}

// calc_word_wrap_position returns the byte offset in `text` where the first line of
// `text` drawn at `size` pixels wraps at `wrap_width` pixels (`text.len` when it fits).
pub fn (f &C.ImFont) calc_word_wrap_position(size f32, text string, wrap_width f32) int {
	p := C.ImFont_CalcWordWrapPosition(f, size, cstr(text), cend(text), wrap_width)
	return int(unsafe { &u8(p) - text.str })
}

@[params]
pub struct FontRenderCharCfg {
pub:
	cpu_fine_clip ?Vec4 // clip the glyph to this rectangle (x1, y1, x2, y2) on the CPU
}

// render_char draws character `c` at `size` pixels with its top-left corner at `pos`,
// in colour `col` (ImU32), into `draw_list`; it adds nothing for invisible glyphs such
// as space.
pub fn (f &C.ImFont) render_char(draw_list &C.ImDrawList, size f32, pos Vec2, col u32, c rune, cfg FontRenderCharCfg) {
	w := wchar_or_replacement(c)
	if clip := cfg.cpu_fine_clip {
		cc := clip.c()
		C.ImFont_RenderChar(f, draw_list, size, pos.c(), col, w, &cc)
	} else {
		C.ImFont_RenderChar(f, draw_list, size, pos.c(), col, w, unsafe { nil })
	}
}

@[params]
pub struct FontRenderTextCfg {
pub:
	wrap_width f32 // wrap lines at this width in pixels; 0: no wrapping
	flags      DrawTextFlags
}

// render_text draws `text` (never a format string) at `size` pixels from `pos`, in
// colour `col` (ImU32), clipped to `clip_rect` (x1, y1, x2, y2), into `draw_list`.
pub fn (f &C.ImFont) render_text(draw_list &C.ImDrawList, size f32, pos Vec2, col u32, clip_rect Vec4, text string, cfg FontRenderTextCfg) {
	C.ImFont_RenderText(f, draw_list, size, pos.c(), col, clip_rect.c(), cstr(text), cend(text),
		cfg.wrap_width, cfg.flags)
}

// clear_output_data discards every baked size of the font; they are baked again when
// used. Internal in Dear ImGui; do not call it while the font is used in a frame.
pub fn (f &C.ImFont) clear_output_data() {
	C.ImFont_ClearOutputData(f)
}

// add_remap_char makes character `from` use the glyph of `to`. Internal in Dear ImGui;
// it applies to glyphs loaded after the call (see clear_output_data). Code points above
// unicode_codepoint_max are ignored.
pub fn (f &C.ImFont) add_remap_char(from rune, to rune) {
	a := wchar(from) or { return }
	b := wchar(to) or { return }
	C.ImFont_AddRemapChar(f, a, b)
}

// is_glyph_range_unused reports whether no glyph of the code points `c_begin`..`c_last`
// (inclusive) has been loaded, at the granularity of 8192 code point pages.
pub fn (f &C.ImFont) is_glyph_range_unused(c_begin u32, c_last u32) bool {
	return C.ImFont_IsGlyphRangeUnused(f, c_begin, c_last)
}

// ---- ImFontBaked

// clear_output_data drops the glyphs of this baked size. Internal in Dear ImGui: the
// baked size cannot be used afterwards; call clear_output_data on its font (OwnerFont)
// so that it is baked again.
pub fn (b &C.ImFontBaked) clear_output_data() {
	C.ImFontBaked_ClearOutputData(b)
}

// find_glyph returns the glyph of `c`, loading it when needed, or the fallback glyph
// (U+FFFD or '?') when the font has none.
pub fn (b &C.ImFontBaked) find_glyph(c rune) FontGlyph {
	return FontGlyph.from_c(C.ImFontBaked_FindGlyph(b, wchar_or_replacement(c)))
}

// find_glyph_no_fallback returns the glyph of `c`, loading it when needed; none when
// the font has no glyph for it.
pub fn (b &C.ImFontBaked) find_glyph_no_fallback(c rune) ?FontGlyph {
	w := wchar(c) or { return none }
	g := C.ImFontBaked_FindGlyphNoFallback(b, w)
	if g == unsafe { nil } {
		return none
	}
	return FontGlyph.from_c(g)
}

// char_advance returns how far the pen moves for `c`, in pixels at this baked size
// (the fallback glyph's advance when the font has none).
pub fn (b &C.ImFontBaked) char_advance(c rune) f32 {
	return C.ImFontBaked_GetCharAdvance(b, wchar_or_replacement(c))
}

// is_glyph_loaded reports whether the glyph of `c` was already loaded at this size
// (or is known to be missing).
pub fn (b &C.ImFontBaked) is_glyph_loaded(c rune) bool {
	w := wchar(c) or { return false }
	return C.ImFontBaked_IsGlyphLoaded(b, w)
}

// ---- ImFontGlyph

// FontGlyph is a copy of an ImFontGlyph: one character of a baked font.
pub struct FontGlyph {
pub:
	codepoint  rune
	colored    bool // the glyph has its own colours and is not tinted
	visible    bool // false for glyphs without pixels, such as space
	source_idx int  // index of the font source (FontConfig) it comes from
	advance_x  f32  // how far the pen moves, in pixels
	// corners relative to the pen position, in pixels
	x0 f32
	y0 f32
	x1 f32
	y1 f32
	// texture coordinates in the atlas texture (valid for its current TexRef)
	u0 f32
	v0 f32
	u1 f32
	v1 f32
}

// FontGlyph.from_c copies an ImFontGlyph.
pub fn FontGlyph.from_c(g &C.ImFontGlyph) FontGlyph {
	return FontGlyph{
		codepoint:  rune(g.get_codepoint())
		colored:    g.get_colored() != 0
		visible:    g.get_visible() != 0
		source_idx: int(g.get_source_idx())
		advance_x:  g.AdvanceX
		x0:         g.X0
		y0:         g.Y0
		x1:         g.X1
		y1:         g.Y1
		u0:         g.U0
		v0:         g.V0
		u1:         g.U1
		v1:         g.V1
	}
}

// size returns the size of the glyph's rectangle in pixels.
pub fn (g FontGlyph) size() Vec2 {
	return Vec2{g.x1 - g.x0, g.y1 - g.y0}
}
