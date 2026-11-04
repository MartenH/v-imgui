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

// add_font_file loads a TTF/OTF file into the context's font atlas (io().Fonts) with
// the options of `cfg` (e.g. `size_pixels: 15`, `merge_mode: true`); see
// add_font_from_file_ttf for when it returns none.
pub fn add_font_file(path string, cfg FontConfig) ?&C.ImFont {
	return io().Fonts.add_font_from_file_ttf(path, cfg)
}

// is_font_file checks that `path` is a file that can be handed to Dear ImGui, which
// asserts (aborts the process) on font data of 100 bytes or less. Other files that are
// not fonts make it return nil.
fn is_font_file(path string) bool {
	return os.is_file(path) && os.file_size(path) > 100
}

// add_font_family loads font family `family` (see find_font) into the context's font
// atlas, like add_font_file; none when it is not installed or cannot be loaded.
pub fn add_font_family(family string, cfg FontConfig) ?&C.ImFont {
	path := find_font(family)
	if path == '' {
		return none
	}
	return add_font_file(path, cfg)
}

// add_default_font adds Dear ImGui's built-in font (no files needed) to the context's
// font atlas: io().Fonts.add_font_default(cfg).
pub fn add_default_font(cfg FontConfig) ?&C.ImFont {
	return io().Fonts.add_font_default(cfg)
}

// SetFreetypeAllocatorFunctionsCfg holds the options of set_freetype_allocator_functions().
@[params]
pub struct SetFreetypeAllocatorFunctionsCfg {
pub:
	user_data voidptr // passed to both functions
}

// set_freetype_allocator_functions replaces the functions FreeType allocates and frees
// its memory with (ImGuiFreeType::SetAllocatorFunctions; default: Dear ImGui's
// allocator, mem_alloc() and mem_free()). Like set_allocator_functions(), call it before
// fonts are loaded with FreeType: memory allocated before is freed with the new free
// function. The functions are top-level functions (not closures) and the setting is
// global, for all contexts.
pub fn set_freetype_allocator_functions(alloc_func MemAllocFunc, free_func MemFreeFunc, cfg SetFreetypeAllocatorFunctionsCfg) {
	C.ImGuiFreeType_SetAllocatorFunctions(voidptr(alloc_func), voidptr(free_func), cfg.user_data)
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
