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

// adler32 is the checksum at the end of stb_compress data.
fn adler32(data []u8) u32 {
	mut s1 := u32(1)
	mut s2 := u32(0)
	for b in data {
		s1 = (s1 + b) % 65521
		s2 = (s2 + s1) % 65521
	}
	return s2 << 16 | s1
}

// stb_end is the end of an stb_compress stream whose output is `data`.
fn stb_end(data []u8) []u8 {
	a := adler32(data)
	return [u8(0x05), 0xfa, u8(a >> 24), u8(a >> 16), u8(a >> 8), u8(a)]
}

// back_ref appends `len` bytes copied from `dist` bytes back, as an stb_compress back
// reference does.
fn back_ref(mut out []u8, dist int, len int) {
	for _ in 0 .. len {
		out << out[out.len - dist]
	}
}

// stb_every_token returns stb_compress data that uses every kind of token: `data` as
// literal runs of every size class, followed by copies of parts of it with every kind
// of back reference. It also returns the data it decompresses to (`data` and the
// copies; a font with bytes after its tables is the same font).
fn stb_every_token(data []u8) ([]u8, []u8) {
	assert data.len > 0x20000
	mut body := []u8{}
	mut out := []u8{}
	// literal runs: 1 byte (0x20), 32 bytes (0x3f), 2048 bytes (0x08..0x0f), then up to
	// 65536 bytes (0x07)
	body << u8(0x20)
	body << data[0]
	body << u8(0x3f)
	body << data[1..33]
	body << [u8(0x0f), 0xff]
	body << data[33..2081]
	mut i := 2081
	for i < data.len {
		n := if data.len - i > 0x10000 { 0x10000 } else { data.len - i }
		body << [u8(0x07), u8((n - 1) >> 8), u8(n - 1)]
		body << data[i..i + n]
		i += n
	}
	out << data
	// 0x80..0xff: distance 1..256, length 1..128
	body << [u8(0x80 + 127), 255]
	back_ref(mut out, 256, 128)
	// 0x40..0x7f: distance 1..16384, length 1..256
	d40 := 16384 - 1 + 0x4000
	body << [u8(d40 >> 8), u8(d40), 255]
	back_ref(mut out, 16384, 256)
	// 0x18..0x1f: distance 1..0x80000, length 1..256
	d18 := 0x20000 - 1 + 0x180000
	body << [u8(d18 >> 16), u8(d18 >> 8), u8(d18), 99]
	back_ref(mut out, 0x20000, 100)
	// 0x10..0x17: distance 1..0x80000, length 1..65536
	d10 := 3000 - 1 + 0x100000
	body << [u8(d10 >> 16), u8(d10 >> 8), u8(d10), 0x0f, 0x9f]
	back_ref(mut out, 3000, 4000)
	// 0x06: distance 1..2^24, length 1..256
	body << [u8(0x06), 0x01, 0x23, 0x44, 200]
	back_ref(mut out, 0x12345, 201)
	// 0x04: distance 1..2^24, length 1..65536
	body << [u8(0x04), 0x00, 0x00, 0x00, 0x13, 0x87]
	back_ref(mut out, 1, 5000)
	mut stream := stb_header(out.len)
	stream << body
	stream << stb_end(out)
	return stream, out
}

// stb_header is the 16-byte header of stb_compress data that decompresses to `len` bytes.
fn stb_header(len int) []u8 {
	return [u8(0x57), 0xbc, 0, 0, 0, 0, 0, 0, u8(len >> 24), u8(len >> 16), u8(len >> 8), u8(len),
		0, 0, 0, 0]
}

// embedded_font returns the stb_compress data of a font that Dear ImGui embeds in
// imgui_draw.cpp (binary_to_compressed_c -u8 output), which uses back references.
fn embedded_font(symbol string) []u8 {
	src := os.read_file(os.join_path(os.dir(fonts_dir), '..', 'imgui_draw.cpp')) or {
		panic(err)
	}
	start := src.index('${symbol}_compressed_data[') or { panic(symbol) }
	body := src[start..].all_after('{').all_before('};')
	mut out := []u8{}
	for n in body.split(',') {
		t := n.trim_space()
		if t != '' {
			out << u8(t.int())
		}
	}
	return out
}

// make_ttc builds a TrueType collection of `fonts` (TTF files): font i is font_no i.
fn make_ttc(fonts [][]u8) []u8 {
	mut out := []u8{}
	be32 := fn (mut out []u8, at int, v u32) {
		out[at] = u8(v >> 24)
		out[at + 1] = u8(v >> 16)
		out[at + 2] = u8(v >> 8)
		out[at + 3] = u8(v)
	}
	out << 'ttcf'.bytes()
	out << [u8(0), 1, 0, 0, 0, 0, 0, u8(fonts.len)]
	out << []u8{len: 4 * fonts.len}
	for n, f in fonts {
		for out.len % 4 != 0 {
			out << 0
		}
		base := out.len
		be32(mut out, 12 + 4 * n, u32(base))
		out << f
		// table offsets are from the start of the file: move them by `base`
		num_tables := int(u32(f[4]) << 8 | f[5])
		for t in 0 .. num_tables {
			at := base + 12 + 16 * t + 8
			off := u32(out[at]) << 24 | u32(out[at + 1]) << 16 | u32(out[at + 2]) << 8 | out[at + 3]
			be32(mut out, at, off + u32(base))
		}
	}
	return out
}

// live_bakes returns the baked sizes of `font` that Dear ImGui still uses (not
// discarded).
fn live_bakes(font &C.ImFont) []f32 {
	pool := &font.OwnerAtlas.Builder.BakedPool
	mut out := []f32{}
	for i in 0 .. int(pool.Size) {
		b := unsafe { &pool.Blocks.Data[i / 32][i % 32] }
		if b.OwnerFont == font && b.get_want_destroy() == 0 {
			out << b.Size
		}
	}
	return out
}

// vertex_bounds returns the smallest and the largest vertex position of `dl` from vertex
// `from` on.
fn vertex_bounds(dl &C.ImDrawList, from int) (imgui.Vec2, imgui.Vec2) {
	mut lo := imgui.vec2(math.max_f32, math.max_f32)
	mut hi := imgui.vec2(-math.max_f32, -math.max_f32)
	for i in from .. int(dl.VtxBuffer.Size) {
		p := unsafe { dl.VtxBuffer.Data[i].pos }
		lo = imgui.vec2(math.min(lo.x, p.x), math.min(lo.y, p.y))
		hi = imgui.vec2(math.max(hi.x, p.x), math.max(hi.y, p.y))
	}
	return lo, hi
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
			f.sizes[name] = imgui.calc_text_size('Hello World')
			f.sizes[name + ' iii'] = imgui.calc_text_size('iiiiii')
			f.sizes[name + ' WWW'] = imgui.calc_text_size('WWWWWW')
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
	// A valid header with a truncated or corrupt body is refused before Dear ImGui's
	// decoder (which reads past the end and asserts) sees it.
	assert atlas.add_font_from_memory_compressed_ttf(compressed[..16]) == none
	assert atlas.add_font_from_memory_compressed_ttf(compressed[..compressed.len / 2]) == none
	assert atlas.add_font_from_memory_compressed_ttf(compressed[..compressed.len - 1]) == none
	assert atlas.add_font_from_memory_compressed_ttf(compressed[..compressed.len - 6]) == none
	mut bad_sum := compressed.clone()
	bad_sum[bad_sum.len - 1] ^= 1
	assert atlas.add_font_from_memory_compressed_ttf(bad_sum) == none
	mut bad_byte := compressed.clone()
	bad_byte[1000] ^= 0xff // inside the first literal run: the checksum differs
	assert atlas.add_font_from_memory_compressed_ttf(bad_byte) == none
	mut long_run := stb_header(200) // a literal run of 200 bytes of which 10 are there
	long_run << [u8(0x07), 0, 199]
	long_run << []u8{len: 10}
	assert atlas.add_font_from_memory_compressed_ttf(long_run) == none
	mut too_long := stb_header(150) // more output than the header says
	too_long << [u8(0x07), 0, 199]
	too_long << []u8{len: 200}
	too_long << stb_end([]u8{len: 200})
	assert atlas.add_font_from_memory_compressed_ttf(too_long) == none
	mut short := stb_header(300) // the stream ends before 300 bytes are written
	short << [u8(0x07), 0, 199]
	short << []u8{len: 200}
	short << stb_end([]u8{len: 200})
	assert atlas.add_font_from_memory_compressed_ttf(short) == none
	mut far_back := stb_header(200) // a back reference before the start of the output
	far_back << [u8(0x80), 5]
	assert atlas.add_font_from_memory_compressed_ttf(far_back) == none
	mut bad_token := stb_header(200)
	bad_token << [u8(0x00), 0, 0, 0, 0, 0]
	assert atlas.add_font_from_memory_compressed_ttf(bad_token) == none
	assert atlas.add_font_from_memory_compressed_base85_ttf(encode85(compressed[..compressed.len / 2])) == none
	assert atlas.add_font_from_memory_compressed_base85_ttf(encode85(bad_sum)) == none
	assert atlas.add_font_from_memory_compressed_base85_ttf('') == none
	assert atlas.add_font_from_memory_compressed_base85_ttf('abcd') == none
	assert atlas.add_font_from_memory_compressed_base85_ttf('abcd\\'.repeat(5)) == none
	assert atlas.add_font_from_memory_compressed_base85_ttf(encode85(karla)) == none
	assert atlas.add_font(data: karla, glyph_offset: imgui.vec2(0, 1)) == none
	assert atlas.add_font(data: karla, rasterizer_density: 0) == none
	assert atlas.add_font(data: karla, glyph_exclude_ranges: []u16{len: 66, init: u16(index + 1)}) == none
	assert atlas.Fonts.Size == 8

	// Real binary_to_compressed_c output (with back references) decodes, also with the
	// zeros its base85 and u32 forms add after the end, and gives the same font as the
	// uncompressed file.
	roboto_again := font_bytes('Roboto-Medium.ttf')
	proggy := embedded_font('proggy_clean_ttf')
	assert proggy.len == 9583
	z := atlas.add_font_from_memory_compressed_ttf(proggy, size_pixels: 13) or { panic('proggy') }
	mut padded := proggy.clone()
	padded << [u8(0), 0, 0]
	z2 := atlas.add_font_from_memory_compressed_ttf(padded, size_pixels: 13) or {
		panic('padded')
	}
	z85 := atlas.add_font_from_memory_compressed_base85_ttf(encode85(proggy), size_pixels: 13) or {
		panic('proggy base85')
	}
	file := atlas.add_font(data: font_bytes('ProggyClean.ttf'), size_pixels: 13) or {
		panic('file')
	}
	forever := atlas.add_font_from_memory_compressed_ttf(embedded_font('proggy_forever_minimal_ttf')) or {
		panic('forever')
	}
	// every kind of token decodes (the checksum is verified on the decoded data)
	every, decoded := stb_every_token(roboto_again)
	assert decoded.len > roboto_again.len
	tokens := atlas.add_font_from_memory_compressed_ttf(every, size_pixels: 13) or {
		panic('every token')
	}
	plain := atlas.add_font(data: roboto_again, size_pixels: 13) or { panic('plain') }
	mut one_off := every.clone()
	one_off[every.len - 7] ^= 1 // the last length of the last back reference
	assert atlas.add_font_from_memory_compressed_ttf(one_off) == none
	assert atlas.Fonts.Size == 15
	h.frame(fn [z, z2, z85, file, forever, tokens, plain] (mut h testing.Harness) {
		text := 'Hello, World! 0123'
		want, _ := file.calc_text_size_a(13, math.max_f32, 0, text)
		for font in [z, z2, z85] {
			got, _ := font.calc_text_size_a(13, math.max_f32, 0, text)
			assert got == want
		}
		assert forever.is_glyph_in_font(`A`)
		a, _ := tokens.calc_text_size_a(13, math.max_f32, 0, text)
		b, _ := plain.calc_text_size_a(13, math.max_f32, 0, text)
		assert a == b
	})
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
	assert !unsafe { base.Sources.Data[0].MergeMode }
	assert unsafe { base.Sources.Data[1].MergeMode }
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
		// sizes are rounded: below 0.5 is 0, which Dear ImGui asserts on
		assert f.font_baked(0.3) == none
		assert f.font_baked(0.49) == none
		assert f.font_baked(f32(math.nan())) == none
		assert f.font_baked(f32(math.inf(1))) == none
		assert f.font_baked(3e9) == none
		assert (f.font_baked(0.5) or { panic('0.5') }).Size == 1
		assert (f.font_baked(29.6) or { panic('29.6') }).Size == 30
		assert f.font_baked(20, density: 0) == none
		assert f.font_baked(20, density: f32(math.nan())) == none
		assert (f.font_baked(20, density: -5) or { panic('current') }).RasterizerDensity == 1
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
		// the pages c_begin / 8192 to c_last / 8192: none when c_begin > c_last
		assert !f.is_glyph_range_unused(0, 0x2000)
		assert f.is_glyph_range_unused(0x2000, 0)
		assert f.is_glyph_range_unused(0x2000, 0x3FFF)

		// measuring
		hello, n := f.calc_text_size_a(30, math.max_f32, 0, 'Hello')
		assert n == 5
		imgui.push_font(f, 30)
		assert hello == imgui.calc_text_size('Hello')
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
		// sizes Dear ImGui cannot bake: the text has a zero size and does not wrap
		for size in [f32(0), 0.3, -2, f32(math.nan())] {
			zs, zn := f.calc_text_size_a(size, math.max_f32, 0, long)
			assert zs == imgui.Vec2{} && zn == long.len
			assert f.calc_word_wrap_position(size, long, 120) == long.len
		}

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
		// nothing for sizes that cannot be baked, nor for a nil draw list
		f.render_char(dl, 0.3, pos, white, `A`)
		f.render_text(dl, 0.3, pos, white, clip, 'AB')
		f.render_char(unsafe { nil }, 20, pos, white, `A`)
		f.render_text(unsafe { nil }, 20, pos, white, clip, 'AB')
		p.vertices << dl.VtxBuffer.Size

		// wrap_width: 'CD' is on the second line, 20 pixels lower
		mut from := int(dl.VtxBuffer.Size)
		f.render_text(dl, 20, pos, white, clip, 'AB CD')
		_, one_line := vertex_bounds(dl, from)
		from = int(dl.VtxBuffer.Size)
		f.render_text(dl, 20, pos, white, clip, 'AB CD', wrap_width: 30)
		_, two_lines := vertex_bounds(dl, from)
		assert one_line.y < pos.y + 20
		assert two_lines.y > pos.y + 20 && two_lines.y < pos.y + 40
		assert two_lines.x < one_line.x
		// flags: cpu_fine_clip cuts the quads at the clip rectangle on the CPU
		narrow := imgui.vec4(pos.x, pos.y, pos.x + 5, pos.y + 100)
		from = int(dl.VtxBuffer.Size)
		f.render_text(dl, 20, pos, white, narrow, 'W')
		_, unclipped := vertex_bounds(dl, from)
		from = int(dl.VtxBuffer.Size)
		f.render_text(dl, 20, pos, white, narrow, 'W', flags: .cpu_fine_clip)
		_, clipped_w := vertex_bounds(dl, from)
		assert unclipped.x > pos.x + 10
		assert clipped_w.x == pos.x + 5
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
	assert v[7] == v[6]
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
	// an incomplete last pair is ignored
	b.add_ranges([u16(`0`), `3`, `x`])
	b.add_ranges([u16(`A`), `B`, `X`, `Z`, `a`])
	assert b.build_ranges() == [u16(`0`), `3`, `A`, `B`, `X`, `Z`]
	b.clear()
	// U+0000 is a code point like any other here (a 0 does not end a V list)
	b.set_bit(0)
	b.set_bit(1)
	b.set_bit(`A`)
	assert b.bit(0)
	assert b.build_ranges() == [u16(0), 1, `A`, `A`]
	mut b2 := imgui.FontGlyphRangesBuilder.new()
	b2.add_ranges(b.build_ranges())
	assert b2.build_ranges() == [u16(0), 1, `A`, `A`]
	b2.clear()
	b2.add_ranges([u16(0), 0, `b`, `c`])
	assert b2.build_ranges() == [u16(0), 0, `b`, `c`]
	b2.clear()
	b2.add_ranges([u16(`b`), `c`, 0, `a`])
	assert b2.build_ranges() == [u16(0), `c`]
	b2.free()
	b.clear()
	b.add_text('a\x00b')
	assert b.build_ranges() == [u16(0), 0, `a`, `b`]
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
			p.sizes << imgui.calc_text_size('Hello')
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
	// the sizes used in the last frame are kept; once unused for a frame, compact_cache
	// discards them
	assert live_bakes(p.font).len >= 5
	atlas.compact_cache()
	assert live_bakes(p.font).len >= 5
	assert p.font.LastBaked != unsafe { nil }
	h.frame(fn (mut h testing.Harness) {
		imgui.text('only the default font')
	})
	assert live_bakes(p.font).len >= 5
	atlas.compact_cache()
	assert live_bakes(p.font) == []
	assert p.font.LastBaked == unsafe { nil }
	assert live_bakes(first).len > 0 // used in that frame

	// a font of another atlas is ignored; a removed font is freed
	not_ours := C.ImFont_ImFont()
	assert !not_ours.is_loaded()
	assert !atlas.remove_font(not_ours)
	// a font without an atlas cannot be baked, measured or drawn
	assert not_ours.font_baked(20) == none
	ns, nn := not_ours.calc_text_size_a(20, math.max_f32, 0, 'abc')
	assert ns == imgui.Vec2{} && nn == 3
	assert not_ours.calc_word_wrap_position(20, 'abc', 1) == 3
	C.ImFont_destroy(not_ours)
	assert atlas.remove_font(p.font)
	assert !atlas.remove_font(unsafe { nil })
	p.font = unsafe { nil }
	assert atlas.Fonts.Size == 1
	assert unsafe { atlas.Fonts.Data[0] } == first
	h.frame(ui)

	// clear_input_data frees the sources: loaded glyphs stay, no new ones load
	h.frame(fn (mut h testing.Harness) {
		imgui.text('ABC')
	})
	assert atlas.clear_input_data()
	assert atlas.Sources.Size == 0
	assert first.Sources.Size == 0
	assert first.Flags.has(.no_load_glyphs)
	h.frame(fn (mut h testing.Harness) {
		imgui.text('ABC xyz')
	})

	// clear_fonts and clear: the next frame falls back to the built-in font
	assert atlas.clear_fonts()
	assert atlas.Fonts.Size == 0
	h.frame(ui)
	assert atlas.Fonts.Size == 1
	assert !atlas.clear_tex_data() // not for dynamic atlases
	assert atlas.clear()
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
	mut a := imgui.FontAtlas.new()
	mut atlas := a.raw()
	assert atlas != unsafe { nil }
	assert atlas.RefCount == 0
	assert !atlas.RendererHasTextures
	f := atlas.add_font_default_bitmap() or { panic('bitmap') }
	assert f.OwnerAtlas == atlas
	assert atlas.TexData.Pixels != unsafe { nil }
	// such an atlas is locked during a frame: nothing changes it then
	atlas.Locked = true
	assert !atlas.clear_tex_data()
	assert atlas.TexData.Pixels != unsafe { nil }
	a.free() // ignored while locked
	assert a.raw() == atlas
	atlas.Locked = false
	assert atlas.clear_tex_data()
	assert atlas.TexData.Pixels == unsafe { nil }
	// a context that uses the atlas holds a reference: free() leaves it alone
	atlas.RefCount = 1
	a.free()
	assert a.raw() == atlas
	atlas.RefCount = 0
	a.free()
	assert a.raw() == unsafe { nil }
	a.free()
	assert a.raw() == unsafe { nil }
}

fn test_font_config_reaches_the_font_source() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	atlas := imgui.io().Fonts
	f := atlas.add_font(
		name:                  'All options'
		data:                  font_bytes('Roboto-Medium.ttf')
		size_pixels:           20
		pixel_snap_h:          true
		oversample_h:          3
		oversample_v:          2
		ellipsis_char:         `…`
		glyph_ranges:          [u16(0), 0x7E, 0xA0]
		glyph_exclude_ranges:  [u16(`0`), `9`]
		glyph_offset:          imgui.vec2(1, 2)
		glyph_min_advance_x:   3
		glyph_max_advance_x:   40
		glyph_extra_advance_x: 0.5
		font_loader_flags:     .bold
		rasterizer_multiply:   1.5
		rasterizer_density:    2
		extra_size_scale:      1.25
		flags:                 .no_load_error
	) or { panic('all') }
	src := unsafe { f.Sources.Data[0] }
	assert unsafe { cstring_to_vstring(&src.Name[0]) } == 'All options'
	assert src.FontNo == 0
	assert src.SizePixels == 20
	assert !src.MergeMode
	assert src.PixelSnapH
	assert src.OversampleH == 3
	assert src.OversampleV == 2
	assert src.EllipsisChar == u16(`…`)
	// the pair that starts at U+0000 starts at 1 (a 0 ends the C list)
	r := unsafe { src.GlyphRanges }
	assert unsafe { r[0] == 1 && r[1] == 0x7E && r[2] == 0 }
	ex := unsafe { src.GlyphExcludeRanges }
	assert unsafe { ex[0] == `0` && ex[1] == `9` && ex[2] == 0 }
	assert imgui.Vec2.from_c(src.GlyphOffset) == imgui.vec2(1, 2)
	assert src.GlyphMinAdvanceX == 3
	assert src.GlyphMaxAdvanceX == 40
	assert src.GlyphExtraAdvanceX == 0.5
	assert src.FontLoaderFlags == u32(imgui.FreeTypeLoaderFlags.bold)
	assert src.RasterizerMultiply == 1.5
	assert src.RasterizerDensity == 2
	assert src.ExtraSizeScale == 1.25
	assert src.Flags.has(.no_load_error)
	assert f.LegacySize == 20
	assert f.CurrentRasterizerDensity == 2
}

struct MetricsProbe {
mut:
	fonts map[string]&C.ImFont
	adv   map[string]f32
	glyph map[string]imgui.FontGlyph
	size  map[string]imgui.Vec2
}

fn test_font_config_glyph_metrics_and_font_no() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	atlas := imgui.io().Fonts
	roboto := font_bytes('Roboto-Medium.ttf')
	cousine := font_bytes('Cousine-Regular.ttf')
	mut p := &MetricsProbe{}
	p.fonts['plain'] = atlas.add_font(data: roboto, size_pixels: 20) or { panic('plain') }
	p.fonts['min'] = atlas.add_font(data: roboto, size_pixels: 20, glyph_min_advance_x: 15) or {
		panic('min')
	}
	p.fonts['max'] = atlas.add_font(data: roboto, size_pixels: 20, glyph_max_advance_x: 6) or {
		panic('max')
	}
	p.fonts['extra'] = atlas.add_font(data: roboto, size_pixels: 20, glyph_extra_advance_x: 4) or {
		panic('extra')
	}
	p.fonts['offset'] = atlas.add_font(
		data:         roboto
		size_pixels:  20
		glyph_offset: imgui.vec2(3, 5)
	) or {
		panic('offset')
	}
	p.fonts['scale'] = atlas.add_font(data: roboto, size_pixels: 20, extra_size_scale: 2) or {
		panic('scale')
	}
	p.fonts['dark'] = atlas.add_font(data: roboto, size_pixels: 20, rasterizer_multiply: 0.25) or {
		panic('dark')
	}
	p.fonts['ov'] = atlas.add_font(data: roboto, size_pixels: 20, oversample_v: 2) or {
		panic('ov')
	}
	// font_no picks the font of a collection: Cousine is font 0, Roboto font 1
	ttc := make_ttc([cousine, roboto])
	p.fonts['ttc0'] = atlas.add_font(data: ttc, name: 'ttc0') or { panic('ttc0') }
	p.fonts['ttc1'] = atlas.add_font(data: ttc, font_no: 1, name: 'ttc1') or { panic('ttc1') }
	assert unsafe { p.fonts['ttc1'].Sources.Data[0].FontNo } == 1
	h.frame(fn [mut p] (mut h testing.Harness) {
		for name, font in p.fonts {
			b := font.font_baked(20) or { panic(name) }
			p.adv[name + ' i'] = b.char_advance(`i`)
			p.adv[name + ' W'] = b.char_advance(`W`)
			p.glyph[name] = b.find_glyph(`A`)
			p.size[name + ' iii'], _ = font.calc_text_size_a(20, math.max_f32, 0, 'iiiiii')
			p.size[name + ' WWW'], _ = font.calc_text_size_a(20, math.max_f32, 0, 'WWWWWW')
		}
	})
	plain := p.glyph['plain']
	// glyph_min_advance_x widens narrow glyphs only, glyph_max_advance_x narrows wide ones
	assert p.adv['plain i'] < 15 && p.adv['min i'] == 15
	assert p.adv['min W'] == p.adv['plain W']
	assert p.adv['plain W'] > 6 && p.adv['max W'] == 6
	assert p.adv['max i'] == p.adv['plain i']
	// glyph_extra_advance_x is added to every advance
	assert p.adv['extra i'] == p.adv['plain i'] + 4
	// glyph_offset moves the glyph (whole pixels at the reference size)
	off := p.glyph['offset']
	assert off.x0 == plain.x0 + 3 && off.y0 == plain.y0 + 5
	assert off.advance_x == plain.advance_x
	// extra_size_scale rasterizes larger glyphs
	assert p.glyph['scale'].size().y > plain.size().y * 1.5
	// rasterizer_multiply and oversample_v change the rasterized pixels, not the layout
	assert p.glyph['dark'].advance_x == plain.advance_x
	assert p.glyph['ov'].advance_x == plain.advance_x
	// font_no: font 0 is the monospaced Cousine, font 1 is Roboto
	assert p.size['ttc0 iii'].x == p.size['ttc0 WWW'].x
	assert p.size['ttc1 iii'].x < p.size['ttc1 WWW'].x
	assert p.size['ttc1 WWW'] == p.size['plain WWW']
}

struct PixelProbe {
mut:
	sum map[string]u64
}

// glyph_ink returns the sum of the atlas pixels (alpha) under `g`.
fn glyph_ink(atlas &C.ImFontAtlas, g imgui.FontGlyph) u64 {
	tex := atlas.TexData
	w := int(tex.Width)
	x0 := int(g.u0 * f32(w) + 0.5)
	x1 := int(g.u1 * f32(w) + 0.5)
	y0 := int(g.v0 * f32(tex.Height) + 0.5)
	y1 := int(g.v1 * f32(tex.Height) + 0.5)
	bpp := int(tex.BytesPerPixel)
	mut sum := u64(0)
	for y in y0 .. y1 {
		for x in x0 .. x1 {
			sum += unsafe { tex.Pixels[(y * w + x) * bpp + bpp - 1] }
		}
	}
	return sum
}

fn test_font_config_rasterizer_options_change_pixels() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	atlas := imgui.io().Fonts
	roboto := font_bytes('Roboto-Medium.ttf')
	plain := atlas.add_font(data: roboto, size_pixels: 20) or { panic('plain') }
	dark := atlas.add_font(data: roboto, size_pixels: 20, rasterizer_multiply: 0.25) or {
		panic('dark')
	}
	mut p := &PixelProbe{}
	h.frame(fn [plain, dark, mut p] (mut h testing.Harness) {
		for name, font in {
			'plain': plain
			'dark':  dark
		} {
			b := font.font_baked(20) or { panic(name) }
			p.sum[name] = glyph_ink(font.OwnerAtlas, b.find_glyph(`W`))
		}
	})
	assert p.sum['plain'] > 0
	assert p.sum['dark'] < p.sum['plain'] / 2
}

fn test_merge_into_a_font_with_an_implicit_size() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	atlas := imgui.io().Fonts
	cousine := font_bytes('Cousine-Regular.ttf')
	// the built-in font without a size has an implicit reference size: Dear ImGui
	// asserts when a source with an explicit size is merged into it
	implicit := atlas.add_font_default_vector() or { panic('vector') }
	assert implicit.Flags.has(.implicit_ref_size)
	assert atlas.add_font(data: cousine, merge_mode: true, size_pixels: 20) == none
	assert atlas.add_font_default_bitmap(merge_mode: true) == none // the built-in fonts use 13
	assert implicit.Sources.Size == 1
	merged := atlas.add_font(data: cousine, merge_mode: true) or { panic('merge') }
	assert merged == implicit
	assert implicit.Sources.Size == 2
	// into a font with an explicit size, both work
	explicit := atlas.add_font_default_vector(size_pixels: 20) or { panic('explicit') }
	assert !explicit.Flags.has(.implicit_ref_size)
	assert (atlas.add_font_default_bitmap(merge_mode: true) or { panic('bitmap') }) == explicit
	assert (atlas.add_font(data: cousine, merge_mode: true, size_pixels: 16) or { panic('m2') }) == explicit
	assert explicit.Sources.Size == 3
	assert atlas.Fonts.Size == 2
}

struct LockedProbe {
mut:
	used   &C.ImFont = unsafe { nil }
	unused &C.ImFont = unsafe { nil }
	extra  &C.ImFont = unsafe { nil }
	done   bool
}

fn test_locked_atlas() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut atlas := imgui.io().Fonts
	mut p := &LockedProbe{}
	p.used = atlas.add_font_from_memory_ttf(font_bytes('Roboto-Medium.ttf'), size_pixels: 20) or {
		panic('used')
	}
	p.unused = atlas.add_font_from_memory_ttf(font_bytes('Karla-Regular.ttf'), size_pixels: 20) or {
		panic('unused')
	}
	p.extra = atlas.add_font_default_bitmap() or { panic('extra') }
	h.frame(fn [mut p] (mut h testing.Harness) {
		imgui.push_font(p.used, 20)
		imgui.text('baked at 20')
		imgui.pop_font()
	})
	// A renderer without dynamic textures locks the atlas during a frame (NullBackend
	// has them, so the test locks it itself): nothing may change the atlas then, and
	// no size can be baked.
	h.frame(fn [mut p] (mut h testing.Harness) {
		mut atlas := imgui.io().Fonts
		atlas.Locked = true
		defer {
			atlas.Locked = false
		}
		cousine := font_bytes('Cousine-Regular.ttf')
		assert atlas.add_font(data: cousine) == none
		assert atlas.add_font_from_memory_ttf(cousine) == none
		assert atlas.add_font_default_vector() == none
		assert atlas.add_font_default_bitmap() == none
		assert !atlas.remove_font(p.extra)
		assert !atlas.clear_fonts()
		assert !atlas.clear_input_data()
		assert !atlas.clear()
		assert !atlas.clear_tex_data()
		assert atlas.Fonts.Size == 3
		// a baked size of the font is used instead of baking a new one
		b := p.used.font_baked(20) or { panic('20') }
		assert b.Size == 20
		closest := p.used.font_baked(35) or { panic('35') }
		assert closest.Size == 20
		// another size at another density is a closest match, the same size is not
		assert (p.used.font_baked(35, density: 2) or { panic('35 x2') }).Size == 20
		assert p.used.font_baked(20, density: 2) == none
		// a font without baked sizes cannot be used
		assert p.unused.font_baked(20) == none
		s, n := p.unused.calc_text_size_a(20, math.max_f32, 0, 'abc')
		assert s == imgui.Vec2{} && n == 3
		assert p.unused.calc_word_wrap_position(20, 'abc def', 5) == 7
		dl := C.igGetWindowDrawList()
		before := dl.VtxBuffer.Size
		p.unused.render_char(dl, 20, imgui.vec2(0, 0), 0xffffffff, `A`)
		p.unused.render_text(dl, 20, imgui.vec2(0, 0), 0xffffffff, imgui.vec4(0, 0, 800, 600),
			'abc')
		assert dl.VtxBuffer.Size == before
		p.done = true
	})
	assert p.done
	assert !atlas.Locked
	assert atlas.remove_font(p.extra)
	assert atlas.Fonts.Size == 2
	h.frame(fn [mut p] (mut h testing.Harness) {
		assert (p.unused.font_baked(20) or { panic('unlocked') }).Size == 20
	})
}

fn test_add_font_from_file_ttf_and_fonts_of_a_v_atlas() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	// an atlas created by V code loads files too, with the same FontConfig options
	mut a := imgui.FontAtlas.new()
	defer {
		a.free()
	}
	atlas := a.raw()
	assert atlas.fonts().len == 0
	path := os.join_path(fonts_dir, 'Cousine-Regular.ttf')
	cousine := atlas.add_font_from_file_ttf(path, size_pixels: 18, name: 'from file') or {
		panic('Cousine')
	}
	assert cousine.LegacySize == 18
	assert cousine.debug_name() == 'from file'
	// merged into the last font: no new font
	merged := atlas.add_font_from_file_ttf(os.join_path(fonts_dir, 'Karla-Regular.ttf'),
		merge_mode: true
	) or { panic('merge') }
	assert merged == cousine
	def := atlas.add_font_default() or { panic('default') }
	assert atlas.fonts() == [cousine, def]
	// what Dear ImGui would abort on is none
	assert atlas.add_font_from_file_ttf(os.join_path(fonts_dir, 'missing.ttf')) == none
	assert atlas.add_font_from_file_ttf(path, glyph_offset: imgui.vec2(0, 1)) == none
	assert atlas.add_font_from_file_ttf(path, rasterizer_density: 0) == none
	assert atlas.fonts().len == 2
	// the context's atlas: add_font_file is add_font_from_file_ttf on io().Fonts
	ctx_atlas := imgui.io().Fonts
	before := ctx_atlas.fonts()
	f := imgui.add_font_file(path, size_pixels: 21) or { panic('ctx Cousine') }
	assert ctx_atlas.fonts() == arrays_concat(before, f)
	assert f.LegacySize == 21
	assert atlas.fonts().len == 2
	assert atlas.remove_font(def)
	assert atlas.fonts() == [cousine]
}

fn arrays_concat(a []&C.ImFont, f &C.ImFont) []&C.ImFont {
	mut out := a.clone()
	out << f
	return out
}

// FtAllocs counts what FreeType allocates through set_freetype_allocator_functions.
struct FtAllocs {
mut:
	allocs int
	frees  int
}

fn ft_alloc(sz uint, user_data voidptr) voidptr {
	mut c := unsafe { &FtAllocs(user_data) }
	c.allocs++
	return imgui.mem_alloc(sz)
}

fn ft_free(ptr voidptr, user_data voidptr) {
	if ptr != unsafe { nil } {
		mut c := unsafe { &FtAllocs(user_data) }
		c.frees++
	}
	imgui.mem_free(ptr)
}

// ft_alloc_default and ft_free_default do what FreeType's default functions do (Dear
// ImGui's allocator), to restore the default: there is no getter.
fn ft_alloc_default(sz uint, _ voidptr) voidptr {
	return imgui.mem_alloc(sz)
}

fn ft_free_default(ptr voidptr, _ voidptr) {
	imgui.mem_free(ptr)
}

fn test_set_freetype_allocator_functions() {
	mut c := &FtAllocs{}
	// the allocator is global: set it before FreeType loads anything (the harness's
	// atlas creates its FreeType library when use_freetype() is called)
	imgui.set_freetype_allocator_functions(ft_alloc, ft_free, user_data: c)
	defer {
		imgui.set_freetype_allocator_functions(ft_alloc_default, ft_free_default)
	}
	mut h := testing.Harness.new(freetype: true)
	font := imgui.io().Fonts.add_font_from_memory_ttf(font_bytes('Roboto-Medium.ttf'),
		size_pixels: 20
	) or { panic('roboto') }
	h.frame(fn [font] (mut h testing.Harness) {
		imgui.push_font(font, 20)
		imgui.text('FreeType renders this')
		imgui.pop_font()
	})
	assert c.allocs > 0
	loaded := c.allocs
	h.free()
	// destroying the context frees what FreeType allocated
	assert c.frees > 0 && c.frees <= c.allocs
	assert c.allocs == loaded
}
