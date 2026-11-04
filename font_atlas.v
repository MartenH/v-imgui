module imgui

import math

#include "vimgui_fonts.h"

fn C.vimgui_fonts_memdup(src voidptr, size uint) voidptr

// ImFontAtlas: the fonts of a context and the texture their glyphs are packed into.
// The methods are on &C.ImFontAtlas; the context's atlas is io().Fonts. Dear ImGui
// 1.92 bakes glyphs on demand, so fonts can be added and removed at any time, also
// between frames of a running program (with a legacy renderer without
// BackendFlags.renderer_has_textures, only outside a frame).
//
// Font data from V is copied into Dear ImGui's heap and owned by the atlas, which frees
// it when the font is removed or the atlas is cleared: the V bytes can be dropped as
// soon as the call returns.

// FontConfig is ImFontConfig: the settings of a font source, for the FontAtlas add_*
// methods. The zero value (with the defaults below) is ImFontConfig().
@[params]
pub struct FontConfig {
pub:
	// name is shown by show_font_selector() and debug_name() (at most 39 bytes are
	// kept); '' uses the file name or the built-in font's name.
	name string
	// data is the TTF/OTF data for add_font(); the add_font_from_memory_* methods take
	// it as an argument instead and ignore this field.
	data         []u8
	font_no      u32  // index of the font in a TTF/OTF collection
	size_pixels  f32  // reference size in pixels; 0: the size of the font merged into, or 13 for the built-in fonts
	merge_mode   bool // add the glyphs to the last added font (icons, CJK, ...) instead of making a new font
	pixel_snap_h bool // round every glyph advance to whole pixels
	oversample_h i8   // horizontal oversampling; 0: automatic (1 or 2)
	oversample_v i8   // vertical oversampling; 0: automatic (1)
	// ellipsis_char is the character drawn for '...' in clipped text; 0: automatic.
	ellipsis_char rune
	// glyph_ranges limits the glyphs to these [first, last] code point pairs (see
	// font_glyphs.v); only renderers without dynamic textures use them. Dear ImGui keeps
	// the pointer without owning it, so the wrapper copies the list into memory that
	// stays allocated until the program ends (4 bytes per pair).
	glyph_ranges []u16
	// glyph_exclude_ranges removes these [first, last] code point pairs from this
	// source (at most 32 pairs), e.g. to let a merged font provide them.
	glyph_exclude_ranges  []u16
	glyph_offset          Vec2 // moves every glyph, in pixels at size_pixels (needs size_pixels)
	glyph_min_advance_x   f32  // minimum advance of a glyph (makes merged icons monospaced; needs size_pixels)
	glyph_max_advance_x   f32 = math.max_f32 // maximum advance of a glyph (needs size_pixels)
	glyph_extra_advance_x f32 // extra space between glyphs, in pixels
	// font_loader_flags are the FreeType settings of this source (with use_freetype()).
	font_loader_flags   FreeTypeLoaderFlags
	rasterizer_multiply f32 = 1 // > 1 brightens, < 1 darkens the glyphs
	rasterizer_density  f32 = 1 // DPI scale of the rasterizer, only for renderers without dynamic textures; > 0
	extra_size_scale    f32 = 1 // extra scale of the rasterized size
	flags               FontFlags
}

// CFontConfig is a temporary ImFontConfig made from a FontConfig.
struct CFontConfig {
mut:
	ptr     &C.ImFontConfig = unsafe { nil }
	exclude []u16 // glyph_exclude_ranges with a 0; AddFont makes its own copy
}

// font_config_name_len is the size of ImFontConfig::Name without its terminating 0.
const font_config_name_len = 39

// glyph_exclude_ranges_max is the most values ImFontAtlas::AddFont accepts in
// GlyphExcludeRanges (32 pairs).
const glyph_exclude_ranges_max = 64

// heap_copy copies `data` into Dear ImGui's heap (ImGui::MemAlloc), for data that Dear
// ImGui keeps (and, for font data, frees with ImGui::MemFree).
fn heap_copy(data voidptr, len int) voidptr {
	return C.vimgui_fonts_memdup(data, uint(len))
}

// valid reports whether Dear ImGui accepts `cfg` for `atlas` without asserting.
// `explicit_size` is false for the built-in fonts, which default size_pixels to 13.
fn (cfg &FontConfig) valid(atlas &C.ImFontAtlas, explicit_size bool) bool {
	if atlas.Locked || !(cfg.rasterizer_density > 0) {
		return false
	}
	if explicit_size && cfg.size_pixels == 0 && (cfg.glyph_offset != Vec2{}
		|| cfg.glyph_min_advance_x != 0 || cfg.glyph_max_advance_x != math.max_f32) {
		return false
	}
	if ranges_with_terminator(cfg.glyph_exclude_ranges).len - 1 > glyph_exclude_ranges_max {
		return false
	}
	if cfg.merge_mode {
		if atlas.Fonts.Size == 0 {
			return false
		}
		// the built-in fonts use 13 for size 0
		size := if !explicit_size && cfg.size_pixels <= 0 { f32(13) } else { cfg.size_pixels }
		last := unsafe { atlas.Fonts.Data[atlas.Fonts.Size - 1] }
		if size > 0 && last.Flags.has(.implicit_ref_size) {
			return false
		}
	}
	return true
}

// new_c makes the ImFontConfig of `cfg` (without font data); free it with free().
fn (cfg &FontConfig) new_c() CFontConfig {
	fc := C.ImFontConfig_ImFontConfig()
	mut c := CFontConfig{
		ptr: fc
	}
	mut n := math.min(cfg.name.len, font_config_name_len)
	for n > 0 && n < cfg.name.len && cfg.name[n] & 0xC0 == 0x80 {
		n-- // do not cut a UTF-8 sequence
	}
	unsafe {
		vmemcpy(&fc.Name[0], cfg.name.str, n)
		fc.Name[n] = 0
		fc.FontNo = cfg.font_no
		fc.SizePixels = cfg.size_pixels
		fc.MergeMode = cfg.merge_mode
		fc.PixelSnapH = cfg.pixel_snap_h
		fc.OversampleH = cfg.oversample_h
		fc.OversampleV = cfg.oversample_v
		fc.EllipsisChar = if cfg.ellipsis_char == 0 {
			u16(0)
		} else {
			wchar_or_replacement(cfg.ellipsis_char)
		}
		fc.GlyphOffset = cfg.glyph_offset.c()
		fc.GlyphMinAdvanceX = cfg.glyph_min_advance_x
		fc.GlyphMaxAdvanceX = cfg.glyph_max_advance_x
		fc.GlyphExtraAdvanceX = cfg.glyph_extra_advance_x
		fc.FontLoaderFlags = u32(cfg.font_loader_flags)
		fc.RasterizerMultiply = cfg.rasterizer_multiply
		fc.RasterizerDensity = cfg.rasterizer_density
		fc.ExtraSizeScale = cfg.extra_size_scale
		fc.Flags = cfg.flags
	}
	if cfg.glyph_ranges.len > 0 {
		r := ranges_with_terminator(cfg.glyph_ranges)
		if r.len > 1 {
			// kept for the lifetime of the program: Dear ImGui never frees GlyphRanges
			unsafe {
				fc.GlyphRanges = &u16(heap_copy(r.data, r.len * 2))
			}
		}
	}
	if cfg.glyph_exclude_ranges.len > 0 {
		r := ranges_with_terminator(cfg.glyph_exclude_ranges)
		if r.len > 1 {
			c.exclude = r
			unsafe {
				fc.GlyphExcludeRanges = &u16(c.exclude.data)
			}
		}
	}
	return c
}

fn (mut c CFontConfig) free() {
	if c.ptr != unsafe { nil } {
		C.ImFontConfig_destroy(c.ptr)
		c.ptr = unsafe { nil }
	}
	c.exclude = []
}

@[inline]
fn font_or_none(f &C.ImFont) ?&C.ImFont {
	if f == unsafe { nil } {
		return none
	}
	return f
}

// is_font_data reports whether `data` may be TTF/OTF data: Dear ImGui asserts (aborts)
// on 100 bytes or less.
@[inline]
fn is_font_data(data []u8) bool {
	return data.len > 100 && data.len <= max_i32
}

// add_font adds the font source described by `cfg`, whose TTF/OTF data is `cfg.data`
// (copied, see above). It returns the new font, or with `merge_mode` the font it was
// merged into; none when the data is missing or not a font, or when `cfg` is not
// valid (merge_mode without a font, glyph offsets without size_pixels, ...).
pub fn (atlas &C.ImFontAtlas) add_font(cfg FontConfig) ?&C.ImFont {
	if !is_font_data(cfg.data) || !cfg.valid(atlas, true) {
		return none
	}
	mut c := cfg.new_c()
	defer {
		c.free()
	}
	unsafe {
		c.ptr.FontData = heap_copy(cfg.data.data, cfg.data.len)
		c.ptr.FontDataSize = i32(cfg.data.len)
		c.ptr.FontDataOwnedByAtlas = true
	}
	return font_or_none(C.ImFontAtlas_AddFont(atlas, c.ptr))
}

// default_font_template is the ImFontConfig template of the built-in fonts: nil (Dear
// ImGui's defaults, which include PixelSnapH) when `cfg` is the default FontConfig.
fn (cfg &FontConfig) default_font_template() CFontConfig {
	if *cfg == FontConfig{} {
		return CFontConfig{}
	}
	return cfg.new_c()
}

// add_font_default_vector adds Dear ImGui's built-in scalable font (ProggyForever),
// recommended at larger sizes. With the default `cfg` it uses Dear ImGui's defaults
// (pixel-snapped, reference size 13). none when `cfg` is not valid.
pub fn (atlas &C.ImFontAtlas) add_font_default_vector(cfg FontConfig) ?&C.ImFont {
	if !cfg.valid(atlas, false) {
		return none
	}
	mut c := cfg.default_font_template()
	defer {
		c.free()
	}
	return font_or_none(C.ImFontAtlas_AddFontDefaultVector(atlas, c.ptr))
}

// add_font_default_bitmap adds Dear ImGui's built-in pixel font (ProggyClean),
// recommended at 13 pixels without scaling. With the default `cfg` it uses Dear
// ImGui's defaults (pixel-snapped, reference size 13). none when `cfg` is not valid.
pub fn (atlas &C.ImFontAtlas) add_font_default_bitmap(cfg FontConfig) ?&C.ImFont {
	if !cfg.valid(atlas, false) {
		return none
	}
	mut c := cfg.default_font_template()
	defer {
		c.free()
	}
	return font_or_none(C.ImFontAtlas_AddFontDefaultBitmap(atlas, c.ptr))
}

// add_font_from_memory_ttf adds a font from TTF/OTF data (copied, see above; `cfg.data`
// is ignored). none when `data` is not a font or `cfg` is not valid.
pub fn (atlas &C.ImFontAtlas) add_font_from_memory_ttf(data []u8, cfg FontConfig) ?&C.ImFont {
	if !is_font_data(data) || !cfg.valid(atlas, true) {
		return none
	}
	mut c := cfg.new_c()
	defer {
		c.free()
	}
	// FontDataOwnedByAtlas is true (ImFontConfig's default): the atlas frees the copy
	p := heap_copy(data.data, data.len)
	return font_or_none(C.ImFontAtlas_AddFontFromMemoryTTF(atlas, p, i32(data.len), cfg.size_pixels,
		c.ptr, unsafe { nil }))
}

// stb_compressed_len returns the decompressed size stored in the header of stb_compress
// data (misc/fonts/binary_to_compressed_c.cpp), or -1 when `h` is not such a header.
fn stb_compressed_len(h []u8) i64 {
	if h.len < 16 || h[0] != 0x57 || h[1] != 0xbc || h[2] != 0 || h[3] != 0 || h[4] != 0
		|| h[5] != 0 || h[6] != 0 || h[7] != 0 {
		return -1
	}
	return i64(u32(h[8]) << 24 | u32(h[9]) << 16 | u32(h[10]) << 8 | u32(h[11]))
}

// add_font_from_memory_compressed_ttf adds a font from TTF/OTF data compressed with
// Dear ImGui's binary_to_compressed_c tool (stb_compress). The compressed data is only
// read during the call; Dear ImGui owns the decompressed copy. `cfg.data` is ignored.
// none when `data` does not start like such data, or `cfg` is not valid; the data
// must otherwise be complete.
pub fn (atlas &C.ImFontAtlas) add_font_from_memory_compressed_ttf(data []u8, cfg FontConfig) ?&C.ImFont {
	n := stb_compressed_len(data)
	if n <= 100 || n > max_i32 || data.len > max_i32 || !cfg.valid(atlas, true) {
		return none
	}
	mut c := cfg.new_c()
	defer {
		c.free()
	}
	return font_or_none(C.ImFontAtlas_AddFontFromMemoryCompressedTTF(atlas, data.data,
		i32(data.len), cfg.size_pixels, c.ptr, unsafe { nil }))
}

// decode85_header decodes the first 16 bytes of Dear ImGui's base85 text (5
// characters per 4 bytes, little-endian); none when a character is not base85.
fn decode85_header(s string) ?[]u8 {
	if s.len < 20 {
		return none
	}
	mut out := []u8{cap: 16}
	for g in 0 .. 4 {
		mut v := u64(0)
		for k := 4; k >= 0; k-- {
			ch := s[g * 5 + k]
			v = v * 85 + u64(if ch >= `\\` { ch - 36 } else { ch - 35 })
		}
		for b in 0 .. 4 {
			out << u8(v >> (8 * b))
		}
	}
	return out
}

// is_base85 reports whether every character of `s` is one of Dear ImGui's base85
// characters ('#'..'x' without the backslash) and its length is a multiple of 5.
fn is_base85(s string) bool {
	if s.len == 0 || s.len % 5 != 0 {
		return false
	}
	for ch in s {
		if ch < `#` || ch > `x` || ch == `\\` {
			return false
		}
	}
	return true
}

// add_font_from_memory_compressed_base85_ttf adds a font from the base85 text that
// Dear ImGui's binary_to_compressed_c tool writes with -base85. The text is only read
// during the call. `cfg.data` is ignored. none when `data` is not such text (or not
// complete), or `cfg` is not valid.
pub fn (atlas &C.ImFontAtlas) add_font_from_memory_compressed_base85_ttf(data string, cfg FontConfig) ?&C.ImFont {
	if !is_base85(data) || !cfg.valid(atlas, true) {
		return none
	}
	header := decode85_header(data) or { return none }
	n := stb_compressed_len(header)
	if n <= 100 || n > max_i32 {
		return none
	}
	mut c := cfg.new_c()
	defer {
		c.free()
	}
	return font_or_none(C.ImFontAtlas_AddFontFromMemoryCompressedBase85TTF(atlas, cstr(data),
		cfg.size_pixels, c.ptr, unsafe { nil }))
}

// remove_font removes `font` from the atlas and frees it (and its data). Do not remove
// a font that is pushed (push_font) in the current frame. Fonts of other atlases are
// ignored.
pub fn (atlas &C.ImFontAtlas) remove_font(font &C.ImFont) {
	if font == unsafe { nil } || font.OwnerAtlas != atlas {
		return
	}
	C.ImFontAtlas_RemoveFont(atlas, font)
}

// clear removes every font and the texture data. Not during a frame.
pub fn (atlas &C.ImFontAtlas) clear() {
	C.ImFontAtlas_Clear(atlas)
}

// clear_fonts removes every font (their data and glyphs). It may be called during a
// frame when new fonts are added before anything else is drawn.
pub fn (atlas &C.ImFontAtlas) clear_fonts() {
	C.ImFontAtlas_ClearFonts(atlas)
}

// compact_cache discards the glyphs that were not used recently and packs the texture
// again.
pub fn (atlas &C.ImFontAtlas) compact_cache() {
	C.ImFontAtlas_CompactCache(atlas)
}

// clear_input_data frees the font sources (TTF data, configurations); the glyphs loaded
// so far stay usable but no new ones can be loaded. Obsolete in Dear ImGui.
pub fn (atlas &C.ImFontAtlas) clear_input_data() {
	C.ImFontAtlas_ClearInputData(atlas)
}

// clear_tex_data frees the CPU copy of the texture, for legacy renderers that uploaded
// it once. Dear ImGui does not support it for dynamic atlases (with
// BackendFlags.renderer_has_textures, as with the host and NullBackend): then it does
// nothing and returns false (use clear()). Obsolete in Dear ImGui.
pub fn (atlas &C.ImFontAtlas) clear_tex_data() bool {
	if atlas.RendererHasTextures {
		return false
	}
	C.ImFontAtlas_ClearTexData(atlas)
	return true
}

// glyph_ranges_default returns the glyph ranges of Basic Latin and Latin-1 Supplement:
// [0x20, 0xFF].
pub fn (atlas &C.ImFontAtlas) glyph_ranges_default() []u16 {
	return ranges_from_c(C.ImFontAtlas_GetGlyphRangesDefault(atlas))
}

// FontAtlasRect is ImFontAtlasRect: where a custom rectangle is in the atlas texture.
// It is only valid for the current texture (TexRef), which changes when the atlas
// grows: get it again with custom_rect() before using it.
pub struct FontAtlasRect {
pub:
	x   u16 // position in pixels
	y   u16
	w   u16 // size in pixels
	h   u16
	uv0 Vec2 // texture coordinates of the top-left corner
	uv1 Vec2 // texture coordinates of the bottom-right corner
}

// FontAtlasRect.from_c copies an ImFontAtlasRect.
pub fn FontAtlasRect.from_c(r C.ImFontAtlasRect) FontAtlasRect {
	return FontAtlasRect{
		x:   r.x
		y:   r.y
		w:   r.w
		h:   r.h
		uv0: Vec2.from_c(r.uv0)
		uv1: Vec2.from_c(r.uv1)
	}
}

// add_custom_rect reserves a `width` x `height` pixel rectangle (1..65535 each) in the
// atlas texture, for pixels of your own (write them into TexData). It returns the
// rectangle's id and where it is now; none when the sizes are out of range or the
// rectangle does not fit.
pub fn (atlas &C.ImFontAtlas) add_custom_rect(width int, height int) ?(int, FontAtlasRect) {
	if width < 1 || width > 0xFFFF || height < 1 || height > 0xFFFF {
		return none
	}
	r := C.ImFontAtlasRect{}
	id := C.ImFontAtlas_AddCustomRect(atlas, i32(width), i32(height), &r)
	if id < 0 {
		return none
	}
	return int(id), FontAtlasRect.from_c(r)
}

// remove_custom_rect frees the rectangle `id`; unknown ids are ignored. Its pixels stay
// in the texture until it is packed again.
pub fn (atlas &C.ImFontAtlas) remove_custom_rect(id int) {
	C.ImFontAtlas_RemoveCustomRect(atlas, i32(id))
}

// custom_rect returns where rectangle `id` is in the current texture (ImFontAtlas::
// GetCustomRect); none for an unknown id. Do not keep it across frames.
pub fn (atlas &C.ImFontAtlas) custom_rect(id int) ?FontAtlasRect {
	r := C.ImFontAtlasRect{}
	if !C.ImFontAtlas_GetCustomRect(atlas, i32(id), &r) {
		return none
	}
	return FontAtlasRect.from_c(r)
}
