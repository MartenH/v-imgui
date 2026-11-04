// Tests of the fonts group: the font atlas (fonts from memory, compressed and base85
// data, the built-in fonts, removing and clearing, custom rectangles), ImFont and
// ImFontBaked (measuring, wrapping, glyphs, drawing into a draw list), the glyph ranges
// builder, the font selector and the FreeType flag editor. The fonts are the TTF files
// that come with Dear ImGui (build/cimgui/imgui/misc/fonts).
module main

import imgui
import imgui.testing
import math
import os

const fonts_dir = os.join_path(os.dir(os.dir(@FILE)), 'build', 'cimgui', 'imgui', 'misc',
	'fonts')

fn font_bytes(name string) []u8 {
	return os.read_bytes(os.join_path(fonts_dir, name)) or { panic(err) }
}

// stb_store returns `data` in the stb_compress format that Dear ImGui's
// binary_to_compressed_c writes, using literal runs only (no compression).
fn stb_store(data []u8) []u8 {
	mut out := []u8{}
	be32 := fn (mut out []u8, v u32) {
		out << u8(v >> 24)
		out << u8(v >> 16)
		out << u8(v >> 8)
		out << u8(v)
	}
	be32(mut out, 0x57bC0000)
	be32(mut out, 0)
	be32(mut out, u32(data.len))
	be32(mut out, 0)
	mut i := 0
	for i < data.len {
		n := if data.len - i > 0x10000 { 0x10000 } else { data.len - i }
		// 0x07 hi lo: a literal run of (hi << 8 | lo) + 1 bytes
		out << u8(0x07)
		out << u8((n - 1) >> 8)
		out << u8(n - 1)
		out << data[i..i + n]
		i += n
	}
	// end of stream and the Adler-32 checksum of the data
	out << u8(0x05)
	out << u8(0xfa)
	mut s1 := u32(1)
	mut s2 := u32(0)
	for b in data {
		s1 = (s1 + b) % 65521
		s2 = (s2 + s1) % 65521
	}
	be32(mut out, s2 << 16 | s1)
	return out
}

// encode85 is Dear ImGui's base85 (binary_to_compressed_c -base85): 4 bytes,
// little-endian, become 5 characters, least significant first.
fn encode85(data []u8) string {
	mut padded := data.clone()
	for padded.len % 4 != 0 {
		padded << 0
	}
	mut sb := []u8{}
	for i := 0; i < padded.len; i += 4 {
		mut v := u32(padded[i]) | u32(padded[i + 1]) << 8 | u32(padded[i + 2]) << 16 | u32(padded[i +
			3]) << 24
		for _ in 0 .. 5 {
			mut c := v % 85 + 35
			if c >= `\\` {
				c++
			}
			sb << u8(c)
			v /= 85
		}
	}
	return sb.bytestr()
}

struct Current {
mut:
	font   &C.ImFont      = unsafe { nil }
	baked  &C.ImFontBaked = unsafe { nil }
	pushed &C.ImFont      = unsafe { nil }
	sizes  []f32
	same   []bool
}

fn test_current_font_and_baked_font() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Current{}
	p.pushed = imgui.io().Fonts.add_font_default_vector(name: 'Pushed') or { panic('vector') }
	h.frame(fn [mut p] (mut h testing.Harness) {
		p.font = imgui.font()
		p.baked = imgui.font_baked()
		p.sizes << p.baked.Size
		p.sizes << imgui.font_size()
		// the current baked font is the current font at the current size
		p.same << (p.font.font_baked(imgui.font_size()) or { panic('baked') } == p.baked)
		imgui.push_font(p.pushed, 31)
		p.same << (imgui.font() == p.pushed)
		p.sizes << imgui.font_baked().Size
		p.same << (imgui.font_baked().OwnerFont == p.pushed)
		imgui.pop_font()
		p.same << (imgui.font() == p.font)
	})
	assert p.font == p.pushed // the first font added is the default font
	assert p.font.debug_name() == 'Pushed'
	assert p.sizes == [f32(13), 13, 31]
	assert p.same == [true, true, true, true]
}

struct Fonts {
mut:
	roboto     &C.ImFont = unsafe { nil }
	cousine    &C.ImFont = unsafe { nil }
	karla_z    &C.ImFont = unsafe { nil }
	karla_85   &C.ImFont = unsafe { nil }
	droid      &C.ImFont = unsafe { nil }
	vector     &C.ImFont = unsafe { nil }
	bitmap     &C.ImFont = unsafe { nil }
	big_vector &C.ImFont = unsafe { nil }
	sizes      map[string]imgui.Vec2
}

fn test_fonts_from_memory_compressed_and_base85() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	atlas := imgui.io().Fonts
	mut f := &Fonts{}
	// The atlas copies the data: the V bytes are overwritten right after the call.
	mut roboto := font_bytes('Roboto-Medium.ttf')
	f.roboto = atlas.add_font_from_memory_ttf(roboto, size_pixels: 20, name: 'Roboto %s %n') or {
		panic('roboto')
	}
	for i in 0 .. roboto.len {
		roboto[i] = 0
	}
	f.cousine = atlas.add_font(data: font_bytes('Cousine-Regular.ttf'), name: 'Cousine') or {
		panic('cousine')
	}
	karla := font_bytes('Karla-Regular.ttf')
	compressed := stb_store(karla)
	f.karla_z = atlas.add_font_from_memory_compressed_ttf(compressed, name: 'Karla z') or {
		panic('karla compressed')
	}
	f.karla_85 = atlas.add_font_from_memory_compressed_base85_ttf(encode85(compressed),
		name: 'Karla 85'
	) or { panic('karla base85') }
	f.droid = atlas.add_font(data: font_bytes('DroidSans.ttf'), name: 'x'.repeat(60)) or {
		panic('droid')
	}
	f.vector = atlas.add_font_default_vector() or { panic('vector') }
	f.bitmap = atlas.add_font_default_bitmap() or { panic('bitmap') }
	f.big_vector = atlas.add_font_default_vector(size_pixels: 26, name: 'Big') or {
		panic('big')
	}
	assert atlas.Fonts.Size == 8
	assert f.roboto.debug_name() == 'Roboto %s %n'
	assert f.cousine.debug_name() == 'Cousine'
	assert f.droid.debug_name() == 'x'.repeat(39) // ImFontConfig::Name holds 39 bytes
	assert f.vector.debug_name() == 'ProggyForever.ttf'
	assert f.bitmap.debug_name() == 'ProggyClean.ttf'
	assert f.big_vector.debug_name() == 'Big'
	assert f.big_vector.LegacySize == 26
	// Dear ImGui's defaults when no configuration is given: pixel snapping, size 13.
	assert f.vector.LegacySize == 13
	assert unsafe { f.vector.Sources.Data[0].PixelSnapH }
	assert !unsafe { f.big_vector.Sources.Data[0].PixelSnapH }

	h.frame(fn [mut f] (mut h testing.Harness) {
		for name, font in {
			'roboto':  f.roboto
			'cousine': f.cousine
			'karla_z': f.karla_z
			'karla85': f.karla_85
			'vector':  f.vector
		} {
			imgui.push_font(font, 20)
			assert imgui.font() == font
			f.sizes[name] = imgui.calc_text_size('Hello World', 0)
			f.sizes[name + ' iii'] = imgui.calc_text_size('iiiiii', 0)
			f.sizes[name + ' WWW'] = imgui.calc_text_size('WWWWWW', 0)
			imgui.text('Hello World')
			imgui.pop_font()
		}
	})
	assert f.sizes['roboto'].x > 50
	// the compressed and the base85 copies decode to the same font
	assert f.sizes['karla_z'] == f.sizes['karla85']
	assert [f.sizes['karla_z'], f.sizes['karla_z iii'], f.sizes['karla_z WWW']] != [
		f.sizes['roboto'],
		f.sizes['roboto iii'],
		f.sizes['roboto WWW'],
	]
	// Cousine is monospaced, Roboto is not
	assert f.sizes['cousine iii'].x == f.sizes['cousine WWW'].x
	assert f.sizes['roboto iii'].x < f.sizes['roboto WWW'].x

	// Data and configurations that Dear ImGui would assert on are refused.
	assert atlas.add_font_from_memory_ttf([]u8{len: 50}) == none
	assert atlas.add_font(name: 'no data') == none
	assert atlas.add_font_from_memory_compressed_ttf(font_bytes('ProggyTiny.ttf')) == none
	assert atlas.add_font_from_memory_compressed_ttf(compressed[..10]) == none
	assert atlas.add_font_from_memory_compressed_base85_ttf('') == none
	assert atlas.add_font_from_memory_compressed_base85_ttf('abcd') == none
	assert atlas.add_font_from_memory_compressed_base85_ttf('abcd\\'.repeat(5)) == none
	assert atlas.add_font_from_memory_compressed_base85_ttf(encode85(karla)) == none
	assert atlas.add_font(data: karla, glyph_offset: imgui.vec2(0, 1)) == none
	assert atlas.add_font(data: karla, rasterizer_density: 0) == none
	assert atlas.add_font(data: karla, glyph_exclude_ranges: []u16{len: 66, init: u16(index + 1)}) == none
	assert atlas.Fonts.Size == 8
}

struct Advances {
mut:
	adv map[string]f32
}

fn test_merge_mode_exclude_ranges_and_options() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	atlas := imgui.io().Fonts
	// merging needs a font to merge into
	assert atlas.add_font(data: font_bytes('Cousine-Regular.ttf'), merge_mode: true) == none
	base := atlas.add_font(
		data:                 font_bytes('Roboto-Medium.ttf')
		size_pixels:          20
		glyph_exclude_ranges: [u16(`0`), `9`]
		glyph_ranges:         [u16(0x20), 0x7E, 0xA0]
		font_loader_flags:    .bold
		ellipsis_char:        `…`
		oversample_h:         3
		flags:                .no_load_error
	) or { panic('roboto') }
	merged := atlas.add_font(data: font_bytes('Cousine-Regular.ttf'), merge_mode: true) or {
		panic('merge')
	}
	assert merged == base
	assert atlas.Fonts.Size == 1
	assert base.Sources.Size == 2
	src := unsafe { base.Sources.Data[0] }
	assert src.FontLoaderFlags == u32(imgui.FreeTypeLoaderFlags.bold)
	assert src.EllipsisChar == u16(`…`)
	assert src.OversampleH == 3
	assert src.Flags.has(.no_load_error)
	// a copy of the complete pairs, 0-terminated
	r := unsafe { src.GlyphRanges }
	assert unsafe { r[0] == 0x20 && r[1] == 0x7E && r[2] == 0 }
	ex := unsafe { src.GlyphExcludeRanges }
	assert unsafe { ex[0] == `0` && ex[1] == `9` && ex[2] == 0 }

	mut p := &Advances{}
	h.frame(fn [base, mut p] (mut h testing.Harness) {
		b := base.font_baked(20) or { panic('baked') }
		// digits come from the merged monospaced Cousine, letters from Roboto
		p.adv['0'] = b.char_advance(`0`)
		p.adv['1'] = b.char_advance(`1`)
		p.adv['i'] = b.char_advance(`i`)
		p.adv['W'] = b.char_advance(`W`)
		assert b.find_glyph(`0`).source_idx == 1
		assert b.find_glyph(`W`).source_idx == 0
	})
	assert p.adv['0'] == p.adv['1']
	assert p.adv['i'] < p.adv['W']
}

struct GlyphProbe {
mut:
	font     &C.ImFont = unsafe { nil }
	done     bool
	vertices []int
}

fn test_font_and_baked_queries() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	atlas := imgui.io().Fonts
	mut p := &GlyphProbe{}
	p.font = atlas.add_font_from_memory_ttf(font_bytes('Roboto-Medium.ttf'), size_pixels: 20) or {
		panic('roboto')
	}
	h.frame(fn [mut p] (mut h testing.Harness) {
		f := p.font
		assert f.is_loaded()
		assert f.is_glyph_in_font(`A`)
		assert f.is_glyph_in_font(`é`)
		assert !f.is_glyph_in_font(0x4E00) // no CJK in Roboto
		assert !f.is_glyph_in_font(0x1F600) // above U+FFFF
		assert f.font_baked(0) == none
		assert f.font_baked(-3) == none
		b := f.font_baked(30) or { panic('baked') }
		assert b.Size == 30
		assert b.OwnerFont == f
		dense := f.font_baked(30, density: 2) or { panic('dense') }
		assert dense.RasterizerDensity == 2
		assert dense != b

		// glyphs
		assert !b.is_glyph_loaded(`Q`)
		q := b.find_glyph(`Q`)
		assert b.is_glyph_loaded(`Q`)
		assert q.codepoint == `Q`
		assert q.visible
		assert !q.colored
		assert q.advance_x > 10 && q.advance_x < 30
		assert q.size().x > 5 && q.size().y > 10
		assert q.u1 > q.u0 && q.v1 > q.v0
		assert b.char_advance(`Q`) == q.advance_x
		assert imgui.FontGlyph.from_c(C.ImFontBaked_FindGlyph(b, `Q`)) == q
		space := b.find_glyph(` `)
		assert !space.visible
		assert space.advance_x > 0
		assert b.find_glyph_no_fallback(0x4E00) == none
		assert b.find_glyph_no_fallback(0x1F600) == none
		g := b.find_glyph_no_fallback(`A`) or { panic('A') }
		assert g.codepoint == `A`
		fallback := b.find_glyph(0x4E00)
		assert fallback.codepoint in [rune(0xFFFD), `?`]
		assert b.find_glyph(0x1F600).codepoint == fallback.codepoint
		assert !b.is_glyph_loaded(0x1F600)
		assert !f.is_glyph_range_unused(0, 255)
		assert f.is_glyph_range_unused(0x8000, 0x9FFF)

		// measuring
		hello, n := f.calc_text_size_a(30, math.max_f32, 0, 'Hello')
		assert n == 5
		imgui.push_font(f, 30)
		assert hello == imgui.calc_text_size('Hello', 0)
		imgui.pop_font()
		assert hello.y == 30
		long := 'Hello wide world of words'
		wrapped, m := f.calc_text_size_a(30, math.max_f32, 120, long)
		assert m == long.len
		assert wrapped.y >= 60 && wrapped.x <= 120
		clipped, k := f.calc_text_size_a(30, 60, 0, long)
		assert k > 0 && k < long.len
		assert clipped.x <= 60
		empty, e := f.calc_text_size_a(30, math.max_f32, 0, '')
		assert e == 0 && empty.x == 0
		w := f.calc_word_wrap_position(30, long, 120)
		assert w > 0 && w < long.len
		first, _ := f.calc_text_size_a(30, math.max_f32, 0, long[..w].trim_space())
		assert first.x <= 120
		assert f.calc_word_wrap_position(30, 'Hi', 500) == 2

		// drawing into a draw list: a glyph is one quad (4 vertices)
		dl := C.igGetWindowDrawList()
		pos := imgui.cursor_screen_pos()
		white := imgui.rgba(255, 255, 255, 255).u32()
		p.vertices << dl.VtxBuffer.Size
		f.render_char(dl, 20, pos, white, `A`)
		p.vertices << dl.VtxBuffer.Size
		f.render_char(dl, 20, pos, white, ` `)
		p.vertices << dl.VtxBuffer.Size
		f.render_char(dl, 20, pos, white, `A`, cpu_fine_clip: imgui.vec4(-100, -100, -90, -90))
		p.vertices << dl.VtxBuffer.Size
		f.render_char(dl, 20, pos, white, `A`,
			cpu_fine_clip: imgui.vec4(pos.x, pos.y, pos.x + 100, pos.y + 100)
		)
		p.vertices << dl.VtxBuffer.Size
		clip := imgui.vec4(0, 0, 800, 600)
		f.render_text(dl, 20, pos, white, clip, 'A%sB')
		p.vertices << dl.VtxBuffer.Size
		f.render_text(dl, 20, pos, white, clip, 'AB CD', wrap_width: 30, flags: .cpu_fine_clip)
		p.vertices << dl.VtxBuffer.Size
		p.done = true
	})
	assert p.done
	v := p.vertices
	assert v[1] - v[0] == 4
	assert v[2] == v[1] // space: nothing drawn
	assert v[3] == v[2] // clipped away
	assert v[4] - v[3] == 4
	assert v[5] - v[4] == 16 // 'A', '%', 's', 'B'
	assert v[6] - v[5] == 16 // the space is not drawn
}

struct RemapProbe {
mut:
	font   &C.ImFont = unsafe { nil }
	before map[string]f32
	after  map[string]f32
	glyphs int
}

fn test_remap_and_clear_output_data() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &RemapProbe{}
	p.font = imgui.io().Fonts.add_font_from_memory_ttf(font_bytes('Roboto-Medium.ttf')) or {
		panic('roboto')
	}
	h.frame(fn [mut p] (mut h testing.Harness) {
		b := p.font.font_baked(24) or { panic('baked') }
		p.before['i'] = b.char_advance(`i`)
		p.before['W'] = b.char_advance(`W`)
		assert b.Glyphs.Size > 0
		b.clear_output_data()
		p.glyphs = b.Glyphs.Size
		// the baked size must not be used any more: bake the font again
		p.font.clear_output_data()
		assert p.font.LastBaked == unsafe { nil }
		p.font.add_remap_char(`i`, `W`)
		p.font.add_remap_char(0x1F600, `W`) // ignored
		c := p.font.font_baked(24) or { panic('baked again') }
		p.after['i'] = c.char_advance(`i`)
		p.after['W'] = c.char_advance(`W`)
	})
	assert p.glyphs == 0
	assert p.before['i'] < p.before['W']
	assert p.after['i'] == p.after['W']
	assert p.after['W'] == p.before['W']
}

struct SelectorProbe {
mut:
	a     &C.ImFont = unsafe { nil }
	b     &C.ImFont = unsafe { nil }
	fs    f32
	fh    f32
	start imgui.Vec2
	cur   []voidptr
}

fn test_font_selector_sets_default_font() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	atlas := imgui.io().Fonts
	mut p := &SelectorProbe{}
	p.a = atlas.add_font_default_bitmap(name: 'First') or { panic('a') }
	p.b = atlas.add_font_default_vector(name: 'Second') or { panic('b') }
	ui := fn [mut p] (mut h testing.Harness) {
		p.cur << voidptr(imgui.font())
		p.fs = imgui.font_size()
		p.fh = imgui.frame_height()
		p.start = imgui.cursor_screen_pos()
		imgui.show_font_selector('Font')
		h.record('help') // the help marker after the combo box
	}
	h.mouse_move(imgui.vec2(-100, -100))
	h.frame(ui)
	assert p.cur.last() == voidptr(p.a)
	assert h.item('help').min.x > p.start.x + 50
	// open the combo box; the popup lists the fonts below it: click the second one
	h.click(p.start + imgui.vec2(5, p.fh / 2), ui)
	st := imgui.style()
	y := p.start.y + p.fh + st.WindowPadding.y + p.fs + st.ItemSpacing.y + p.fs / 2
	h.click(imgui.vec2(p.start.x + 10, y), ui)
	h.frame(ui)
	assert imgui.io().FontDefault == p.b
	assert p.cur.last() == voidptr(p.b)
}

struct FlagsProbe {
mut:
	flags   imgui.FreeTypeLoaderFlags
	changed []bool
}

fn test_debug_edit_font_loader_flags() {
	mut h := testing.Harness.new(freetype: true)
	defer {
		h.free()
	}
	mut p := &FlagsProbe{
		flags: .bold
	}
	ui := fn [mut p] (mut h testing.Harness) {
		p.changed << imgui.debug_edit_font_loader_flags(&p.flags)
		h.record('bitmap') // the last checkbox: Bitmap
	}
	h.mouse_move(imgui.vec2(-100, -100))
	h.frame(ui)
	h.click(h.item('bitmap').min + imgui.vec2(5, 5), ui)
	h.frame(ui)
	assert p.flags == imgui.FreeTypeLoaderFlags.bold | .bitmap
	assert p.changed == [false, false, false, true, false]
}

fn test_glyph_ranges_builder() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	atlas := imgui.io().Fonts
	assert atlas.glyph_ranges_default() == [u16(0x20), 0xFF]
	mut b := imgui.FontGlyphRangesBuilder.new()
	assert b.raw() != unsafe { nil }
	assert b.build_ranges() == []
	b.add_text('cab %s é€')
	b.add_char(`z`)
	b.add_char(0x1F600) // above U+FFFF: ignored
	b.set_bit(0x30)
	b.set_bit(-1) // ignored
	b.set_bit(0x10000) // ignored
	assert b.bit(`a`)
	assert b.bit(0x30)
	assert !b.bit(`d`)
	assert !b.bit(-1)
	assert !b.bit(0x10000)
	assert b.build_ranges() == [u16(` `), ` `, `%`, `%`, `0`, `0`, `a`, `c`, `s`, `s`, `z`, `z`,
		`é`, `é`, `€`, `€`]
	b.clear()
	assert b.build_ranges() == []
	// an incomplete last pair is ignored, as is everything after a 0
	b.add_ranges([u16(`0`), `3`, `x`])
	b.add_ranges([u16(`A`), `B`, 0, `X`, `Z`])
	assert b.build_ranges() == [u16(`0`), `3`, `A`, `B`]
	b.clear()
	b.add_ranges(atlas.glyph_ranges_default())
	assert b.build_ranges() == [u16(0x20), 0xFF]
	b.free()
	b.free()
	assert b.raw() == unsafe { nil }
}

struct RectProbe {
mut:
	id    int
	rect  imgui.FontAtlasRect
	again ?imgui.FontAtlasRect
}

fn test_custom_rects() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	h.frame(fn (mut h testing.Harness) {})
	atlas := imgui.io().Fonts
	assert atlas.add_custom_rect(0, 5) == none
	assert atlas.add_custom_rect(5, 0x10000) == none
	id, r := atlas.add_custom_rect(20, 10) or { panic('rect') }
	assert id >= 0
	assert r.w == 20 && r.h == 10
	assert r.uv1.x > r.uv0.x && r.uv1.y > r.uv0.y
	tex := atlas.TexData
	assert f32(r.x) / f32(tex.Width) == r.uv0.x
	assert atlas.custom_rect(id) or { panic('get') } == r
	id2, r2 := atlas.add_custom_rect(8, 8) or { panic('rect2') }
	assert id2 != id
	assert !(r2.x == r.x && r2.y == r.y)
	h.frame(fn (mut h testing.Harness) {})
	atlas.remove_custom_rect(id)
	assert atlas.custom_rect(id) == none
	assert atlas.custom_rect(id2) != none
	atlas.remove_custom_rect(id) // twice: ignored
	assert atlas.custom_rect(-1) == none
	assert imgui.FontAtlasRect.from_c(C.ImFontAtlasRect{}) == imgui.FontAtlasRect{}
	h.frame(fn (mut h testing.Harness) {})
}

struct AtlasProbe {
mut:
	font  &C.ImFont = unsafe { nil }
	sizes []imgui.Vec2
}

fn test_remove_clear_and_compact() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	atlas := imgui.io().Fonts
	mut p := &AtlasProbe{}
	first := atlas.add_font_default_vector() or { panic('vector') }
	p.font = atlas.add_font_from_memory_ttf(font_bytes('Roboto-Medium.ttf'), size_pixels: 18) or {
		panic('roboto')
	}
	ui := fn [mut p] (mut h testing.Harness) {
		imgui.text('current font')
		if p.font != unsafe { nil } {
			imgui.push_font(p.font, 0)
			p.sizes << imgui.calc_text_size('Hello', 0)
			for s in [10, 20, 30, 40, 50] {
				imgui.push_font(p.font, s)
				imgui.text('Hello')
				imgui.pop_font()
			}
			imgui.pop_font()
		}
	}
	h.run(2, ui)
	assert atlas.Fonts.Size == 2
	// the many sizes of the last frames are discarded when unused
	baked_before := imgui.io().Fonts.Builder.BakedPool.Size
	p.font.clear_output_data()
	atlas.compact_cache()
	h.frame(fn (mut h testing.Harness) {
		imgui.text('only the default font')
	})
	assert imgui.io().Fonts.Builder.BakedPool.Size <= baked_before

	// a font of another atlas is ignored; a removed font is freed
	not_ours := C.ImFont_ImFont()
	assert !not_ours.is_loaded()
	atlas.remove_font(not_ours)
	C.ImFont_destroy(not_ours)
	atlas.remove_font(p.font)
	p.font = unsafe { nil }
	assert atlas.Fonts.Size == 1
	assert unsafe { atlas.Fonts.Data[0] } == first
	h.frame(ui)

	// clear_input_data frees the sources: loaded glyphs stay, no new ones load
	h.frame(fn (mut h testing.Harness) {
		imgui.text('ABC')
	})
	atlas.clear_input_data()
	assert atlas.Sources.Size == 0
	assert first.Sources.Size == 0
	assert first.Flags.has(.no_load_glyphs)
	h.frame(fn (mut h testing.Harness) {
		imgui.text('ABC xyz')
	})

	// clear_fonts and clear: the next frame falls back to the built-in font
	atlas.clear_fonts()
	assert atlas.Fonts.Size == 0
	h.frame(ui)
	assert atlas.Fonts.Size == 1
	assert !atlas.clear_tex_data() // not for dynamic atlases
	atlas.clear()
	assert atlas.Fonts.Size == 0
	h.frame(ui)
	assert atlas.Fonts.Size == 1
}

fn test_clear_tex_data_of_a_legacy_atlas() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	// An atlas of a renderer without dynamic textures, built the legacy way.
	atlas := C.ImFontAtlas_ImFontAtlas()
	defer {
		C.ImFontAtlas_destroy(atlas)
	}
	assert !atlas.RendererHasTextures
	f := atlas.add_font_default_bitmap() or { panic('bitmap') }
	assert f.OwnerAtlas == atlas
	assert atlas.TexData.Pixels != unsafe { nil }
	assert atlas.clear_tex_data()
	assert atlas.TexData.Pixels == unsafe { nil }
}
