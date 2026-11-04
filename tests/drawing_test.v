// Tests of the drawing group: draw lists (shapes, text, paths, polygons, images,
// clip and texture stacks, channels, callbacks, raw primitives), draw data, draw
// commands, splitters, images and texture data. Each draw-list call is checked by the
// vertices (positions, texture coordinates, colours), indices or commands it adds;
// images also by the texture id of the command that draws them. The null renderer
// never dereferences texture ids, so fake ids work headless.
module main

import math
import imgui
import imgui.testing

const white = u32(0xFFFFFFFF)
const red = u32(0xFF0000FF)
const blue = u32(0xFFFF0000)
const green = u32(0xFF00FF00)
const yellow = u32(0xFF00FFFF)

// Vtx is a draw-list vertex in V types.
struct Vtx {
	pos imgui.Vec2
	uv  imgui.Vec2
	col u32
}

// Growth is what one call added to a draw list.
struct Growth {
	name  string
	vtx   int
	idx   int
	verts []Vtx
}

// size is the extent of the added vertices.
fn (g Growth) size() imgui.Vec2 {
	lo, hi := bbox(g.verts)
	return hi - lo
}

// vertices returns the vertices of `dl` from index `start` on.
fn vertices(dl &C.ImDrawList, start int) []Vtx {
	mut out := []Vtx{}
	for i in start .. int(dl.VtxBuffer.Size) {
		v := unsafe { dl.VtxBuffer.Data[i] }
		out << Vtx{imgui.Vec2.from_c(v.pos), imgui.Vec2.from_c(v.uv), v.col}
	}
	return out
}

// bbox returns the top-left and bottom-right corners of the vertices' positions.
fn bbox(vs []Vtx) (imgui.Vec2, imgui.Vec2) {
	assert vs.len > 0
	mut lo := vs[0].pos
	mut hi := vs[0].pos
	for v in vs {
		lo = imgui.vec2(math.min(lo.x, v.pos.x), math.min(lo.y, v.pos.y))
		hi = imgui.vec2(math.max(hi.x, v.pos.x), math.max(hi.y, v.pos.y))
	}
	return lo, hi
}

// at returns the vertex at `pos` (the first one when several are).
fn at(vs []Vtx, pos imgui.Vec2) Vtx {
	for v in vs {
		if v.pos == pos {
			return v
		}
	}
	panic('no vertex at ${pos}')
}

// near tells whether `a` and `b` are within `eps` of each other.
fn near(a imgui.Vec2, b imgui.Vec2, eps f32) bool {
	return math.abs(a.x - b.x) <= eps && math.abs(a.y - b.y) <= eps
}

// rgb tells whether every vertex has the colour of `col`, ignoring alpha (anti-aliasing
// fringes are transparent).
fn rgb(vs []Vtx, col u32) bool {
	return vs.len > 0 && vs.all(it.col & 0x00FFFFFF == col & 0x00FFFFFF)
}

// path returns the points of the list's current path.
fn path(dl &C.ImDrawList) []imgui.Vec2 {
	mut out := []imgui.Vec2{}
	for i in 0 .. int(dl._Path.Size) {
		out << imgui.Vec2.from_c(unsafe { dl._Path.Data[i] })
	}
	return out
}

struct Probe {
mut:
	growth  map[string]Growth
	vecs    map[string]imgui.Vec2
	ints    map[string]int
	bools   map[string]bool
	ptrs    map[string]voidptr
	paths   map[string][]imgui.Vec2
	clicked int
}

// measure runs `draw` and records how many vertices and indices it added to `dl`.
fn (mut p Probe) measure(name string, dl &C.ImDrawList, draw fn ()) {
	v0 := int(dl.VtxBuffer.Size)
	i0 := int(dl.IdxBuffer.Size)
	draw()
	p.growth[name] = Growth{name, int(dl.VtxBuffer.Size) - v0, int(dl.IdxBuffer.Size) - i0, vertices(dl,
		v0)}
}

fn (p &Probe) ptr(name string) voidptr {
	return p.ptrs[name] or { unsafe { nil } }
}

fn (p &Probe) g(name string) Growth {
	return p.growth[name] or { panic('no measurement `${name}`') }
}

fn test_shapes_add_vertices() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Probe{}
	h.frame(fn [mut p] (mut h testing.Harness) {
		dl := imgui.window_draw_list()
		o := imgui.vec2(100, 100)
		a := o + imgui.vec2(50, 0)
		b := o + imgui.vec2(50, 50)
		c := o + imgui.vec2(0, 50)
		p.measure('line', dl, fn [dl, o, b] () {
			dl.add_line(o, b, red)
		})
		p.measure('line_thick', dl, fn [dl, o, b] () {
			dl.add_line(o, b, red, thickness: 3)
		})
		p.measure('line_h', dl, fn [dl] () {
			dl.add_line_h(10, 90, 20, red)
		})
		p.measure('line_h_thick', dl, fn [dl] () {
			dl.add_line_h(10, 90, 20, red, thickness: 6)
		})
		p.measure('line_v', dl, fn [dl] () {
			dl.add_line_v(20, 10, 90, red, thickness: 2)
		})
		p.measure('line_v_thick', dl, fn [dl] () {
			dl.add_line_v(20, 10, 90, red, thickness: 8)
		})
		p.measure('rect', dl, fn [dl, o, b] () {
			dl.add_rect(o, b, red)
		})
		p.measure('rect_thick', dl, fn [dl, o, b] () {
			dl.add_rect(o, b, red, thickness: 6)
		})
		p.measure('rect_rounded', dl, fn [dl, o, b] () {
			dl.add_rect(o, b, red,
				rounding:  8
				thickness: 2
				flags:     imgui.draw_flags_round_corners_top
			)
		})
		p.measure('rect_rounded_all', dl, fn [dl, o, b] () {
			dl.add_rect(o, b, red, rounding: 8, thickness: 2)
		})
		p.measure('rect_filled', dl, fn [dl, o, b] () {
			dl.add_rect_filled(o, b, red)
		})
		p.measure('rect_filled_rounded', dl, fn [dl, o, b] () {
			dl.add_rect_filled(o, b, red, rounding: 8, flags: .round_corners_bottom_left)
		})
		p.measure('rect_filled_rounded_all', dl, fn [dl, o, b] () {
			dl.add_rect_filled(o, b, red, rounding: 8)
		})
		p.measure('multi_color', dl, fn [dl, o, b] () {
			// upper left, upper right, bottom right, bottom left
			dl.add_rect_filled_multi_color(o, b, red, blue, green, yellow)
		})
		p.measure('quad', dl, fn [dl, o, a, b, c] () {
			dl.add_quad(o, a, b, c, red, thickness: 2)
		})
		p.measure('quad_thick', dl, fn [dl, o, a, b, c] () {
			dl.add_quad(o, a, b, c, red, thickness: 8)
		})
		p.measure('quad_filled', dl, fn [dl, o, a, b, c] () {
			dl.add_quad_filled(o, a, b, c, red)
		})
		p.measure('triangle', dl, fn [dl, o, a, b] () {
			dl.add_triangle(o, a, b, red)
		})
		p.measure('triangle_thick', dl, fn [dl, o, a, b] () {
			dl.add_triangle(o, a, b, red, thickness: 8)
		})
		p.measure('triangle_filled', dl, fn [dl, o, a, b] () {
			dl.add_triangle_filled(o, a, b, red)
		})
		p.measure('circle', dl, fn [dl, o] () {
			dl.add_circle(o, 20, red)
		})
		p.measure('circle_12', dl, fn [dl, o] () {
			dl.add_circle(o, 20, red, num_segments: 12, thickness: 2)
		})
		p.measure('circle_12_thick', dl, fn [dl, o] () {
			dl.add_circle(o, 20, red, num_segments: 12, thickness: 8)
		})
		p.measure('circle_6', dl, fn [dl, o] () {
			dl.add_circle(o, 20, red, num_segments: 6, thickness: 2)
		})
		p.measure('circle_filled', dl, fn [dl, o] () {
			dl.add_circle_filled(o, 20, red, num_segments: 12)
		})
		p.measure('ngon', dl, fn [dl, o] () {
			dl.add_ngon(o, 20, red, 6)
		})
		p.measure('ngon_thick', dl, fn [dl, o] () {
			dl.add_ngon(o, 20, red, 6, thickness: 8)
		})
		p.measure('ngon_filled', dl, fn [dl, o] () {
			dl.add_ngon_filled(o, 20, red, 6)
		})
		p.measure('ellipse', dl, fn [dl, o] () {
			dl.add_ellipse(o, imgui.vec2(30, 10), red, rot: 0.5, num_segments: 16)
		})
		p.measure('ellipse_flat', dl, fn [dl, o] () {
			dl.add_ellipse(o, imgui.vec2(30, 10), red, num_segments: 16)
		})
		p.measure('ellipse_8', dl, fn [dl, o] () {
			dl.add_ellipse(o, imgui.vec2(30, 10), red, num_segments: 8)
		})
		p.measure('ellipse_thick', dl, fn [dl, o] () {
			dl.add_ellipse(o, imgui.vec2(30, 10), red, num_segments: 16, thickness: 8)
		})
		p.measure('ellipse_filled', dl, fn [dl, o] () {
			dl.add_ellipse_filled(o, imgui.vec2(30, 10), red, num_segments: 16)
		})
		p.measure('ellipse_filled_rot', dl, fn [dl, o] () {
			dl.add_ellipse_filled(o, imgui.vec2(30, 10), red, rot: 0.5, num_segments: 16)
		})
		p.measure('bezier_cubic', dl, fn [dl, o, a, b, c] () {
			dl.add_bezier_cubic(o, a, b, c, red, 1, num_segments: 10)
		})
		p.measure('bezier_cubic_4', dl, fn [dl, o, a, b, c] () {
			dl.add_bezier_cubic(o, a, b, c, red, 1, num_segments: 4)
		})
		p.measure('bezier_cubic_thick', dl, fn [dl, o, a, b, c] () {
			dl.add_bezier_cubic(o, a, b, c, red, 8, num_segments: 10)
		})
		p.measure('bezier_quadratic', dl, fn [dl, o, a, b] () {
			dl.add_bezier_quadratic(o, a, b, red, 1, num_segments: 10)
		})
		p.measure('bezier_quadratic_4', dl, fn [dl, o, a, b] () {
			dl.add_bezier_quadratic(o, a, b, red, 1, num_segments: 4)
		})
		p.measure('bezier_quadratic_thick', dl, fn [dl, o, a, b] () {
			dl.add_bezier_quadratic(o, a, b, red, 8, num_segments: 10)
		})
		p.measure('polyline', dl, fn [dl, o, a, b, c] () {
			dl.add_polyline([o, a, b, c], red, 1)
		})
		p.measure('polyline_thick', dl, fn [dl, o, a, b, c] () {
			dl.add_polyline([o, a, b, c], red, 8)
		})
		p.measure('polyline_closed', dl, fn [dl, o, a, b, c] () {
			dl.add_polyline([o, a, b, c], red, 1, flags: .closed)
		})
		p.measure('polyline_empty', dl, fn [dl] () {
			dl.add_polyline([]imgui.Vec2{}, red, 1)
		})
		p.measure('convex', dl, fn [dl, o, a, b, c] () {
			dl.add_convex_poly_filled([o, a, b, c], red)
		})
		p.measure('concave', dl, fn [dl, o, a, b, c] () {
			// an L shape, clockwise
			dl.add_concave_poly_filled([o, a, a + imgui.vec2(0, 10), o + imgui.vec2(10, 10),
				c + imgui.vec2(10, 0), c], red)
		})
		p.ints['seg_small'] = dl.calc_circle_auto_segment_count(5)
		p.ints['seg_large'] = dl.calc_circle_auto_segment_count(200)
	})
	o := imgui.vec2(100, 100)
	b := o + imgui.vec2(50, 50)
	// every shape is drawn in its colour (the fringes are transparent)
	for name, g in p.growth {
		if name !in ['multi_color', 'polyline_empty'] {
			assert rgb(g.verts, red), name
		}
	}
	// Anti-aliased (the default): a 1-pixel line is a textured quad, a thick one has
	// fringes; a non-rounded filled rectangle is 4 vertices and 6 indices.
	assert p.g('line').vtx == 4 && p.g('line').idx == 6
	// textured lines are a quad up to 63 pixels thick
	assert p.g('line_thick').vtx == 4
	// thickness widens the line: a diagonal one grows on both axes
	assert p.g('line_thick').size().x > p.g('line').size().x + 1
	// the line goes from p1 to p2 (moved to the pixel centres, plus the fringe)
	l_lo, l_hi := bbox(p.g('line').verts)
	half := imgui.vec2(0.5, 0.5)
	assert near(l_lo, o + half, 1.5) && near(l_hi, b + half, 1.5)
	assert p.g('line_h').vtx == 4 && p.g('line_v').vtx > 0
	// add_line_h/v: from min to max at the coordinate (at the pixel centre), thickness
	// across
	h_lo, h_hi := bbox(p.g('line_h').verts)
	assert near(h_lo, imgui.vec2(10, 20), 1.5) && near(h_hi, imgui.vec2(91, 21), 1.5)
	assert p.g('line_h_thick').size().y > p.g('line_h').size().y + 4
	v_lo, v_hi := bbox(p.g('line_v').verts)
	assert near(v_lo, imgui.vec2(19.5, 10), 1.5) && near(v_hi, imgui.vec2(21.5, 91), 1.5)
	assert p.g('line_v_thick').size().x > p.g('line_v').size().x + 5
	assert p.g('rect').vtx > 0
	r_lo, r_hi := bbox(p.g('rect').verts)
	assert near(r_lo, o, 1.5) && near(r_hi, b, 1.5)
	assert p.g('rect_thick').size().x > p.g('rect').size().x + 4
	assert p.g('rect_rounded').vtx > p.g('rect').vtx
	// flags: two rounded corners have fewer vertices than four
	assert p.g('rect_rounded_all').vtx > p.g('rect_rounded').vtx
	assert p.g('rect_filled').vtx == 4 && p.g('rect_filled').idx == 6
	assert at(p.g('rect_filled').verts, o).col == red
	assert at(p.g('rect_filled').verts, b).col == red
	assert p.g('rect_filled_rounded').vtx > 4
	assert p.g('rect_filled_rounded_all').vtx > p.g('rect_filled_rounded').vtx
	// each corner has its colour
	mc := p.g('multi_color').verts
	assert p.g('multi_color').vtx == 4 && p.g('multi_color').idx == 6
	assert at(mc, o).col == red
	assert at(mc, imgui.vec2(b.x, o.y)).col == blue
	assert at(mc, b).col == green
	assert at(mc, imgui.vec2(o.x, b.y)).col == yellow
	// filled convex polygons with an anti-aliased fringe: 2 vertices per point,
	// (n - 2) * 3 + n * 6 indices
	assert p.g('quad_filled').vtx == 8 && p.g('quad_filled').idx == 2 * 3 + 4 * 6
	q_lo, q_hi := bbox(p.g('quad_filled').verts)
	assert near(q_lo, o, 1) && near(q_hi, b, 1)
	assert p.g('triangle_filled').vtx == 6 && p.g('triangle_filled').idx == 1 * 3 + 3 * 6
	assert p.g('ngon_filled').vtx == 12 && p.g('ngon_filled').idx == 4 * 3 + 6 * 6
	assert p.g('circle_filled').vtx == 24
	// a circle of radius 20 around its centre
	cf_lo, cf_hi := bbox(p.g('circle_filled').verts)
	assert near(cf_lo, o - imgui.vec2(20, 20), 1) && near(cf_hi, o + imgui.vec2(20, 20), 1)
	assert p.g('convex').vtx == 8
	assert p.g('concave').vtx == 12 && p.g('concave').idx == 4 * 3 + 6 * 6
	assert p.g('quad').vtx > 0 && p.g('triangle').vtx > 0
	// outline thickness widens the shape
	assert p.g('quad_thick').size().x > p.g('quad').size().x + 4
	assert p.g('triangle_thick').size().x > p.g('triangle').size().x + 4
	assert p.g('circle').vtx > 0 && p.g('circle_12').vtx > 0
	assert p.g('circle_12_thick').size().x > p.g('circle_12').size().x + 4
	// num_segments: points of the outline
	assert p.g('circle_6').vtx < p.g('circle_12').vtx
	assert p.g('ngon').vtx > 0
	assert p.g('ngon_thick').size().x > p.g('ngon').size().x + 4
	assert p.g('ellipse').vtx > 0 && p.g('ellipse_filled').vtx == 32
	assert p.g('ellipse_8').vtx < p.g('ellipse_flat').vtx
	assert p.g('ellipse_thick').size().y > p.g('ellipse_flat').size().y + 4
	// rot turns the ellipse: unrotated it is 60 x 20, turned by 0.5 rad about 53 x 34
	// (plus the outline and its fringe)
	assert p.g('ellipse_flat').size().y < 25 && p.g('ellipse_flat').size().x > 59
	assert p.g('ellipse').size().y > 30 && p.g('ellipse').size().x < 58
	assert p.g('ellipse_filled').size().y < 23
	assert p.g('ellipse_filled_rot').size().y > 30
	assert p.g('bezier_cubic').vtx > 0 && p.g('bezier_quadratic').vtx > 0
	// num_segments: points of the curve; thickness widens it
	assert p.g('bezier_cubic_4').vtx < p.g('bezier_cubic').vtx
	assert p.g('bezier_quadratic_4').vtx < p.g('bezier_quadratic').vtx
	assert p.g('bezier_cubic_thick').size().y > p.g('bezier_cubic').size().y + 5
	assert p.g('bezier_quadratic_thick').size().y > p.g('bezier_quadratic').size().y + 2
	assert p.g('bezier_quadratic_thick').size().x > p.g('bezier_quadratic').size().x + 2
	// the cubic curve starts at p1 and ends at p4
	cb_lo, cb_hi := bbox(p.g('bezier_cubic').verts)
	assert near(cb_lo, o, 1.5) && cb_hi.x <= b.x + 1.5 && cb_hi.y <= b.y + 1.5
	assert p.g('polyline_closed').idx > p.g('polyline').idx
	assert p.g('polyline_thick').size().y > p.g('polyline').size().y + 3
	assert p.g('polyline_empty').vtx == 0
	assert p.ints['seg_small'] > 0 && p.ints['seg_large'] > p.ints['seg_small']
}

fn test_text_is_drawn_unformatted() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Probe{}
	h.run(2, fn [mut p] (mut h testing.Harness) {
		dl := imgui.window_draw_list()
		pos := imgui.vec2(10, 300)
		p.vecs['font_size'] = imgui.vec2(C.igGetFontSize(), 0)
		p.measure('abc', dl, fn [dl, pos] () {
			dl.add_text(pos, red, 'abc')
		})
		p.measure('abc_moved', dl, fn [dl, pos] () {
			dl.add_text(pos + imgui.vec2(200, 50), blue, 'abc')
		})
		// '%s%n' would crash as a format; drawn as is it is 4 glyphs
		p.measure('format', dl, fn [dl, pos] () {
			dl.add_text(pos, white, '%s%n')
		})
		p.measure('space', dl, fn [dl, pos] () {
			dl.add_text(pos, white, 'a b')
		})
		p.measure('font', dl, fn [dl, pos] () {
			dl.add_text_font(unsafe { nil }, 0, pos, green, 'abc')
		})
		p.measure('font_big', dl, fn [dl, pos] () {
			dl.add_text_font(C.igGetFont(), 30, pos, white, 'abc')
		})
		p.measure('font_big_line', dl, fn [dl, pos] () {
			dl.add_text_font(C.igGetFont(), 30, pos, white, 'abc abc')
		})
		p.measure('font_big_wrapped', dl, fn [dl, pos] () {
			dl.add_text_font(C.igGetFont(), 30, pos, white, 'abc abc', wrap_width: 40)
		})
		p.measure('clipped_out', dl, fn [dl, pos] () {
			dl.add_text_font(unsafe { nil }, 0, pos, white, 'abc',
				cpu_fine_clip_rect: imgui.vec4(500, 500, 600, 600)
			)
		})
		p.measure('clipped_in', dl, fn [dl, pos] () {
			dl.add_text_font(unsafe { nil }, 0, pos, white, 'abc',
				cpu_fine_clip_rect: imgui.vec4(0, 0, 800, 600)
			)
		})
	})
	pos := imgui.vec2(10, 300)
	font_size := p.vecs['font_size'].x
	// 4 vertices and 6 indices per visible glyph
	assert p.g('abc').vtx == 12 && p.g('abc').idx == 18
	assert p.g('format').vtx == 16
	assert p.g('space').vtx == 8
	assert p.g('font').vtx == 12
	assert p.g('font_big_wrapped').vtx == 24
	assert p.g('clipped_out').vtx == 0
	assert p.g('clipped_in').vtx == 12
	// the glyphs are in the colour given, at `pos` (their top-left corner), within one
	// line of the font size
	assert p.g('abc').verts.all(it.col == red)
	assert p.g('abc_moved').verts.all(it.col == blue)
	assert p.g('font').verts.all(it.col == green)
	t_lo, t_hi := bbox(p.g('abc').verts)
	assert t_lo.x >= pos.x && t_lo.x < pos.x + 4 && t_lo.y >= pos.y && t_lo.y < pos.y + font_size
	assert t_hi.y <= pos.y + font_size + 1
	m_lo, _ := bbox(p.g('abc_moved').verts)
	assert m_lo == t_lo + imgui.vec2(200, 50)
	f_lo, _ := bbox(p.g('font').verts)
	assert f_lo == t_lo
	// font_size scales the glyphs: 30 pixels against the default 13
	assert p.g('font_big').size().y > 1.8 * p.g('font').size().y
	assert p.g('font_big').size().x > 1.8 * p.g('font').size().x
	// wrap_width puts the second word on a second line, one line height (30) lower
	assert p.g('font_big_wrapped').size().y >= p.g('font_big_line').size().y + 25
	assert p.g('font_big_wrapped').size().x < p.g('font_big_line').size().x
}

fn test_clip_rects() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Probe{}
	h.frame(fn [mut p] (mut h testing.Harness) {
		dl := imgui.window_draw_list()
		p.vecs['window_min'] = dl.clip_rect_min()
		p.vecs['window_max'] = dl.clip_rect_max()
		dl.push_clip_rect(imgui.vec2(10, 20), imgui.vec2(30, 40))
		p.vecs['min'] = dl.clip_rect_min()
		p.vecs['max'] = dl.clip_rect_max()
		dl.push_clip_rect(imgui.vec2(0, 0), imgui.vec2(25, 100),
			intersect_with_current_clip_rect: true
		)
		p.vecs['isect_min'] = dl.clip_rect_min()
		p.vecs['isect_max'] = dl.clip_rect_max()
		dl.pop_clip_rect()
		dl.push_clip_rect_full_screen()
		p.vecs['full_min'] = dl.clip_rect_min()
		p.vecs['full_max'] = dl.clip_rect_max()
		dl.pop_clip_rect()
		dl.pop_clip_rect()
		p.vecs['popped_max'] = dl.clip_rect_max()
		// the global clip rect also limits hovering
		imgui.push_clip_rect(imgui.vec2(0, 0), imgui.vec2(5, 5), false)
		p.vecs['global_max'] = dl.clip_rect_max()
		imgui.button('clipped')
		h.record('clipped')
		p.bools['hovered'] = imgui.is_item_hovered()
		imgui.pop_clip_rect()
		p.vecs['global_popped_max'] = dl.clip_rect_max()
	})
	assert p.vecs['min'] == imgui.vec2(10, 20) && p.vecs['max'] == imgui.vec2(30, 40)
	assert p.vecs['isect_min'] == imgui.vec2(10, 20) && p.vecs['isect_max'] == imgui.vec2(25, 40)
	assert p.vecs['full_min'].x <= 0 && p.vecs['full_max'].x >= 800 && p.vecs['full_max'].y >= 600
	assert p.vecs['popped_max'] == p.vecs['window_max']
	assert p.vecs['global_max'] == imgui.vec2(5, 5)
	assert p.vecs['global_popped_max'] == p.vecs['window_max']
	// The mouse over the button but outside the clip rectangle does not hover it.
	h.mouse_move(h.item('clipped').center())
	h.frame(fn [mut p] (mut h testing.Harness) {
		imgui.push_clip_rect(imgui.vec2(0, 0), imgui.vec2(5, 5), false)
		imgui.button('clipped')
		p.bools['hovered'] = imgui.is_item_hovered()
		imgui.pop_clip_rect()
		imgui.button('visible')
		h.record('visible')
	})
	assert !p.bools['hovered']
}

fn test_paths() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Probe{}
	h.frame(fn [mut p] (mut h testing.Harness) {
		dl := imgui.window_draw_list()
		o := imgui.vec2(200, 200)
		dl.path_line_to(o)
		dl.path_line_to_merge_duplicate(o)
		p.ints['merged'] = int(dl._Path.Size)
		dl.path_line_to(o)
		p.ints['duplicate'] = int(dl._Path.Size)
		dl.path_clear()
		p.ints['cleared'] = int(dl._Path.Size)
		dl.path_line_to(o)
		dl.path_bezier_cubic_curve_to(o + imgui.vec2(10, 0), o + imgui.vec2(20, 10), o + imgui.vec2(30,
			30),
			num_segments: 10
		)
		p.ints['cubic'] = int(dl._Path.Size)
		p.paths['cubic'] = path(dl)
		dl.path_bezier_quadratic_curve_to(o + imgui.vec2(0, 30), o + imgui.vec2(-10, 0),
			num_segments: 5
		)
		p.ints['quadratic'] = int(dl._Path.Size)
		p.paths['quadratic'] = path(dl)
		p.measure('stroke', dl, fn [dl] () {
			dl.path_stroke(red, thickness: 2, flags: .closed)
		})
		p.ints['after_stroke'] = int(dl._Path.Size)
		dl.path_rect(o, o + imgui.vec2(40, 20))
		p.ints['rect'] = int(dl._Path.Size)
		p.paths['rect'] = path(dl)
		p.measure('fill_convex', dl, fn [dl] () {
			dl.path_fill_convex(red)
		})
		dl.path_rect(o, o + imgui.vec2(40, 20),
			rounding: 5
			flags:    imgui.draw_flags_round_corners_all
		)
		p.ints['rect_rounded'] = int(dl._Path.Size)
		dl.path_clear()
		dl.path_arc_to(o, 20, 0, 3.14159, num_segments: 8)
		p.ints['arc'] = int(dl._Path.Size)
		p.paths['arc'] = path(dl)
		dl.path_clear()
		dl.path_arc_to(o, 20, 3.14159 / 2, 0, num_segments: 4)
		p.paths['arc_back'] = path(dl)
		dl.path_clear()
		dl.path_arc_to(o, 20, 0, 3.14159)
		p.ints['arc_auto'] = int(dl._Path.Size)
		dl.path_clear()
		dl.path_arc_to_fast(o, 20, 0, 3)
		p.ints['arc_fast'] = int(dl._Path.Size)
		p.paths['arc_fast'] = path(dl)
		dl.path_clear()
		dl.path_elliptical_arc_to(o, imgui.vec2(30, 10), 0, 0, 3.14159, num_segments: 6)
		p.ints['elliptical'] = int(dl._Path.Size)
		p.paths['elliptical'] = path(dl)
		dl.path_clear()
		dl.path_elliptical_arc_to(o, imgui.vec2(30, 10), 0.5, 0, 3.14159, num_segments: 6)
		p.paths['elliptical_rot'] = path(dl)
		dl.path_line_to(o)
		p.measure('fill_concave', dl, fn [dl] () {
			dl.path_fill_concave(red)
		})
		p.ints['after_fill'] = int(dl._Path.Size)
	})
	assert p.ints['merged'] == 1
	assert p.ints['duplicate'] == 2
	assert p.ints['cleared'] == 0
	assert p.ints['cubic'] == 11
	assert p.ints['quadratic'] == 16
	assert p.g('stroke').vtx > 0
	assert p.ints['after_stroke'] == 0
	assert p.ints['rect'] == 4
	assert p.g('fill_convex').vtx == 8
	assert p.ints['rect_rounded'] > 4
	assert p.ints['arc'] == 9
	assert p.ints['arc_auto'] > 2
	assert p.ints['arc_fast'] >= 2
	assert p.ints['elliptical'] == 7
	o := imgui.vec2(200, 200)
	// the cubic curve ends at p4, the quadratic one at p3
	assert near(p.paths['cubic'].last(), o + imgui.vec2(30, 30), 0.01)
	assert near(p.paths['quadratic'].last(), o + imgui.vec2(-10, 0), 0.01)
	// path_rect: the corners, clockwise from rect_min
	assert p.paths['rect'] == [o, o + imgui.vec2(40, 0), o + imgui.vec2(40, 20), o + imgui.vec2(0, 20)]
	// arcs go from a_min to a_max, clockwise on screen (y down): 0 is +x, pi/2 is +y
	assert near(p.paths['arc'].first(), o + imgui.vec2(20, 0), 0.01)
	assert near(p.paths['arc'][4], o + imgui.vec2(0, 20), 0.01)
	assert near(p.paths['arc'].last(), o + imgui.vec2(-20, 0), 0.01)
	assert near(p.paths['arc_back'].first(), o + imgui.vec2(0, 20), 0.01)
	assert near(p.paths['arc_back'].last(), o + imgui.vec2(20, 0), 0.01)
	// path_arc_to_fast counts twelfths of a turn: 0 .. 3 is 0 .. 90 degrees
	assert near(p.paths['arc_fast'].first(), o + imgui.vec2(20, 0), 0.01)
	assert near(p.paths['arc_fast'].last(), o + imgui.vec2(0, 20), 0.01)
	// the elliptical arc starts at (radius.x, 0) turned by rot
	assert near(p.paths['elliptical'].first(), o + imgui.vec2(30, 0), 0.01)
	assert near(p.paths['elliptical'][3], o + imgui.vec2(0, 10), 0.01)
	assert near(p.paths['elliptical_rot'].first(), o + imgui.vec2(30 * math.cosf(0.5),
		30 * math.sinf(0.5)), 0.01)
	assert near(p.paths['elliptical_rot'][3], o + imgui.vec2(-10 * math.sinf(0.5),
		10 * math.cosf(0.5)), 0.01)
	assert p.g('fill_concave').vtx == 16
	assert p.ints['after_fill'] == 0
}

// tex_ids returns the texture ids of the frame's commands that draw a user texture
// (TextureRef.id; the font atlas commands refer to an ImTextureData instead).
fn tex_ids() map[u64]int {
	mut out := map[u64]int{}
	for dl in imgui.draw_data().draw_lists() {
		for cmd in dl.commands() {
			if cmd.TexRef._TexData == unsafe { nil } && cmd.ElemCount > 0 {
				out[cmd.tex_id()] += int(cmd.ElemCount)
			}
		}
	}
	return out
}

fn test_images_draw_with_their_texture_id() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Probe{}
	ui := fn [mut p] (mut h testing.Harness) {
		dl := imgui.window_draw_list()
		p.measure('image', dl, fn () {
			imgui.image(imgui.texture_ref(0x101), imgui.vec2(32, 16))
		})
		h.record('image')
		p.measure('image_uv', dl, fn () {
			imgui.image(imgui.TextureRef{ id: 0x102 }, imgui.vec2(32, 16),
				uv0: imgui.vec2(0.5, 0.25)
				uv1: imgui.vec2(0.75, 1)
			)
		})
		p.measure('with_bg', dl, fn () {
			imgui.image_with_bg(imgui.texture_ref(0x103), imgui.vec2(20, 20),
				uv0:      imgui.vec2(0.25, 0)
				bg_col:   imgui.vec4(0, 0, 1, 1)
				tint_col: imgui.vec4(1, 0, 0, 1)
			)
		})
		h.record('with_bg')
		p.measure('with_bg_default', dl, fn () {
			imgui.image_with_bg(imgui.texture_ref(0x10C), imgui.vec2(20, 20))
		})
		p.measure('button', dl, fn [mut p] () {
			if imgui.image_button('btn', imgui.texture_ref(0x104), imgui.vec2(24, 24)) {
				p.clicked++
			}
		})
		h.record('button')
		p.measure('button2', dl, fn () {
			imgui.image_button('btn2', imgui.texture_ref(0x10A), imgui.vec2(24, 24),
				uv0:      imgui.vec2(0.25, 0.25)
				uv1:      imgui.vec2(0.5, 0.5)
				bg_col:   imgui.vec4(0, 1, 0, 1)
				tint_col: imgui.vec4(0, 0, 1, 1)
			)
		})
		o := imgui.vec2(300, 300)
		p.measure('add_image', dl, fn [dl, o] () {
			dl.add_image(imgui.texture_ref(0x105), o, o + imgui.vec2(10, 10))
		})
		p.measure('add_image_cfg', dl, fn [dl, o] () {
			dl.add_image(imgui.texture_ref(0x106), o, o + imgui.vec2(10, 10),
				uv_min: imgui.vec2(0, 1)
				uv_max: imgui.vec2(1, 0)
				col:    red
			)
		})
		p.measure('quad', dl, fn [dl, o] () {
			dl.add_image_quad(imgui.texture_ref(0x107), o, o + imgui.vec2(10, 0), o + imgui.vec2(10,
				10), o + imgui.vec2(0, 10))
		})
		p.measure('quad_cfg', dl, fn [dl, o] () {
			dl.add_image_quad(imgui.texture_ref(0x10D), o, o + imgui.vec2(10, 0), o + imgui.vec2(10,
				10), o + imgui.vec2(0, 10),
				uv1: imgui.vec2(0.1, 0.2)
				uv2: imgui.vec2(0.3, 0.4)
				uv3: imgui.vec2(0.5, 0.6)
				uv4: imgui.vec2(0.7, 0.8)
				col: blue
			)
		})
		p.measure('rounded', dl, fn [dl, o] () {
			dl.add_image_rounded(imgui.texture_ref(0x108), o, o + imgui.vec2(40, 40), imgui.vec2(0.25,
				0), imgui.vec2(0.75, 1), red, 8)
		})
		p.measure('rounded_tl', dl, fn [dl, o] () {
			dl.add_image_rounded(imgui.texture_ref(0x109), o, o + imgui.vec2(40, 40), imgui.vec2(0,
				0), imgui.vec2(1, 1), white, 8,
				flags: .round_corners_top_left
			)
		})
		// push_texture makes raw primitives use the texture
		dl.push_texture(imgui.texture_ref(0x10B))
		dl.prim_reserve(6, 4)
		dl.prim_rect_uv(o, o + imgui.vec2(5, 5), imgui.vec2(0, 0), imgui.vec2(1, 1), white)
		dl.pop_texture()
		p.ptrs['after_pop'] = voidptr(dl.commands().last().TexRef._TexData)
	}
	h.frame(ui)
	ids := tex_ids()
	// image() and the button's image are one textured quad (6 indices) each
	assert ids[0x101] == 6
	assert ids[0x102] == 6
	assert ids[0x103] == 6
	assert ids[0x104] == 6
	assert ids[0x105] == 6 && ids[0x106] == 6 && ids[0x107] == 6
	assert ids[0x108] > 6 && ids[0x109] > 6
	assert ids[0x10A] == 6
	assert ids[0x10B] == 6
	// after pop_texture the list draws with the font atlas again
	assert p.ptr('after_pop') == voidptr(imgui.io().Fonts.TexData)
	assert h.item('image').size() == imgui.vec2(32, 16)
	assert h.item('with_bg').size() == imgui.vec2(20, 20)
	pad := imgui.Vec2.from_c(imgui.style().FramePadding)
	assert h.item('button').size() == imgui.vec2(24 + 2 * pad.x, 24 + 2 * pad.y)

	// The image is the last quad drawn; its corners carry uv0 (top-left) and uv1
	// (bottom-right) and the tint. image(): defaults (0, 0)..(1, 1), untinted.
	img := p.g('image').verts
	assert img.len == 4
	min := h.item('image').min
	assert at(img, min) == Vtx{min, imgui.vec2(0, 0), white}
	assert at(img, min + imgui.vec2(32, 16)) == Vtx{min + imgui.vec2(32, 16), imgui.vec2(1, 1), white}
	assert at(img, min + imgui.vec2(32, 0)).uv == imgui.vec2(1, 0)
	img_uv := p.g('image_uv').verts
	img_uv_lo, img_uv_hi := bbox(img_uv)
	assert at(img_uv, img_uv_lo).uv == imgui.vec2(0.5, 0.25)
	assert at(img_uv, img_uv_hi).uv == imgui.vec2(0.75, 1)
	// image_with_bg: the background rectangle (bg_col) under the image (tint_col)
	bg := p.g('with_bg').verts
	assert bg.len == 8
	bg_min := h.item('with_bg').min
	bg_max := h.item('with_bg').max
	assert bg[..4].all(it.col == blue)
	assert at(bg[..4], bg_min).pos == bg_min && at(bg[..4], bg_max).pos == bg_max
	assert bg[4..].all(it.col == red)
	assert at(bg[4..], bg_min).uv == imgui.vec2(0.25, 0)
	assert at(bg[4..], bg_max).uv == imgui.vec2(1, 1)
	// defaults: no background (transparent), white tint, uv (0, 0)..(1, 1)
	bgd := p.g('with_bg_default').verts
	assert bgd.len == 4 && bgd.all(it.col == white)
	bgd_lo, bgd_hi := bbox(bgd)
	assert at(bgd, bgd_lo).uv == imgui.vec2(0, 0) && at(bgd, bgd_hi).uv == imgui.vec2(1, 1)
	// image_button: the frame, then (bg_col.w > 0) the background, then the image,
	// inside the frame padding
	btn := p.g('button').verts
	btn_img := btn[btn.len - 4..]
	b_lo, b_hi := bbox(btn_img)
	assert b_lo == h.item('button').min + pad && b_hi == h.item('button').max - pad
	assert btn_img.all(it.col == white)
	assert at(btn_img, b_lo).uv == imgui.vec2(0, 0) && at(btn_img, b_hi).uv == imgui.vec2(1, 1)
	// no background by default: only the frame is under the image
	assert btn.len == 8 && !btn[..4].any(it.col == 0)
	btn2 := p.g('button2').verts
	btn2_img := btn2[btn2.len - 4..]
	b2_lo, b2_hi := bbox(btn2_img)
	assert btn2_img.all(it.col == blue)
	assert at(btn2_img, b2_lo).uv == imgui.vec2(0.25, 0.25)
	assert at(btn2_img, b2_hi).uv == imgui.vec2(0.5, 0.5)
	under := btn2[..btn2.len - 4]
	assert at(under.filter(it.col == green), b2_lo).pos == b2_lo
	assert at(under.filter(it.col == green), b2_hi).pos == b2_hi
	// add_image: uv_min at p_min, uv_max at p_max, tinted with col
	o := imgui.vec2(300, 300)
	o10 := o + imgui.vec2(10, 10)
	ai := p.g('add_image').verts
	assert at(ai, o) == Vtx{o, imgui.vec2(0, 0), white}
	assert at(ai, o10) == Vtx{o10, imgui.vec2(1, 1), white}
	aic := p.g('add_image_cfg').verts
	assert at(aic, o) == Vtx{o, imgui.vec2(0, 1), red}
	assert at(aic, o10) == Vtx{o10, imgui.vec2(1, 0), red}
	// add_image_quad: uv1..uv4 at p1..p4; defaults are the texture's corners clockwise
	corners := [o, o + imgui.vec2(10, 0), o10, o + imgui.vec2(0, 10)]
	quad := p.g('quad').verts
	for i, uv in [imgui.vec2(0, 0), imgui.vec2(1, 0), imgui.vec2(1, 1), imgui.vec2(0, 1)] {
		assert at(quad, corners[i]) == Vtx{corners[i], uv, white}
	}
	quad_cfg := p.g('quad_cfg').verts
	for i, uv in [imgui.vec2(0.1, 0.2), imgui.vec2(0.3, 0.4), imgui.vec2(0.5, 0.6),
		imgui.vec2(0.7, 0.8)] {
		assert at(quad_cfg, corners[i]) == Vtx{corners[i], uv, blue}
	}
	// add_image_rounded: uv_min..uv_max spread over p_min..p_max (clamped at the
	// anti-aliasing fringe), tinted with col; flags choose the rounded corners
	rounded := p.g('rounded').verts
	assert rgb(rounded, red)
	r_lo, r_hi := bbox(rounded)
	assert near(r_lo, o, 1) && near(r_hi, o + imgui.vec2(40, 40), 1)
	for v in rounded {
		if v.pos.x <= r_lo.x {
			assert v.uv.x == 0.25
		}
		if v.pos.x >= r_hi.x {
			assert v.uv.x == 0.75
		}
		if v.pos.y <= r_lo.y {
			assert v.uv.y == 0
		}
		if v.pos.y >= r_hi.y {
			assert v.uv.y == 1
		}
		inner := (v.pos.x - o.x) / 40
		if inner > 0 && inner < 1 {
			assert math.abs(v.uv.x - (0.25 + 0.5 * inner)) < 0.001
		}
	}
	assert p.g('rounded_tl').vtx < p.g('rounded').vtx
	assert rgb(p.g('rounded_tl').verts, white)
	h.click_item('button', ui)
	assert p.clicked == 1
}

fn test_texture_refs() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	h.frame(fn (mut h testing.Harness) {})
	r := imgui.texture_ref(42)
	assert r.tex_id() == 42
	assert r.tex_data == unsafe { nil }
	c := r.c()
	assert c._TexID == 42 && c._TexData == unsafe { nil }
	assert imgui.TextureRef.from_c(c) == r
	// the font atlas texture: a reference to its ImTextureData
	atlas := imgui.io().Fonts.TexData
	ar := atlas.tex_ref()
	assert ar.tex_data == atlas && ar.id == 0
	assert ar.tex_id() == atlas.tex_id()
	assert imgui.TextureRef.from_c(imgui.io().Fonts.TexRef).tex_data == atlas
	// host textures are TextureRefs to their OpenGL name
	t := imgui.Texture{
		id:     7
		width:  3
		height: 2
	}
	assert t.ref() == imgui.texture_ref(7)
	assert t.size() == imgui.vec2(3, 2)
}

fn test_texture_data() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	td := C.ImTextureData_ImTextureData()
	defer {
		C.ImTextureData_destroy(td)
	}
	assert td.Status == .destroyed
	td.create(.rgba32, 4, 3)
	assert td.Width == 4 && td.Height == 3 && td.BytesPerPixel == 4
	assert td.size_in_bytes() == 48
	assert td.pitch() == 16
	px := td.pixels()
	assert px != unsafe { nil }
	assert td.pixels_at(1, 2) == unsafe { voidptr(&u8(px) + 36) }
	unsafe {
		mut b := &u8(td.pixels_at(3, 2))
		b[0] = 0xAB
	}
	assert unsafe { (&u8(px))[47 - 3] } == 0xAB
	td.set_tex_id(77)
	assert td.tex_id() == 77
	assert td.TexID == 77
	assert td.tex_ref().tex_data == td
	assert td.tex_ref().tex_id() == 77
	td.set_status(.ok)
	assert td.Status == .ok
	// a backend destroying a texture that still has pixels makes Dear ImGui recreate it
	td.set_status(.destroyed)
	assert td.Status == .want_create
	td.destroy_pixels()
	assert td.Pixels == unsafe { nil }
	td.set_status(.destroyed)
	assert td.Status == .destroyed
	alpha := C.ImTextureData_ImTextureData()
	alpha.create(.alpha8, 5, 2)
	assert alpha.pitch() == 5 && alpha.size_in_bytes() == 10
	C.ImTextureData_destroy(alpha)
}

fn test_raw_primitives() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Probe{}
	h.frame(fn [mut p] (mut h testing.Harness) {
		dl := imgui.window_draw_list()
		uv := imgui.font_tex_uv_white_pixel()
		p.vecs['uv'] = uv
		p.vecs['shared_uv'] = imgui.Vec2.from_c(imgui.draw_list_shared_data().TexUvWhitePixel)
		o := imgui.vec2(50, 400)
		p.measure('rect', dl, fn [dl, o] () {
			dl.prim_reserve(6, 4)
			dl.prim_rect(o, o + imgui.vec2(10, 10), red)
		})
		p.measure('rect_uv', dl, fn [dl, o] () {
			dl.prim_reserve(6, 4)
			dl.prim_rect_uv(o, o + imgui.vec2(10, 10), imgui.vec2(0.1, 0.2), imgui.vec2(0.3,
				0.4), red)
		})
		p.measure('quad_uv', dl, fn [dl, o] () {
			dl.prim_reserve(6, 4)
			dl.prim_quad_uv(o, o + imgui.vec2(10, 0), o + imgui.vec2(10, 10), o + imgui.vec2(0,
				10), imgui.vec2(0.1, 0.2), imgui.vec2(0.3, 0.4), imgui.vec2(0.5, 0.6),
				imgui.vec2(0.7, 0.8), blue)
		})
		p.measure('vtx', dl, fn [dl, o, uv] () {
			dl.prim_reserve(3, 3)
			dl.prim_vtx(o, uv, red)
			dl.prim_vtx(o + imgui.vec2(10, 0), uv, red)
			dl.prim_vtx(o + imgui.vec2(10, 10), uv, red)
		})
		p.measure('write', dl, fn [dl, o, uv] () {
			dl.prim_reserve(3, 3)
			base := u16(dl._VtxCurrentIdx)
			dl.prim_write_vtx(o, uv, blue)
			dl.prim_write_vtx(o + imgui.vec2(10, 0), uv, blue)
			dl.prim_write_vtx(o + imgui.vec2(10, 10), uv, blue)
			dl.prim_write_idx(base)
			dl.prim_write_idx(base + 1)
			dl.prim_write_idx(base + 2)
		})
		p.measure('unreserve', dl, fn [dl] () {
			dl.prim_reserve(6, 4)
			dl.prim_unreserve(6, 4)
		})
		n := int(dl.VtxBuffer.Size)
		p.ints['last_col'] = int(unsafe { dl.VtxBuffer.Data[n - 1].col })
		p.ints['last_idx'] = int(unsafe { dl.IdxBuffer.Data[dl.IdxBuffer.Size - 1] })
		p.ints['vtx_current'] = int(dl._VtxCurrentIdx)
	})
	assert p.vecs['uv'] == p.vecs['shared_uv']
	assert p.vecs['uv'].x > 0 && p.vecs['uv'].x < 1
	for name in ['rect', 'rect_uv', 'quad_uv'] {
		assert p.g(name).vtx == 4 && p.g(name).idx == 6, name
	}
	assert p.g('vtx').vtx == 3 && p.g('vtx').idx == 3
	assert p.g('write').vtx == 3 && p.g('write').idx == 3
	assert p.g('unreserve').vtx == 0 && p.g('unreserve').idx == 0
	assert u32(p.ints['last_col']) == blue
	assert p.ints['last_idx'] == p.ints['vtx_current'] - 1
	// positions, texture coordinates and colours of the written vertices
	o := imgui.vec2(50, 400)
	o10 := o + imgui.vec2(10, 10)
	uv := p.vecs['uv']
	// prim_rect: a, (b.x, a.y), b, (a.x, b.y) with the white pixel
	assert p.g('rect').verts == [Vtx{o, uv, red}, Vtx{o + imgui.vec2(10, 0), uv, red},
		Vtx{o10, uv, red}, Vtx{o + imgui.vec2(0, 10), uv, red}]
	// prim_rect_uv: uv_a at a, uv_b at b, mixed at the other corners
	assert p.g('rect_uv').verts == [Vtx{o, imgui.vec2(0.1, 0.2), red},
		Vtx{o + imgui.vec2(10, 0), imgui.vec2(0.3, 0.2), red}, Vtx{o10, imgui.vec2(0.3, 0.4), red},
		Vtx{o + imgui.vec2(0, 10), imgui.vec2(0.1, 0.4), red}]
	// prim_quad_uv: uv_a..uv_d at a..d
	assert p.g('quad_uv').verts == [Vtx{o, imgui.vec2(0.1, 0.2), blue},
		Vtx{o + imgui.vec2(10, 0), imgui.vec2(0.3, 0.4), blue}, Vtx{o10, imgui.vec2(0.5, 0.6), blue},
		Vtx{o + imgui.vec2(0, 10), imgui.vec2(0.7, 0.8), blue}]
	assert p.g('vtx').verts == [Vtx{o, uv, red}, Vtx{o + imgui.vec2(10, 0), uv, red},
		Vtx{o10, uv, red}]
	assert p.g('write').verts == [Vtx{o, uv, blue}, Vtx{o + imgui.vec2(10, 0), uv, blue},
		Vtx{o10, uv, blue}]
}

// The colour of the vertex that index `i` of the list refers to.
fn idx_color(dl &C.ImDrawList, i int) u32 {
	unsafe {
		return dl.VtxBuffer.Data[dl.IdxBuffer.Data[i]].col
	}
}

fn test_channels_and_splitter_reorder_drawing() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Probe{}
	h.frame(fn [mut p] (mut h testing.Harness) {
		dl := imgui.window_draw_list()
		o := imgui.vec2(10, 10)
		q := imgui.vec2(20, 20)
		// draw red into channel 1 first, blue into channel 0: blue comes first
		start := int(dl.IdxBuffer.Size)
		dl.channels_split(2)
		dl.channels_set_current(1)
		dl.add_rect_filled(o, q, red)
		dl.channels_set_current(0)
		dl.add_rect_filled(o, q, blue)
		dl.channels_merge()
		p.ints['first'] = int(idx_color(dl, start))
		p.ints['second'] = int(idx_color(dl, start + 6))
		// the same with a splitter (on its own, after the list's channels were merged)
		mut sp := imgui.DrawListSplitter.new()
		assert sp.raw() != unsafe { nil }
		start2 := int(dl.IdxBuffer.Size)
		sp.split(dl, 3)
		p.ints['count'] = int(sp.raw()._Count)
		sp.set_current_channel(dl, 2)
		dl.add_rect_filled(o, q, red)
		sp.set_current_channel(dl, 1)
		dl.add_rect_filled(o, q, white)
		sp.set_current_channel(dl, 0)
		dl.add_rect_filled(o, q, blue)
		sp.merge(dl)
		p.ints['s0'] = int(idx_color(dl, start2))
		p.ints['s1'] = int(idx_color(dl, start2 + 6))
		p.ints['s2'] = int(idx_color(dl, start2 + 12))
		p.ints['merged_count'] = int(sp.raw()._Count)
		// splitters nest: one splits channel 1 of the list's own channels into three,
		// so all of it is drawn after channel 0
		start3 := int(dl.IdxBuffer.Size)
		dl.channels_split(2)
		dl.channels_set_current(1)
		sp.split(dl, 3)
		sp.set_current_channel(dl, 2)
		dl.add_rect_filled(o, q, red)
		sp.set_current_channel(dl, 1)
		dl.add_rect_filled(o, q, white)
		sp.set_current_channel(dl, 0)
		dl.add_rect_filled(o, q, blue)
		sp.merge(dl)
		dl.channels_set_current(0)
		dl.add_rect_filled(o, q, green)
		dl.channels_merge()
		p.ints['n0'] = int(idx_color(dl, start3))
		p.ints['n1'] = int(idx_color(dl, start3 + 6))
		p.ints['n2'] = int(idx_color(dl, start3 + 12))
		p.ints['n3'] = int(idx_color(dl, start3 + 18))
		p.ints['n_len'] = int(dl.IdxBuffer.Size) - start3
		// and a splitter can split again after a merge
		sp.split(dl, 2)
		sp.merge(dl)
		sp.clear()
		p.ints['cleared_count'] = int(sp.raw()._Count)
		p.ints['channels_cap'] = int(sp.raw()._Channels.Size)
		sp.clear_free_memory()
		p.ints['freed_cap'] = int(sp.raw()._Channels.Size)
		sp.free()
		sp.free()
	})
	assert u32(p.ints['first']) == blue
	assert u32(p.ints['second']) == red
	assert p.ints['count'] == 3
	assert u32(p.ints['s0']) == blue
	assert u32(p.ints['s1']) == white
	assert u32(p.ints['s2']) == red
	assert p.ints['merged_count'] == 1
	assert u32(p.ints['n0']) == green
	assert u32(p.ints['n1']) == blue
	assert u32(p.ints['n2']) == white
	assert u32(p.ints['n3']) == red
	assert p.ints['n_len'] == 24
	assert p.ints['cleared_count'] == 1
	assert p.ints['channels_cap'] >= 3
	assert p.ints['freed_cap'] == 0
}

struct CallbackLog {
mut:
	calls int
}

fn count_call(_ &C.ImDrawList, cmd &C.ImDrawCmd) {
	mut log := unsafe { &CallbackLog(cmd.UserCallbackData) }
	log.calls++
}

fn test_callbacks_and_commands() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Probe{}
	mut log := &CallbackLog{}
	h.frame(fn [mut p, mut log] (mut h testing.Harness) {
		dl := imgui.window_draw_list()
		dl.add_rect_filled(imgui.vec2(0, 0), imgui.vec2(5, 5), red)
		n0 := dl.commands().len
		dl.add_callback(count_call, userdata: voidptr(log))
		cmds := dl.commands()
		cb_cmd := cmds[cmds.len - 2]
		p.ints['added'] = cmds.len - n0
		p.ptrs['callback'] = cb_cmd.UserCallback
		p.ptrs['data'] = cb_cmd.UserCallbackData
		p.ints['data_size'] = cb_cmd.UserCallbackDataSize
		// what a renderer does with the command
		f := unsafe { imgui.DrawCallback(cb_cmd.UserCallback) }
		f(dl, cb_cmd)
		// userdata_size > 0 copies the bytes into the draw list; render() points
		// UserCallbackData at the copy
		mut bytes := [u8(1), 2, 3, 4]
		dl.add_callback(count_call, userdata: bytes.data, userdata_size: 4)
		bytes[3] = 9
		p.ptrs['list'] = dl
		n1 := dl.commands().len
		dl.add_draw_cmd()
		p.ints['draw_cmd'] = dl.commands().len - n1
		shared := imgui.draw_list_shared_data()
		lists_before := int(shared.DrawLists.Size)
		mut clone := dl.clone_output()
		cl := clone.raw()
		p.bools['clone_same'] = cl.VtxBuffer.Size == dl.VtxBuffer.Size
			&& cl.CmdBuffer.Size == dl.CmdBuffer.Size && cl.IdxBuffer.Size == dl.IdxBuffer.Size
		p.bools['clone_other'] = voidptr(cl) != voidptr(dl)
			&& voidptr(cl.VtxBuffer.Data) != voidptr(dl.VtxBuffer.Data)
		// the copied output: the same vertices, indices and commands
		p.bools['clone_vtx'] = vertices(cl, 0) == vertices(dl, 0)
		p.bools['clone_idx'] = unsafe {
			vmemcmp(cl.IdxBuffer.Data, dl.IdxBuffer.Data, int(dl.IdxBuffer.Size) * 2) == 0
		}
		p.bools['clone_cmds'] = cl.commands().map(it.ElemCount) == dl.commands().map(it.ElemCount)
		// it uses the source's shared data, so it can be drawn into after a reset
		p.ptrs['clone_data'] = cl._Data
		p.ints['lists_with_clone'] = int(shared.DrawLists.Size) - lists_before
		clone.reset_for_new_frame()
		p.ints['reset_vtx'] = int(cl.VtxBuffer.Size)
		cl.push_clip_rect_full_screen()
		cl.push_texture(imgui.io().Fonts.TexData.tex_ref())
		cl.add_rect_filled(imgui.vec2(1, 1), imgui.vec2(9, 9), green)
		cl.add_circle(imgui.vec2(20, 20), 5, green)
		cl.add_text(imgui.vec2(30, 30), green, 'ab')
		p.growth['clone_drawn'] = Growth{'clone_drawn', int(cl.VtxBuffer.Size), int(cl.IdxBuffer.Size), vertices(cl,
			0)}
		clone.free()
		p.ints['lists_after_free'] = int(shared.DrawLists.Size) - lists_before
		clone.free()
	})
	// a callback command, then a fresh command for the following primitives
	assert p.ints['added'] == 2
	assert p.ptr('callback') == voidptr(count_call)
	assert p.ptr('data') == voidptr(log)
	assert p.ints['data_size'] == 0
	assert log.calls == 1
	dl := unsafe { &C.ImDrawList(p.ptr('list')) }
	copies := dl.commands().filter(it.UserCallbackDataSize == 4)
	assert copies.len == 1
	assert copies[0].UserCallback == voidptr(count_call)
	assert unsafe { (&u8(copies[0].UserCallbackData)).vbytes(4) } == [u8(1), 2, 3, 4]
	assert p.ints['draw_cmd'] == 1
	assert p.bools['clone_same'] && p.bools['clone_other']
	assert p.bools['clone_vtx'] && p.bools['clone_idx'] && p.bools['clone_cmds']
	assert p.ptr('clone_data') == voidptr(imgui.draw_list_shared_data())
	assert p.ints['lists_with_clone'] == 1
	assert p.ints['reset_vtx'] == 0
	drawn := p.g('clone_drawn')
	assert drawn.verts.len > 4 + 8 && rgb(drawn.verts, green)
	assert at(drawn.verts, imgui.vec2(1, 1)).col == green
	// free() detaches it from the shared data
	assert p.ints['lists_after_free'] == 0
}

fn test_background_and_foreground_lists() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Probe{}
	h.frame(fn [mut p] (mut h testing.Harness) {
		bg := imgui.background_draw_list()
		fg := imgui.foreground_draw_list()
		vp := C.igGetMainViewport()
		p.ptrs['bg'] = bg
		p.ptrs['fg'] = fg
		p.ptrs['window'] = imgui.window_draw_list()
		p.bools['bg_vp'] = imgui.background_draw_list(viewport: vp) == bg
		p.bools['fg_vp'] = imgui.foreground_draw_list(viewport: vp) == fg
		bg.add_rect_filled(imgui.vec2(0, 0), imgui.vec2(10, 10), red)
		fg.add_circle_filled(imgui.vec2(5, 5), 4, blue)
		// `viewport` chooses the viewport. The harness has one, so this passes a
		// stand-in: zeroed memory (larger than ImGuiViewportP, 360 bytes) with a
		// position and size. Dear ImGui creates its two lists on demand, clipped to
		// the viewport; they are not rendered (it is not in the context's viewports)
		// and are freed here.
		mut other := unsafe { &C.ImGuiViewport(vcalloc(1024)) }
		other.Pos = imgui.vec2(1000, 2000).c()
		other.Size = imgui.vec2(30, 40).c()
		obg := imgui.background_draw_list(viewport: other)
		ofg := imgui.foreground_draw_list(viewport: other)
		p.bools['other_lists'] = obg != bg && ofg != fg && obg != ofg
		p.vecs['other_bg_min'] = obg.clip_rect_min()
		p.vecs['other_bg_max'] = obg.clip_rect_max()
		p.vecs['other_fg_max'] = ofg.clip_rect_max()
		p.bools['other_again'] = imgui.background_draw_list(viewport: other) == obg
			&& imgui.foreground_draw_list(viewport: other) == ofg
		C.ImDrawList_destroy(obg)
		C.ImDrawList_destroy(ofg)
	})
	assert p.bools['other_lists'] && p.bools['other_again']
	assert p.vecs['other_bg_min'] == imgui.vec2(1000, 2000)
	assert p.vecs['other_bg_max'] == imgui.vec2(1030, 2040)
	assert p.vecs['other_fg_max'] == imgui.vec2(1030, 2040)
	assert p.bools['bg_vp'] && p.bools['fg_vp']
	assert p.ptr('bg') != p.ptr('fg') && p.ptr('bg') != p.ptr('window')
	lists := imgui.draw_data().draw_lists()
	assert lists.len == int(imgui.draw_data().CmdListsCount)
	assert voidptr(lists.first()) == p.ptr('bg')
	assert voidptr(lists.last()) == p.ptr('fg')
	assert voidptr(p.ptr('window')) in lists.map(voidptr(it))
}

fn test_draw_data_and_owned_draw_lists() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Probe{}
	h.frame(fn [mut p] (mut h testing.Harness) {
		imgui.text('some text')
		mut d := imgui.DrawList.new(imgui.draw_list_shared_data())
		p.ints['new_cmds'] = int(d.raw().CmdBuffer.Size)
		d.free()
	})
	dd := imgui.draw_data()
	assert p.ints['new_cmds'] == 1
	assert dd.Valid
	// scale_clip_rects
	lists0 := dd.draw_lists()
	cmds0 := lists0[0].commands()
	first := cmds0[0]
	clip := first.ClipRect
	dd.scale_clip_rects(imgui.vec2(2, 3))
	assert first.ClipRect.z == clip.z * 2 && first.ClipRect.w == clip.w * 3
	// de_index_all_buffers: one vertex per index, no index buffers
	idx_total := int(dd.TotalIdxCount)
	dd.de_index_all_buffers()
	assert int(dd.TotalVtxCount) == idx_total
	for dl in dd.draw_lists() {
		assert dl.IdxBuffer.Size == 0
	}
	// a draw list made by V code, added to the frame's draw data
	mut own := imgui.DrawList.new(imgui.draw_list_shared_data())
	defer {
		own.free()
	}
	l := own.raw()
	l.push_clip_rect_full_screen()
	l.push_texture(imgui.io().Fonts.TexData.tex_ref())
	l.add_rect_filled(imgui.vec2(1, 1), imgui.vec2(9, 9), red)
	l.add_draw_cmd()
	assert l.CmdBuffer.Size == 2
	lists := int(dd.CmdListsCount)
	vtx := int(dd.TotalVtxCount)
	dd.add_draw_list(l)
	// add_draw_list drops the trailing empty command
	assert l.CmdBuffer.Size == 1
	assert int(dd.CmdListsCount) == lists + 1
	assert int(dd.TotalVtxCount) == vtx + 4
	assert dd.draw_lists().last() == l
	dd.clear()
	assert !dd.Valid && dd.CmdListsCount == 0 && dd.draw_lists().len == 0
	// reuse: reset, draw, drop the unused command, free the memory
	own.reset_for_new_frame()
	assert l.VtxBuffer.Size == 0 && l.CmdBuffer.Size == 1
	own.pop_unused_draw_cmd()
	assert l.CmdBuffer.Size == 0
	own.reset_for_new_frame()
	l.push_clip_rect(imgui.vec2(0, 0), imgui.vec2(100, 100))
	l.add_rect_filled(imgui.vec2(1, 1), imgui.vec2(9, 9), red)
	assert l.VtxBuffer.Size == 4
	own.clear_free_memory()
	assert l.VtxBuffer.Size == 0 && l.VtxBuffer.Capacity == 0 && l.CmdBuffer.Capacity == 0
	own.free()
	own.free()
	assert own.raw() == unsafe { nil }
	// the next frame builds new draw data
	h.frame(fn (mut h testing.Harness) {
		imgui.text('again')
	})
	assert imgui.draw_data().Valid && imgui.draw_data().CmdListsCount > 0
}
