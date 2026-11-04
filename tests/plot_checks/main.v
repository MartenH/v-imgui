// A program for tests/plot_checks_test.v: it draws the plot item named by its argument,
// whose arguments imgui.plot must reject with a panic (a test cannot catch a panic), or
// accept (the `*_ok` cases).
module main

import imgui
import imgui.plot
import imgui.testing
import os

fn draw(kind string) {
	match kind {
		// 2 items x 4 groups with a stride of 1 byte: enough for the stacked layout (9
		// bytes of 16), but without .stacked item 1 starts at values[4]
		'bar_groups_stride' {
			big := [1.0, 2, 0, 0, 1000, 1000, 1000, 1000]
			values := big[..2]
			plot.plot_bar_groups(['a', 'b'], values, 4, stride: 1)
		}
		'bar_groups_stacked_ok' {
			big := [1.0, 2, 0, 0, 1000, 1000, 1000, 1000]
			values := big[..2]
			plot.plot_bar_groups(['a', 'b'], values, 4, stride: 1, flags: .stacked)
		}
		'bar_groups_ok' {
			plot.plot_bar_groups(['a', 'b'], [1.0, 2, 3, 4], 2)
		}
		'bar_groups_short' {
			plot.plot_bar_groups(['a', 'b'], [1.0, 2, 3], 2)
		}
		'per_point_short' {
			plot.plot_line('l', [1.0, 2, 3], line_colors: [u32(0xff0000ff), 0xff00ff00])
		}
		'negative_stride' {
			plot.plot_line('l', [1.0, 2, 3], stride: -2)
		}
		else {
			panic('unknown case ${kind}')
		}
	}
}

// subplots begins and ends a grid of subplots (outside begin_plot).
fn subplots(kind string) {
	mut one := [f32(1)]
	mut two := [f32(1), 2]
	mut none_ := []f32{}
	began := match kind {
		'subplots_ok' {
			plot.begin_subplots_ratios('g', 2, 2, imgui.vec2(300, 200), mut two, mut none_)
		}
		'subplots_short_rows' {
			plot.begin_subplots_ratios('g', 2, 2, imgui.vec2(300, 200), mut one, mut two)
		}
		'subplots_short_cols' {
			plot.begin_subplots_ratios('g', 2, 2, imgui.vec2(300, 200), mut none_, mut one)
		}
		'subplots_no_rows' {
			plot.begin_subplots('g', 0, 2, imgui.vec2(300, 200))
		}
		else {
			panic('unknown case ${kind}')
		}
	}
	if began {
		plot.end_subplots()
	}
}

fn main() {
	kind := os.args[1]
	mut h := testing.Harness.new(display_size: imgui.vec2(400, 300))
	ctx := plot.create_context()
	h.frame(fn [kind] (mut h testing.Harness) {
		if kind.starts_with('subplots_') {
			subplots(kind)
			return
		}
		if plot.begin_plot('p') {
			draw(kind)
			plot.end_plot()
		}
	})
	plot.destroy_context(ctx: ctx)
	h.free()
	println('ok ${kind}')
}
