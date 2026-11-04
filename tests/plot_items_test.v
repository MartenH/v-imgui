// The generic plot items of module imgui.plot (plot/items.v) for every element type:
// each item kind is drawn alone in a cell of a subplot grid, and the axes fitted to it
// and the vertices it drew show that the values reached ImPlot through the C function
// of that type. Every type must give the same limits and vertices as f64, and f64 the
// limits (and for some kinds the shapes) the data implies.
module main

import imgui
import imgui.plot
import imgui.testing
import math

const kinds = ['line', 'line_xy', 'scatter', 'scatter_xy', 'bubbles', 'bubbles_xy', 'polygon',
	'stairs', 'stairs_xy', 'shaded', 'shaded_xy', 'shaded_between', 'bars', 'bars_xy', 'bar_groups',
	'error_bars', 'error_bars_neg_pos', 'stems', 'stems_xy', 'inf_lines', 'pie_chart',
	'pie_chart_formatter', 'pie_chart_no_labels', 'heatmap', 'histogram', 'histogram_stride',
	'histogram_2d', 'digital']

struct ItemsProbe {
mut:
	limits     map[string]plot.Rect
	colors     map[string]imgui.Vec4
	verts      map[string][]Vert
	hist_max   f64
	hist2d_max f64
	formatted  int
}

// Vert is a vertex an item drew: its position in pixels and its colour.
struct Vert {
	x   f32
	y   f32
	col u32
}

// vertices returns the vertices added to `dl` since it had `start` of them.
fn vertices(dl &C.ImDrawList, start int) []Vert {
	mut out := []Vert{}
	for i in start .. int(dl.VtxBuffer.Size) {
		v := unsafe { dl.VtxBuffer.Data[i] }
		out << Vert{v.pos.x, v.pos.y, v.col}
	}
	return out
}

// pie_label is a Formatter: it labels a slice with its value as an integer.
fn pie_label(value f64, buff &char, size i32, user_data voidptr) i32 {
	mut p := unsafe { &ItemsProbe(user_data) }
	p.formatted++
	return plot.format_into(buff, size, 'v=${int(value)}')
}

// data returns `base` as element type T, with its first element replaced by `skew`
// unless that is 0.
fn data[T](base []f64, skew f64) []T {
	mut out := []T{cap: base.len}
	for v in base {
		out << T(v)
	}
	if skew != 0 {
		out[0] = T(skew)
	}
	return out
}

// draw_items draws every item kind for element type T, one per subplot cell. With a
// `skew`, the first element of every array is that number instead.
fn draw_items[T](mut p ItemsProbe, skew f64) {
	values := data[T]([1.0, 2, 3, 4], skew)
	xs := data[T]([2.0, 3, 4, 5], skew)
	ys := data[T]([6.0, 7, 8, 9], skew)
	ys2 := data[T]([10.0, 11, 12, 13], skew)
	ones := data[T]([1.0, 1, 1, 1], skew)
	grid := data[T]([1.0, 2, 3, 4, 5, 6], skew)
	if !plot.begin_subplots('##items', 5, 6, imgui.vec2(1180, 880)) {
		return
	}
	for kind in kinds {
		if !plot.begin_plot('##${kind}', flags: .no_legend) {
			continue
		}
		if kind == 'digital' {
			// digital data is not fitted: show it
			plot.setup_axes_limits(0, 6, 0, 1, cond: .always)
		}
		// set up (and draw the frame) now, so that the draw list grows by the item only
		plot.setup_finish()
		dl := plot.plot_draw_list()
		start := int(dl.VtxBuffer.Size)
		match kind {
			'line' {
				plot.plot_line(kind, values, xscale: 2, xstart: 10)
			}
			'line_xy' {
				plot.plot_line_xy(kind, xs, ys)
			}
			'scatter' {
				plot.plot_scatter(kind, values, xscale: 2, xstart: 10)
			}
			'scatter_xy' {
				plot.plot_scatter_xy(kind, xs, ys)
			}
			'bubbles' {
				plot.plot_bubbles(kind, values, ones, xscale: 2, xstart: 10)
			}
			'bubbles_xy' {
				plot.plot_bubbles_xy(kind, xs, ys, ones)
			}
			'polygon' {
				plot.plot_polygon(kind, xs, ys)
			}
			'stairs' {
				plot.plot_stairs(kind, values, xscale: 2, xstart: 10)
			}
			'stairs_xy' {
				plot.plot_stairs_xy(kind, xs, ys)
			}
			'shaded' {
				plot.plot_shaded(kind, values, yref: -1, xscale: 2, xstart: 10)
			}
			'shaded_xy' {
				plot.plot_shaded_xy(kind, xs, ys, yref: 1)
			}
			'shaded_between' {
				plot.plot_shaded_between(kind, xs, ys, ys2)
			}
			'bars' {
				plot.plot_bars(kind, values, bar_size: 0.5, shift: 10)
			}
			'bars_xy' {
				plot.plot_bars_xy(kind, xs, ys, 0.5)
			}
			'bar_groups' {
				plot.plot_bar_groups(['a', 'b'], grid, 3, group_size: 0.5, shift: 10)
			}
			'error_bars' {
				plot.plot_error_bars(kind, xs, ys, ones)
			}
			'error_bars_neg_pos' {
				plot.plot_error_bars_neg_pos(kind, xs, ys, ones, values)
			}
			'stems' {
				plot.plot_stems(kind, values, ref: -1, scale: 2, start: 10)
			}
			'stems_xy' {
				plot.plot_stems_xy(kind, xs, ys, ref: 1)
			}
			'inf_lines' {
				plot.plot_inf_lines(kind, xs)
			}
			'pie_chart' {
				plot.plot_pie_chart(['a', 'b', 'c', 'd'], values, 10, 20, 2)
			}
			'pie_chart_formatter' {
				plot.plot_pie_chart_formatter(['a', 'b', 'c', 'd'], values, 10, 20, 2, pie_label,
					fmt_data: voidptr(p)
				)
			}
			'pie_chart_no_labels' {
				plot.plot_pie_chart(['a', 'b', 'c', 'd'], values, 10, 20, 2, label_fmt: '')
			}
			'heatmap' {
				plot.plot_heatmap(kind, grid, 2, 3,
					bounds_min: plot.point(10, 20)
					bounds_max: plot.point(12,
						23)
				)
			}
			'histogram' {
				p.hist_max = plot.plot_histogram(kind, data[T]([1.0, 2, 2, 3, 3, 3], skew), bins: 3)
			}
			'histogram_stride' {
				// every second value (1, 2, 2, 3, 3, 3; the 100s are skipped), starting at
				// the second of them; bars half as wide as the bins
				plot.plot_histogram(kind, data[T]([1.0, 100, 2, 100, 2, 100, 3, 100, 3, 100, 3,
					100], skew),
					bins:      3
					bar_scale: 0.5
					stride:    2 * int(sizeof(T))
					offset:    1
				)
			}
			'histogram_2d' {
				p.hist2d_max = plot.plot_histogram_2d(kind, data[T]([1.0, 2, 2, 3], skew), data[T]([
					10.0,
					20,
					20,
					40,
				], skew),
					x_bins: 2
					y_bins: 2
				)
			}
			'digital' {
				plot.plot_digital(kind, xs, data[T]([0.0, 1, 0, 1], skew))
			}
			else {}
		}
		p.verts[kind] = vertices(dl, start)
		p.colors[kind] = plot.last_item_color()
		p.limits[kind] = plot.plot_limits()
		plot.end_plot()
	}
	plot.end_subplots()
}

fn run_items[T]() &ItemsProbe {
	return run_skewed_items[T](0)
}

// run_skewed_items is run_items with `skew` as the first element of every array.
fn run_skewed_items[T](skew f64) &ItemsProbe {
	mut h := testing.Harness.new(display_size: imgui.vec2(1200, 900))
	defer {
		h.free()
	}
	ctx := plot.create_context()
	defer {
		plot.destroy_context(ctx: ctx)
	}
	mut p := &ItemsProbe{}
	// The first frame fits the axes to the data; the second one reports the fit.
	h.run(2, fn [mut p, skew] (mut h testing.Harness) {
		draw_items[T](mut p, skew)
	})
	return p
}

fn near(a f64, b f64) bool {
	return a - b < 1e-6 && b - a < 1e-6
}

fn same_rect(a plot.Rect, b plot.Rect) bool {
	return near(a.x.min, b.x.min) && near(a.x.max, b.x.max) && near(a.y.min, b.y.min)
		&& near(a.y.max, b.y.max)
}

// expected are the fitted limits (x.min, x.max, y.min, y.max) of each item kind.
const expected = {
	'line':                [10.0, 16, 1, 4]
	'line_xy':             [2.0, 5, 6, 9]
	'scatter':             [10.0, 16, 1, 4]
	'scatter_xy':          [2.0, 5, 6, 9]
	'bubbles':             [9.0, 17, 0, 5] // radius 1 around each point
	'bubbles_xy':          [1.0, 6, 5, 10]
	'polygon':             [2.0, 5, 6, 9]
	'stairs':              [10.0, 16, 1, 4]
	'stairs_xy':           [2.0, 5, 6, 9]
	'shaded':              [10.0, 16, -1, 4] // down to yref
	'shaded_xy':           [2.0, 5, 1, 9]
	'shaded_between':      [2.0, 5, 6, 13]
	'bars':                [9.75, 13.25, 0, 4] // bars of width 0.5 from y = 0
	'bars_xy':             [1.75, 5.25, 0, 9]
	'bar_groups':          [9.75, 12.25, 0, 6] // 3 groups of width 0.5
	'error_bars':          [2.0, 5, 5, 10]
	'error_bars_neg_pos':  [2.0, 5, 5, 13]
	'stems':               [10.0, 16, -1, 4]
	'stems_xy':            [2.0, 5, 1, 9]
	'inf_lines':           [2.0, 5, 0, 1] // vertical lines: y keeps its default range
	'pie_chart':           [8.0, 12, 18, 22]
	'pie_chart_formatter': [8.0, 12, 18, 22]
	'pie_chart_no_labels': [8.0, 12, 18, 22]
	'heatmap':             [10.0, 12, 20, 23]
	'histogram':           [1.0, 3, 0, 3]
	'histogram_stride':    [7.0 / 6, 17.0 / 6, 0, 3] // bars of half the bin width 2/3
	'histogram_2d':        [1.0, 3, 10, 40]
	'digital':             [0.0, 6, 0, 1] // digital data is not fitted: the limits set
}

// distinct is the number of different values in `a`, to half a pixel.
fn distinct(a []f32) int {
	mut seen := map[int]bool{}
	for v in a {
		seen[int(math.round(v * 2))] = true
	}
	return seen.len
}

fn test_items_f64_fit_their_data() {
	p := run_items[f64]()
	for kind in kinds {
		r := p.limits[kind]
		e := expected[kind]
		assert same_rect(r, plot.rect(e[0], e[1], e[2], e[3])), '${kind}: ${r.x.min}..${r.x.max} ${r.y.min}..${r.y.max}'
		// every item got a colour from the colormap
		assert p.colors[kind].w > 0, kind
	}
	assert p.hist_max == 3 // three 3s in the last of 3 bins
	assert p.hist2d_max == 2 // (2, 20) twice, in the upper x and lower y bin
	assert p.formatted == 8 // 4 slices, 2 frames
	// label_fmt '' draws the slices without the labels' glyphs
	assert p.verts['pie_chart_no_labels'].len > 0
	assert p.verts['pie_chart_no_labels'].len < p.verts['pie_chart'].len
	// the heatmap's 2 rows x 3 columns of cells come first, 4 vertices each: 4 distinct
	// x and 3 distinct y edges
	cells := p.verts['heatmap'][..24]
	assert distinct(cells.map(it.x)) == 4 && distinct(cells.map(it.y)) == 3
	// digital: a rectangle per run of equal values (0, 1, 0), 1 pixel (line_weight) plus
	// `size` (4) pixels per unit high
	digital := p.verts['digital']
	assert digital.len == 12, '${digital.len}'
	heights := [0, 4, 8].map(math.abs(digital[it].y - digital[it + 2].y))
	assert heights == [f32(1), 5, 1], '${heights}'
}

fn check_same_as_f64[T](reference &ItemsProbe) {
	p := run_items[T]()
	for kind in kinds {
		assert same_rect(p.limits[kind], reference.limits[kind]), '${typeof(T{}).name} ${kind}'
		assert p.colors[kind] == reference.colors[kind], '${typeof(T{}).name} ${kind}'
		assert p.verts[kind] == reference.verts[kind], '${typeof(T{}).name} ${kind}'
	}
	assert p.hist_max == reference.hist_max
	assert p.hist2d_max == reference.hist2d_max
	assert p.formatted == reference.formatted
}

fn test_items_of_every_type_match_f64() {
	reference := run_items[f64]()
	check_same_as_f64[f32](reference)
	check_same_as_f64[i8](reference)
	check_same_as_f64[u8](reference)
	check_same_as_f64[i16](reference)
	check_same_as_f64[u16](reference)
	check_same_as_f64[i32](reference)
	check_same_as_f64[u32](reference)
	check_same_as_f64[i64](reference)
	check_same_as_f64[u64](reference)
	check_same_as_f64[int](reference)
}

// The values above are small and positive: they read the same whether a branch of the
// dispatch in plot/items.v passes them to the instance of the right type or to the one
// of the same size with the other signedness. These are not: negative for the signed
// types, above the signed maximum for the unsigned ones (and beyond 32 bits for the
// 64-bit types), with `misread` the value the other instance would see.
struct Skew {
	value   f64
	misread f64
}

// check_skewed draws every item with `s.value` first in every array, as T and as f64,
// and checks that both give the same picture, and that a misread value would not.
fn check_skewed[T](s Skew) {
	name := typeof(T{}).name
	p := run_skewed_items[T](s.value)
	reference := run_skewed_items[f64](s.value)
	misread := run_skewed_items[f64](s.misread)
	mut told := 0 // kinds that tell the value from the misread one
	for kind in kinds {
		assert same_rect(p.limits[kind], reference.limits[kind]), '${name} ${kind}'
		assert p.colors[kind] == reference.colors[kind], '${name} ${kind}'
		assert p.verts[kind] == reference.verts[kind], '${name} ${kind}'
		if !same_rect(misread.limits[kind], reference.limits[kind])
			|| misread.verts[kind] != reference.verts[kind] {
			told++
		}
	}
	assert p.hist_max == reference.hist_max, name
	assert p.hist2d_max == reference.hist2d_max, name
	assert p.formatted == reference.formatted, name
	// every item function sees the value (the limits of the pie charts and of
	// inf_lines do not depend on it, but what they draw does)
	assert told == kinds.len, '${name}: ${told} of ${kinds.len}'
}

fn test_items_tell_signed_from_unsigned() {
	check_skewed[i8](Skew{-100, 156})
	check_skewed[u8](Skew{200, -56})
	check_skewed[i16](Skew{-30000, 35536})
	check_skewed[u16](Skew{40000, -25536})
	check_skewed[i32](Skew{-2_000_000_000, 2_294_967_296})
	check_skewed[u32](Skew{3_000_000_000, -1_294_967_296})
	check_skewed[i64](Skew{-f64(u64(1) << 40), f64(u64(0) - (u64(1) << 40))})
	check_skewed[u64](Skew{f64((u64(1) << 63) + (u64(1) << 40)), -f64((u64(1) << 63) - (u64(1) << 40))})
	// V's int is 64 bits: an instance for 32-bit ints would see the low 32 bits (0)
	check_skewed[int](Skew{-f64(u64(1) << 40), 0})
	check_skewed[f32](Skew{-100.5, 100.5})
}

@[heap]
struct BinsProbe {
mut:
	max map[string]f64
}

// test_histogram_default_bins: without `bins` the bin count is Sturges' (ceil(log2(n)) +
// 1: 8 bins for 100 values), not the square root or Rice rule (10 bins).
fn test_histogram_default_bins() {
	mut h := testing.Harness.new(display_size: imgui.vec2(800, 600))
	defer {
		h.free()
	}
	ctx := plot.create_context()
	defer {
		plot.destroy_context(ctx: ctx)
	}
	mut p := &BinsProbe{}
	values := []f64{len: 100, init: f64(index)}
	h.frame(fn [mut p, values] (mut h testing.Harness) {
		if plot.begin_plot('bins') {
			p.max['default'] = plot.plot_histogram('default', values)
			p.max['sturges'] = plot.plot_histogram('sturges', values, bins: int(plot.Bin.sturges))
			p.max['sqrt'] = plot.plot_histogram('sqrt', values, bins: int(plot.Bin.sqrt))
			p.max['rice'] = plot.plot_histogram('rice', values, bins: int(plot.Bin.rice))
			p.max['8'] = plot.plot_histogram('8', values, bins: 8)
			plot.end_plot()
		}
	})
	// 8 bins of 99/8: at most 13 values each; 10 bins: at most 10
	assert p.max['default'] == 13, '${p.max}'
	assert p.max['default'] == p.max['sturges'] && p.max['default'] == p.max['8']
	assert p.max['sqrt'] == 10 && p.max['rice'] == 10, '${p.max}'
}
