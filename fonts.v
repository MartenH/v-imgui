module imgui

import os

// Fonts. Dear ImGui 1.92 bakes glyphs on demand at any size, so a font is loaded once
// and used at any size (push_font(font, size)). Loading works before the first frame
// and at any time later.

const fallback_font_paths = {
	'sans-serif': ['/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
		'/usr/share/fonts/truetype/noto/NotoSans-Regular.ttf', '/usr/share/fonts/TTF/DejaVuSans.ttf',
		'/usr/share/fonts/dejavu/DejaVuSans.ttf']
	'monospace':  ['/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf',
		'/usr/share/fonts/truetype/noto/NotoSansMono-Regular.ttf',
		'/usr/share/fonts/TTF/DejaVuSansMono.ttf', '/usr/share/fonts/dejavu/DejaVuSansMono.ttf']
}

const generic_families = ['sans-serif', 'sans', 'serif', 'monospace', 'mono']

// find_font returns the file of font family `family` ('DejaVu Sans', 'monospace', ...)
// using fontconfig (`fc-match`), or a path that already is a file. It returns '' when
// the family is not installed: for a named family, fontconfig's substitute (another
// family) does not count.
pub fn find_font(family string) string {
	if family == '' {
		return ''
	}
	if family.contains('/') || family.ends_with('.ttf') || family.ends_with('.otf') {
		return if os.is_file(family) { family } else { '' }
	}
	res := os.exec(['fc-match', '-f', '%{family}\n%{file}', family])
	if res.exit_code == 0 {
		lines := res.output.split_into_lines()
		if lines.len >= 2 && os.is_file(lines[1]) {
			families := lines[0].to_lower().split(',').map(it.trim_space())
			if family.to_lower() in generic_families || family.to_lower() in families {
				return lines[1]
			}
		}
	}
	for p in fallback_font_paths[family.to_lower()] or { []string{} } {
		if os.is_file(p) {
			return p
		}
	}
	return ''
}

@[params]
pub struct FontCfg {
pub:
	size                f32 = 15 // reference size in pixels before DPI scaling
	merge               bool // add the glyphs to the previously added font (symbols, CJK, ...)
	glyph_min_advance_x f32  // e.g. to make merged icons monospaced
	freetype_flags      FreeTypeLoaderFlags
}

// add_font_file loads a TTF/OTF file into the font atlas; none when it cannot be read
// or is not a font (e.g. an empty file), and where Dear ImGui would abort: when the atlas
// is locked (during a frame of a renderer without BackendFlags.renderer_has_textures),
// or when cfg.merge is set but there is no font to merge into or the last font has an
// implicit reference size (the built-in fonts added with size 0).
pub fn add_font_file(path string, cfg FontCfg) ?&C.ImFont {
	atlas := io().Fonts
	// the checks of the FontAtlas methods: a locked atlas, merging into nothing, ...
	check := FontConfig{
		size_pixels:         cfg.size
		merge_mode:          cfg.merge
		glyph_min_advance_x: cfg.glyph_min_advance_x
	}
	if !is_font_file(path) || !check.valid(atlas, true) {
		return none
	}
	fc := C.ImFontConfig_ImFontConfig()
	defer {
		C.ImFontConfig_destroy(fc)
	}
	unsafe {
		fc.MergeMode = cfg.merge
		fc.GlyphMinAdvanceX = cfg.glyph_min_advance_x
		fc.FontLoaderFlags = u32(cfg.freetype_flags)
	}
	f := C.ImFontAtlas_AddFontFromFileTTF(atlas, cstr(path), cfg.size, fc, unsafe { nil })
	if f == unsafe { nil } {
		return none
	}
	return f
}

// is_font_file checks that `path` is a file that can be handed to Dear ImGui, which
// asserts (aborts the process) on font data of 100 bytes or less. Other files that are
// not fonts make it return nil.
fn is_font_file(path string) bool {
	return os.is_file(path) && os.file_size(path) > 100
}

// add_font loads font family `family` (see find_font); none when it is not installed.
pub fn add_font(family string, cfg FontCfg) ?&C.ImFont {
	path := find_font(family)
	if path == '' {
		return none
	}
	return add_font_file(path, cfg)
}

// add_default_font adds Dear ImGui's built-in font (no files needed). It panics when the
// atlas is locked (during a frame of a renderer without
// BackendFlags.renderer_has_textures), where Dear ImGui would abort; atlas methods such
// as io().Fonts.add_font_default_vector() return none instead.
pub fn add_default_font(size f32) &C.ImFont {
	if io().Fonts.Locked {
		panic('imgui: add_default_font: the font atlas is locked during a frame')
	}
	fc := C.ImFontConfig_ImFontConfig()
	defer {
		C.ImFontConfig_destroy(fc)
	}
	unsafe {
		fc.SizePixels = size
	}
	return C.ImFontAtlas_AddFontDefault(io().Fonts, fc)
}

// use_freetype makes the atlas rasterise with FreeType (hinted, crisper text) instead
// of stb_truetype. The host does this; call it before adding fonts in custom hosts.
pub fn use_freetype() {
	C.ImFontAtlas_SetFontLoader(io().Fonts, C.ImGuiFreeType_GetFontLoader())
}

// set_default_font makes `font` the font of every window.
pub fn set_default_font(font &C.ImFont) {
	mut i := io()
	i.FontDefault = font
}

// debug_edit_font_loader_flags draws a checkbox for every FreeType loader flag and
// edits `flags` (ImGuiFreeType::DebugEditFontLoaderFlags); returns true when one
// changed. Use it on FontConfig.font_loader_flags or io().Fonts.FontLoaderFlags, then
// clear_output_data() the fonts so that their glyphs are loaded again.
pub fn debug_edit_font_loader_flags(flags &FreeTypeLoaderFlags) bool {
	return C.ImGuiFreeType_DebugEditFontLoaderFlags(unsafe { &u32(flags) })
}
