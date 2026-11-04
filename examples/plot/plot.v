// plot: ImPlot from V (module imgui.plot) - lines, scatter, shaded regions, bars with
// tick labels, a heatmap with its colour scale, a histogram, a pie chart, draggable
// tools with annotations, and ImPlot's own demo window.
//
//   v run examples/plot            (VIMGUI_MAX_FRAMES=N exits after N frames)
module main

import imgui
import imgui.plot
import math
import rand

struct State {
mut:
	t         f64
	samples   []f64
	heat      []f32
	show_demo bool
	// drag tools
	px f64 = 0.5
	py f64 = 0.5
	lx f64 = 0.25
}

fn new_state() &State {
	mut st := &State{}
	rand.seed([u32(1), 2])
	st.samples = []f64{len: 2000, init: rand.normal(mu: 0, sigma: 1) or { 0 }}
	st.heat = []f32{len: 8 * 8, init: f32(math.sin(f64(index % 8) / 2) * math.cos(f64(index / 8) / 2))}
	return st
}

fn (mut st State) lines() {
	if !plot.begin_plot('Lines and scatter', size: imgui.vec2(-1, 260)) {
		return
	}
	plot.setup_axes('time [s]', 'value')
	plot.setup_axes_limits(0, 10, -1.5, 1.5)
	xs := []f64{len: 200, init: f64(index) / 20}
	sin := xs.map(math.sin(it + st.t))
	cos := xs.map(math.cos(it * 1.5 + st.t))
	plot.plot_shaded_xy('sin (shaded)', xs, sin, yref: -1.5, fill_alpha: 0.25)
	plot.plot_line_xy('sin', xs, sin, line_weight: 2)
	// every 10th point: the stride is in bytes
	plot.plot_scatter_xy('cos', xs, cos, stride: 10 * int(sizeof(f64)), marker: .diamond)
	plot.plot_stairs('stairs', [f32(-1), -0.5, 0, 0.5, 1], xscale: 2, xstart: 0.5)
	plot.end_plot()
}

fn (mut st State) bars() {
	if !plot.begin_plot('Bars', size: imgui.vec2(380, 260)) {
		return
	}
	plot.setup_axes('', 'units')
	plot.setup_axis_ticks(.x1, [0.0, 1, 2, 3], labels: ['Q1', 'Q2', 'Q3', 'Q4'])
	plot.setup_axes_limits(-0.5, 3.5, 0, 50, cond: .always)
	plot.plot_bar_groups(['2025', '2026'], [i32(20), 25, 30, 35, 22, 28, 41, 44], 4,
		group_size: 0.7
	)
	plot.plot_inf_lines('target', [30.0],
		flags:      .horizontal
		line_color: imgui.rgba(255, 80, 80, 255)
	)
	plot.end_plot()
}

fn (mut st State) heatmap() {
	plot.push_colormap(.viridis)
	if plot.begin_plot('Heatmap', size: imgui.vec2(300, 260), flags: .no_legend | .no_mouse_text) {
		plot.setup_axes('', '',
			x_flags: plot.axis_flags_no_decorations
			y_flags: plot.axis_flags_no_decorations
		)
		plot.plot_heatmap('heat', st.heat, 8, 8, scale_min: -1, scale_max: 1, label_fmt: '')
		plot.end_plot()
	}
	imgui.same_line()
	plot.colormap_scale('##scale', -1, 1, size: imgui.vec2(60, 260))
	plot.pop_colormap()
}

fn (mut st State) histogram() {
	if !plot.begin_plot('Histogram', size: imgui.vec2(380, 260)) {
		return
	}
	plot.setup_axes('x', 'density', x_flags: .auto_fit, y_flags: .auto_fit)
	plot.plot_histogram('N(0, 1)', st.samples, bins: 40, flags: .density, fill_alpha: 0.6)
	plot.end_plot()
}

fn (mut st State) pie() {
	if !plot.begin_plot('Pie', size: imgui.vec2(300, 260), flags: .equal | .no_mouse_text) {
		return
	}
	plot.setup_axes('', '',
		x_flags: plot.axis_flags_no_decorations
		y_flags: plot.axis_flags_no_decorations
	)
	plot.setup_axes_limits(0, 1, 0, 1, cond: .always)
	plot.plot_pie_chart(['V', 'C', 'C++', 'other'], [0.45, 0.25, 0.2, 0.1], 0.5, 0.5, 0.4,
		label_fmt: '%.2f'
		flags:     .normalize
	)
	plot.end_plot()
}

fn (mut st State) tools() {
	if !plot.begin_plot('Drag me', size: imgui.vec2(-1, 260)) {
		return
	}
	plot.setup_axes_limits(0, 1, 0, 1)
	plot.drag_line_x(1, &st.lx, imgui.rgba(255, 200, 0, 255), thickness: 2)
	plot.tag_x_text(st.lx, imgui.rgba(255, 200, 0, 255), 'x = ${st.lx:.2f}')
	r := plot.drag_point(2, &st.px, &st.py, imgui.rgba(0, 200, 255, 255), size: 6)
	plot.annotation_text(st.px, st.py, imgui.rgba(0, 120, 200, 255), imgui.vec2(15, -15),
		true, if r.held { 'dragging (100% safe)' } else { 'drag the point' })
	if plot.is_plot_hovered() {
		m := plot.plot_mouse_pos()
		plot.annotation_text(m.x, m.y, plot.auto_col, imgui.vec2(10, 10), true, '(${m.x:.2f}, ${m.y:.2f})')
	}
	plot.end_plot()
}

fn main() {
	mut app := imgui.App.new(title: 'v-imgui: ImPlot', width: 1100, height: 900) or {
		eprintln('plot: ${err.msg()}')
		exit(1)
	}
	ctx := plot.create_context()
	mut st := new_state()
	// The frame loop of app.run(), written out: the ImPlot context must be destroyed
	// before app.shutdown() destroys the Dear ImGui one.
	for app.begin_frame() {
		st.t += imgui.io().DeltaTime
		app.request_frames(1) // animate
		imgui.set_next_window_fullscreen()
		if imgui.begin('plots', flags: imgui.fullscreen_window_flags) {
			imgui.checkbox('ImPlot demo window', &st.show_demo)
			imgui.same_line()
			plot.show_style_selector('ImPlot style')
			st.lines()
			st.bars()
			imgui.same_line()
			st.heatmap()
			imgui.same_line()
			st.pie()
			st.histogram()
			imgui.same_line()
			st.tools()
		}
		imgui.end()
		if st.show_demo {
			plot.show_demo_window_closable(&st.show_demo)
		}
		app.end_frame()
	}
	plot.destroy_context(ctx: ctx)
	app.shutdown()
	println('plot: rendered ${app.frames} frames')
}
