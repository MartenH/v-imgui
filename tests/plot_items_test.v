// The generic plot items of module imgui.plot (plot/items.v) for every element type:
// each item kind is drawn alone in a cell of a subplot grid, and the axes fitted to it
// show that the values reached ImPlot through the C function of that type. Every type
// must give the same limits as f64, and f64 the limits the data implies.
module main

import imgui
import imgui.plot
import imgui.testing

const kinds = ['line', 'line_xy', 'scatter', 'scatter_xy', 'bubbles', 'bubbles_xy', 'polygon',
	'stairs', 'stairs_xy', 'shaded', 'shaded_xy', 'shaded_between', 'bars', 'bars_xy', 'bar_groups',
	'error_bars', 'error_bars_neg_pos', 'stems', 'stems_xy', 'inf_lines', 'pie_chart',
	'pie_chart_formatter', 'heatmap', 'histogram', 'histogram_2d', 'digital']

struct ItemsProbe {
mut:
	limits     map[string]plot.Rect
	colors     map[string]imgui.Vec4
	hist_max   f64
	hist2d_max f64
	formatted  int
}

// pie_label is a Formatter: it labels a slice with its value as an integer.
fn pie_label(value f64, buff &char, size i32, user_data voidptr) i32 {
	mut p := unsafe { &ItemsProbe(user_data) }
	p.formatted++
	return plot.format_into(buff, size, 'v=${int(value)}')
}

// draw_items draws every item kind for element type T, one per subplot cell.
fn draw_items[T](mut p ItemsProbe) {
	values := [T(1), 2, 3, 4]
	xs := [T(2), 3, 4, 5]
	ys := [T(6), 7, 8, 9]
	ys2 := [T(10), 11, 12, 13]
	ones := [T(1), 1, 1, 1]
	grid := [T(1), 2, 3, 4, 5, 6]
	if !plot.begin_subplots('##items', 5, 6, imgui.vec2(1180, 880)) {
		return
	}
	for kind in kinds {
		if !plot.begin_plot('##${kind}', flags: .no_legend) {
			continue
		}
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
			'heatmap' {
				plot.plot_heatmap(kind, grid, 2, 3,
					bounds_min: plot.point(10, 20)
					bounds_max: plot.point(12,
						23)
				)
			}
			'histogram' {
				p.hist_max = plot.plot_histogram(kind, [T(1), 2, 2, 3, 3, 3], bins: 3)
			}
			'histogram_2d' {
				p.hist2d_max = plot.plot_histogram_2d(kind, [T(1), 2, 2, 3], [T(1), 2, 2, 3],
					x_bins: 2
					y_bins: 2
				)
			}
			'digital' {
				plot.plot_digital(kind, xs, [T(0), 1, 0, 1])
			}
			else {}
		}
		p.colors[kind] = plot.last_item_color()
		p.limits[kind] = plot.plot_limits()
		plot.end_plot()
	}
	plot.end_subplots()
}

fn run_items[T]() &ItemsProbe {
	mut h := testing.Harness.new(display_size: imgui.vec2(1200, 900))
	defer {
		h.free()
	}
	ctx := plot.create_context()
	defer {
		plot.destroy_context(ctx)
	}
	mut p := &ItemsProbe{}
	// The first frame fits the axes to the data; the second one reports the fit.
	h.run(2, fn [mut p] (mut h testing.Harness) {
		draw_items[T](mut p)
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
	'heatmap':             [10.0, 12, 20, 23]
	'histogram':           [1.0, 3, 0, 3]
	'histogram_2d':        [1.0, 3, 1, 3]
	'digital':             [0.0, 1, 0, 1] // digital data is not fitted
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
	assert p.hist2d_max == 3 // 2, 2 and 3 in the upper bin of both axes
	assert p.formatted == 8 // 4 slices, 2 frames
}

fn check_same_as_f64[T](reference &ItemsProbe) {
	p := run_items[T]()
	for kind in kinds {
		assert same_rect(p.limits[kind], reference.limits[kind]), '${typeof(T{}).name} ${kind}'
		assert p.colors[kind] == reference.colors[kind], '${typeof(T{}).name} ${kind}'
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
