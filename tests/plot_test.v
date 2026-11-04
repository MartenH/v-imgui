// The idiomatic ImPlot layer (module imgui.plot) in headless frames: contexts, value
// types, setup, plot tools driven by injected mouse input, the legend, utilities,
// drag and drop, styling and colormaps. The generic plot items are in
// plot_items_test.v.
module main

import imgui
import imgui.plot
import imgui.testing
import math

const red = imgui.Vec4{1, 0, 0, 1}
const green = imgui.Vec4{0, 1, 0, 1}
const blue = imgui.Vec4{0, 0, 1, 1}

// Env is a headless Dear ImGui context with an ImPlot context.
struct Env {
mut:
	h   &testing.Harness = unsafe { nil }
	ctx &C.ImPlotContext = unsafe { nil }
}

fn new_env() Env {
	h := testing.Harness.new(display_size: imgui.vec2(1000, 800))
	return Env{
		h:   h
		ctx: plot.create_context()
	}
}

fn (mut e Env) free() {
	plot.destroy_context(ctx: e.ctx)
	e.h.free()
}

fn close(a f64, b f64, tol f64) bool {
	return math.abs(a - b) <= tol
}

fn close_vec2(a imgui.Vec2, b imgui.Vec2, tol f32) bool {
	return close(a.x, b.x, tol) && close(a.y, b.y, tol)
}

fn rect_center(r C.ImRect_c) imgui.Vec2 {
	return imgui.vec2((r.Min.x + r.Max.x) / 2, (r.Min.y + r.Max.y) / 2)
}

// item returns ImPlot's internal record of item `label` in the current plot.
fn item(label string) ?&C.ImPlotItem {
	it := C.ImPlot_GetItem(&char(label.str))
	if it == unsafe { nil } {
		return none
	}
	return it
}

// ticker returns the ticks ImPlot computed for `axis` of the current plot.
fn ticker(axis plot.Axis) &C.ImPlotTicker {
	pl := C.ImPlot_GetCurrentPlot()
	idx := int(axis)
	ax := unsafe { &pl.Axes[idx] }
	return &ax.Ticker
}

// legend_rect is the legend rectangle of the current plot (as of the last frame).
fn legend_rect() C.ImRect_c {
	return C.ImPlot_GetCurrentPlot().Items.Legend.Rect
}

// legend_entry is the centre of the icon and start of the label of entry `i` of the
// (vertical) legend of the current plot.
fn legend_entry(i int) imgui.Vec2 {
	r := legend_rect()
	st := plot.style()
	th := C.igGetTextLineHeight()
	return imgui.vec2(r.Min.x + st.LegendInnerPadding.x + th, r.Min.y + st.LegendInnerPadding.y +
		f32(i) * (th + st.LegendSpacing.y) + th / 2)
}

fn tick_labels(axis plot.Axis) []string {
	t := ticker(axis)
	mut out := []string{}
	for i in 0 .. int(C.ImPlotTicker_TickCount(t)) {
		out << unsafe { cstring_to_vstring(C.ImPlotTicker_GetText_Int(t, i32(i))) }
	}
	return out
}

// hover moves the mouse to `pos` for two frames: Dear ImGui reports an item as hovered
// from the second frame the mouse is over it.
fn hover(mut h testing.Harness, pos imgui.Vec2, ui testing.UiFn) {
	h.mouse_move(pos)
	h.frame(ui)
	h.frame(ui)
}

// click is h.click() after hovering `pos`.
fn click(mut h testing.Harness, pos imgui.Vec2, ui testing.UiFn, cfg testing.ClickCfg) {
	hover(mut h, pos, ui)
	h.click(pos, ui, cfg)
	h.frame(ui)
}

// drag is h.drag() after hovering `from`.
fn drag(mut h testing.Harness, from imgui.Vec2, to imgui.Vec2, ui testing.UiFn, cfg testing.DragCfg) {
	hover(mut h, from, ui)
	h.drag(from, to, ui, cfg)
	h.frame(ui)
}

// ---- contexts and value types

struct Count {
mut:
	n int
}

fn test_contexts() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	ctx := plot.create_context()
	assert ctx != unsafe { nil }
	assert plot.current_context() == ctx
	// a second context does not replace the current one until it is made current
	other := plot.create_context()
	assert plot.current_context() == ctx
	plot.set_current_context(other)
	assert plot.current_context() == other
	plot.destroy_context() // the current one
	assert plot.current_context() == unsafe { nil }
	plot.set_current_context(ctx)
	plot.set_imgui_context(C.igGetCurrentContext())
	mut began := &Count{}
	h.frame(fn [mut began] (mut h testing.Harness) {
		if plot.begin_plot('ctx') {
			began.n++
			plot.end_plot()
		}
	})
	assert began.n == 1
	plot.destroy_context(ctx: ctx)
	assert plot.current_context() == unsafe { nil }
}

fn test_range_and_rect() {
	r := plot.Range{1, 3}
	assert r.contains(2) && r.contains(1) && r.contains(3) && !r.contains(4)
	assert r.size() == 2
	assert r.clamp(5) == 3 && r.clamp(-5) == 1 && r.clamp(2.5) == 2.5
	rc := plot.rect(0, 10, -1, 1)
	assert rc.contains(plot.point(5, 0)) && !rc.contains(plot.point(5, 2))
	assert rc.contains_f64(10, 1) && !rc.contains_f64(11, 0)
	assert rc.size() == plot.point(10, 2)
	assert rc.clamp(plot.point(20, -5)) == plot.point(10, -1)
	assert rc.clamp_f64(-3, 0.5) == plot.point(0, 0.5)
	assert rc.min() == plot.point(0, -1)
	assert rc.max() == plot.point(10, 1)
	assert plot.Rect.from_c(rc.c()) == rc
	assert plot.Point.from_c(plot.point(1, 2).c()) == plot.point(1, 2)
}

fn test_spec_defaults_are_implot_defaults() {
	p := C.ImPlotSpec_ImPlotSpec()
	cpp := *p
	C.ImPlotSpec_destroy(p)
	v := plot.Spec{}.c()
	assert imgui.Vec4.from_c(v.LineColor) == imgui.Vec4.from_c(cpp.LineColor)
	assert imgui.Vec4.from_c(v.FillColor) == imgui.Vec4.from_c(cpp.FillColor)
	assert imgui.Vec4.from_c(v.MarkerLineColor) == imgui.Vec4.from_c(cpp.MarkerLineColor)
	assert imgui.Vec4.from_c(v.MarkerFillColor) == imgui.Vec4.from_c(cpp.MarkerFillColor)
	assert v.LineWeight == cpp.LineWeight && v.FillAlpha == cpp.FillAlpha
	assert v.Marker == cpp.Marker && v.MarkerSize == cpp.MarkerSize && v.Size == cpp.Size
	assert v.Offset == cpp.Offset && v.Stride == cpp.Stride && v.Flags == cpp.Flags
	assert v.LineColors == cpp.LineColors && v.MarkerSizes == cpp.MarkerSizes
}

// Every field of Spec reaches its own field of ImPlotSpec (distinct values for all).
fn test_spec_c_maps_every_field() {
	gray := imgui.Vec4{0.5, 0.5, 0.5, 1}
	lc := [u32(1), 2]
	fc := [u32(3), 4]
	ms := [f32(5), 6]
	mlc := [u32(7), 8]
	mfc := [u32(9), 10]
	s := plot.Spec{
		line_color:         red
		line_colors:        lc
		line_weight:        2
		fill_color:         green
		fill_colors:        fc
		fill_alpha:         0.25
		marker:             .diamond
		marker_size:        7
		marker_sizes:       ms
		marker_line_color:  blue
		marker_line_colors: mlc
		marker_fill_color:  gray
		marker_fill_colors: mfc
		size:               9
		offset:             3
		stride:             24
		item_flags:         .no_legend | .no_fit
	}
	c := s.c()
	assert imgui.Vec4.from_c(c.LineColor) == red
	assert voidptr(c.LineColors) == lc.data
	assert c.LineWeight == 2
	assert imgui.Vec4.from_c(c.FillColor) == green
	assert voidptr(c.FillColors) == fc.data
	assert c.FillAlpha == 0.25
	assert c.Marker == .diamond
	assert c.MarkerSize == 7
	assert voidptr(c.MarkerSizes) == ms.data
	assert imgui.Vec4.from_c(c.MarkerLineColor) == blue
	assert voidptr(c.MarkerLineColors) == mlc.data
	assert imgui.Vec4.from_c(c.MarkerFillColor) == gray
	assert voidptr(c.MarkerFillColors) == mfc.data
	assert c.Size == 9
	assert c.Offset == 3
	assert c.Stride == 24
	assert c.Flags == .no_legend | .no_fit
}

fn test_spec_set_prop() {
	mut s := plot.Spec{}
	s.set_prop(.line_weight, f32(2.5))
	assert s.line_weight == 2.5
	s.set_prop(.marker_size, f64(7))
	assert s.marker_size == 7
	s.set_prop(.offset, i8(3))
	assert s.offset == 3
	s.set_prop(.offset, u8(4))
	assert s.offset == 4
	s.set_prop(.size, i16(5))
	assert s.size == 5
	s.set_prop(.size, u16(6))
	assert s.size == 6
	s.set_prop(.marker, i32(plot.Marker.square))
	assert s.marker == .square
	s.set_prop(.line_color, red.u32())
	assert s.line_color == red
	s.set_prop(.stride, i64(16))
	assert s.stride == 16
	s.set_prop(.fill_alpha, u64(1))
	assert s.fill_alpha == 1
	s.set_prop(.flags, int(plot.ItemFlags.no_legend))
	assert s.item_flags == .no_legend
	s.set_prop_vec4(.fill_color, green)
	assert s.fill_color == green
	cols := [red.u32(), green.u32(), blue.u32()]
	s.set_prop_colors(.marker_fill_colors, cols)
	assert s.marker_fill_colors == cols
	assert voidptr(s.c().MarkerFillColors) == cols.data
	sizes := [f32(1), 2, 3]
	s.set_prop_sizes(.marker_sizes, sizes)
	assert s.marker_sizes == sizes
	assert voidptr(s.c().MarkerSizes) == sizes.data
	// the scalars were kept
	assert s.line_color == red && s.stride == 16 && s.marker == .square
}

fn test_format_into() {
	mut buf := [8]u8{}
	n := plot.format_into(&char(&buf[0]), 8, 'hello world')
	assert n == 7
	assert unsafe { tos_clone(&buf[0]) } == 'hello w'
	assert plot.format_into(&char(&buf[0]), 8, '100%') == 4
	assert unsafe { tos_clone(&buf[0]) } == '100%'
}

// ---- setup

struct SetupProbe {
mut:
	limits      map[string]plot.Rect
	ticks       map[string][]string
	pix         map[string]imgui.Vec2
	formatted   int
	transformed int
	fit         bool
	mouse_text  plot.Location
	link_min    f64 = 2
	link_max    f64 = 8
	next_min    f64 = -3
	next_max    f64 = 3
	legend      imgui.Vec2
	plot_center imgui.Vec2
}

fn x_label(value f64, buff &char, size i32, user_data voidptr) i32 {
	mut p := unsafe { &SetupProbe(user_data) }
	p.formatted++
	return plot.format_into(buff, size, 'F${int(value)}')
}

fn sqrt_forward(value f64, user_data voidptr) f64 {
	mut p := unsafe { &SetupProbe(user_data) }
	p.transformed++
	return math.sqrt(math.max(value, 0))
}

fn sqrt_inverse(value f64, _ voidptr) f64 {
	return value * value
}

fn setup_ui(mut p SetupProbe) testing.UiFn {
	return fn [mut p] (mut h testing.Harness) {
		xs := [0.0, 1, 2, 3]
		ys := [10.0, 20, 30, 40]
		small := imgui.vec2(180, 120)
		plot.set_next_axis_limits(.x1, 3, 4, cond: .always)
		if plot.begin_plot('next1', size: small) {
			p.limits['next1'] = plot.plot_limits()
			plot.end_plot()
		}
		imgui.same_line()
		plot.set_next_axes_limits(-1, 1, -2, 2, cond: .always)
		if plot.begin_plot('next2', size: small) {
			p.limits['next2'] = plot.plot_limits()
			plot.end_plot()
		}
		imgui.same_line()
		// next3 and next4 are fitted only when asked to (p.fit)
		if p.fit {
			plot.set_next_axis_to_fit(.x1)
		}
		if plot.begin_plot('next3', size: small) {
			plot.setup_axes('', '', x_flags: .no_initial_fit, y_flags: .no_initial_fit)
			plot.plot_line_xy('l', xs, ys)
			p.limits['next3'] = plot.plot_limits()
			plot.end_plot()
		}
		imgui.same_line()
		if p.fit {
			plot.set_next_axes_to_fit()
		}
		if plot.begin_plot('next4', size: small) {
			plot.setup_axes('', '', x_flags: .no_initial_fit, y_flags: .no_initial_fit)
			plot.plot_line_xy('l', xs, ys)
			p.limits['next4'] = plot.plot_limits()
			plot.end_plot()
		}
		imgui.same_line()
		plot.set_next_axis_links(.y1, &p.next_min, &p.next_max)
		if plot.begin_plot('next5', size: small) {
			p.limits['next5'] = plot.plot_limits()
			plot.end_plot()
		}
		if plot.begin_plot('axes', size: imgui.vec2(600, 400)) {
			plot.setup_axes('x', 'y', x_flags: .invert, y_flags: .no_grid_lines)
			plot.setup_axes_limits(0, 10, 0, 100, cond: .always)
			plot.setup_axis(.x2, label: 'linked')
			plot.setup_axis_links(.x2, &p.link_min, &p.link_max)
			plot.setup_axis(.y2, flags: .opposite)
			plot.setup_axis_limits(.y2, -1, 1, cond: .always)
			plot.setup_axis_ticks(.x1, [0.0, 5, 10], labels: ['lo', 'mid', 'hi'])
			plot.setup_axis_format(.y1, 'y=%.0f')
			plot.setup_axis_ticks_range(.y2, -1, 1, 3)
			plot.setup_legend(.south_east, flags: .horizontal)
			plot.setup_mouse_text(.north_west, flags: .show_always)
			plot.setup_finish()
			p.ticks['x1'] = tick_labels(.x1)
			p.ticks['y1'] = tick_labels(.y1)
			p.ticks['y2'] = tick_labels(.y2)
			p.limits['x1y1'] = plot.plot_limits()
			p.limits['x2y2'] = plot.plot_limits(x_axis: .x2, y_axis: .y2)
			p.pix['x0'] = plot.plot_to_pixels_f64(0, 0)
			p.pix['x10'] = plot.plot_to_pixels_f64(10, 0)
			plot.set_axes(.x2, .y2)
			p.limits['current'] = plot.plot_limits() // the current axes: x2, y2
			plot.plot_line('on y2', [0.5, -0.5])
			plot.set_axis(.y1)
			p.limits['current2'] = plot.plot_limits() // x2, y1
			plot.plot_line('on y1', [50.0, 60])
			pl := C.ImPlot_GetCurrentPlot()
			p.mouse_text = pl.MouseTextLocation
			p.legend = rect_center(legend_rect())
			p.plot_center = plot.plot_pos() + imgui.vec2(plot.plot_size().x / 2, plot.plot_size().y / 2)
			plot.end_plot()
		}
		if plot.begin_plot('format', size: imgui.vec2(300, 200)) {
			plot.setup_axis_format_formatter(.x1, x_label, data: voidptr(p))
			plot.setup_axis_limits(.x1, 0, 10, cond: .always)
			plot.setup_axis_scale(.y1, .log10)
			plot.setup_axis_limits(.y1, 1, 1000, cond: .always)
			plot.setup_finish()
			p.ticks['format'] = tick_labels(.x1)
			p.pix['log1'] = plot.plot_to_pixels_f64(0, 1)
			p.pix['log10'] = plot.plot_to_pixels_f64(0, 10)
			p.pix['log100'] = plot.plot_to_pixels_f64(0, 100)
			plot.end_plot()
		}
		imgui.same_line()
		if plot.begin_plot('transform', size: imgui.vec2(300, 200)) {
			plot.setup_axis_scale_transform(.x1, sqrt_forward, sqrt_inverse, data: voidptr(p))
			plot.setup_axis_limits(.x1, 0, 100, cond: .always)
			p.pix['t0'] = plot.plot_to_pixels_f64(0, 0)
			p.pix['t25'] = plot.plot_to_pixels_f64(25, 0)
			p.pix['t100'] = plot.plot_to_pixels_f64(100, 0)
			plot.end_plot()
		}
		imgui.same_line()
		if plot.begin_plot('constraints', size: imgui.vec2(300, 200)) {
			plot.setup_axis_limits(.x1, -10, 10, cond: .always)
			plot.setup_axis_limits_constraints(.x1, 0, 5)
			plot.setup_axis_limits(.y1, 0, 10, cond: .always)
			plot.setup_axis_zoom_constraints(.y1, 1, 2)
			// too small a range grows to the lower bound
			plot.setup_axis(.y2)
			plot.setup_axis_limits(.y2, 0, 0.5, cond: .always)
			plot.setup_axis_zoom_constraints(.y2, 1, 2)
			p.limits['constraints'] = plot.plot_limits()
			p.limits['constraints_y2'] = plot.plot_limits(y_axis: .y2)
			plot.end_plot()
		}
		if plot.begin_plot('keep', size: imgui.vec2(300, 200)) {
			plot.setup_axis_limits(.x1, 0, 10, cond: .always)
			plot.setup_axis_ticks(.x1, [2.5], labels: ['mark'], keep_default: true)
			plot.setup_axis_limits(.y1, 0, 10, cond: .always)
			plot.setup_axis_ticks_range(.y1, 0, 10, 2, labels: ['lo', 'hi'], keep_default: true)
			plot.setup_finish()
			p.ticks['keep_x'] = tick_labels(.x1)
			p.ticks['keep_y'] = tick_labels(.y1)
			plot.end_plot()
		}
	}
}

fn test_setup_and_set_next() {
	mut e := new_env()
	defer {
		e.free()
	}
	mut p := &SetupProbe{}
	ui := setup_ui(mut p)
	e.h.run(3, ui)
	assert p.limits['next1'].x == plot.Range{3, 4}
	assert p.limits['next2'] == plot.rect(-1, 1, -2, 2)
	assert p.limits['next3'] == plot.rect(0, 1, 0, 1) // not fitted yet
	assert p.limits['next4'] == plot.rect(0, 1, 0, 1)
	p.fit = true
	e.h.frame(ui)
	p.fit = false
	e.h.frame(ui)
	// set_next_axis_to_fit fits x only, set_next_axes_to_fit both
	assert p.limits['next3'] == plot.rect(0, 3, 0, 1)
	assert p.limits['next4'] == plot.rect(0, 3, 10, 40)
	assert p.limits['next5'].y == plot.Range{-3, 3}
	assert p.limits['x1y1'] == plot.rect(0, 10, 0, 100)
	// the linked axis took its range from the links
	assert p.limits['x2y2'] == plot.rect(2, 8, -1, 1)
	assert p.link_min == 2 && p.link_max == 8
	assert p.limits['current'] == p.limits['x2y2']
	assert p.limits['current2'] == plot.rect(2, 8, 0, 100)
	assert p.mouse_text == .north_west
	// inverted x axis: 10 is left of 0
	assert p.pix['x10'].x < p.pix['x0'].x
	assert p.ticks['x1'] == ['lo', 'mid', 'hi']
	assert p.ticks['y1'].len > 1 && p.ticks['y1'].all(it.starts_with('y=')), '${p.ticks['y1']}'
	assert p.ticks['y2'] == ['-1', '0', '1']
	assert p.ticks['format'].len > 1 && p.ticks['format'].all(it.starts_with('F')), '${p.ticks['format']}'
	assert p.formatted > 0
	// log10 scale: decades are equally far apart
	d1 := p.pix['log1'].y - p.pix['log10'].y
	d2 := p.pix['log10'].y - p.pix['log100'].y
	assert d1 > 10 && close(d1, d2, 1), '${d1} ${d2}'
	// sqrt scale: 25 is half way between 0 and 100
	assert p.transformed > 0
	assert close(p.pix['t25'].x, (p.pix['t0'].x + p.pix['t100'].x) / 2, 1)
	assert p.limits['constraints'].x.min >= 0 && p.limits['constraints'].x.max <= 5, '${p.limits['constraints']}'
	assert close(p.limits['constraints'].y.size(), 2, 1e-4), '${p.limits['constraints']}'
	assert close(p.limits['constraints_y2'].y.size(), 1, 1e-4), '${p.limits['constraints_y2']}'
	// keep_default: the custom ticks and the automatic ones
	assert 'mark' in p.ticks['keep_x'] && '4' in p.ticks['keep_x'], '${p.ticks['keep_x']}'
	assert 'lo' in p.ticks['keep_y'] && 'hi' in p.ticks['keep_y'] && '4' in p.ticks['keep_y'], '${p.ticks['keep_y']}'
	// the legend is south-east: right of and below the plot's centre
	assert p.legend.x > p.plot_center.x && p.legend.y > p.plot_center.y, '${p.legend} ${p.plot_center}'
}

// ---- subplots and aligned plots

struct GridProbe {
mut:
	began      int
	sizes      []imgui.Vec2
	poss       []imgui.Vec2
	hovered    bool
	row_ratios []f32 = [f32(1), 3]
	col_ratios []f32 = [f32(1), 1]
	aligned    bool
}

fn test_subplots() {
	mut e := new_env()
	defer {
		e.free()
	}
	mut p := &GridProbe{}
	ui := fn [mut p] (mut h testing.Harness) {
		p.sizes.clear()
		p.poss.clear()
		if plot.begin_subplots_ratios('grid', 2, 2, imgui.vec2(600, 400), mut p.row_ratios,
			mut p.col_ratios,
			flags: .share_items
		)
		{
			p.began++
			plot.setup_legend(.north)
			for i in 0 .. 4 {
				if plot.begin_plot('') {
					plot.plot_line('shared', [f64(i), 1])
					p.sizes << plot.plot_size()
					p.poss << plot.plot_pos()
					plot.end_plot()
				}
			}
			p.hovered = plot.is_subplots_hovered()
			plot.end_subplots()
		}
		h.record('grid')
	}
	e.h.run(2, ui)
	assert p.sizes.len == 4
	// row 2 is three times as high as row 1 (frames, so roughly for the plot areas)
	assert p.sizes[2].y > 2 * p.sizes[0].y, '${p.sizes}'
	assert close(p.sizes[0].x, p.sizes[1].x, 2)
	assert !p.hovered
	e.h.mouse_move(e.h.item('grid').center())
	e.h.frame(ui)
	e.h.frame(ui)
	assert p.hovered
	assert p.row_ratios == [f32(1), 3] && p.col_ratios == [f32(1), 1]
	// Dragging the splitter between the rows down: ImPlot writes the new ratios back
	// into the arrays (scaled to the same sum). The splitter (8 pixels high) lies in the
	// PlotPadding above row 2's plot area.
	pad := plot.style().PlotPadding.y
	from := imgui.vec2(p.poss[2].x + 50, p.poss[2].y - pad / 2)
	e.h.drag(from, from + imgui.vec2(0, 40), ui)
	assert p.row_ratios[0] > 1.2 && p.row_ratios[0] < 2, '${p.row_ratios}'
	assert close(p.row_ratios[0] + p.row_ratios[1], 4, 0.01), '${p.row_ratios}'
	assert p.col_ratios == [f32(1), 1]
	// the next frame starts from the arrays
	e.h.frame(ui)
	assert p.sizes[0].y > p.sizes[2].y / 2, '${p.sizes}'
	// an empty array leaves the axis to ImPlot
	mut rows := []f32{}
	mut cols := [f32(3), 1]
	mut q := &GridProbe{}
	e.h.frame(fn [mut q, mut rows, mut cols] (mut h testing.Harness) {
		if plot.begin_subplots_ratios('grid2', 2, 2, imgui.vec2(600, 400), mut rows, mut cols) {
			for _ in 0 .. 4 {
				if plot.begin_plot('') {
					q.sizes << plot.plot_size()
					plot.end_plot()
				}
			}
			plot.end_subplots()
		}
	})
	assert rows.len == 0 && cols == [f32(3), 1]
	assert q.sizes.len == 4 && q.sizes[0].x > 2 * q.sizes[1].x, '${q.sizes}'
	assert close(q.sizes[0].y, q.sizes[2].y, 2), '${q.sizes}'
}

fn test_aligned_plots() {
	mut e := new_env()
	defer {
		e.free()
	}
	mut p := &GridProbe{}
	ui := fn [mut p] (mut h testing.Harness) {
		p.poss.clear()
		aligned := p.aligned && plot.begin_aligned_plots('aligned')
		for i, big in [1.0, 1e9] {
			if plot.begin_plot('p${i}', size: imgui.vec2(400, 150)) {
				plot.setup_axes_limits(0, 1, 0, big, cond: .always)
				p.poss << plot.plot_pos()
				plot.end_plot()
			}
		}
		if aligned {
			plot.end_aligned_plots()
		}
	}
	e.h.run(3, ui)
	// the wide tick labels of 1e9 push the plot area of the second plot right
	assert p.poss[1].x > p.poss[0].x, '${p.poss}'
	p.aligned = true
	e.h.run(3, ui)
	assert p.poss[1].x == p.poss[0].x, '${p.poss}'
}

// ---- getter items, images, text, dummies

fn square(idx i32, _ voidptr) plot.Point {
	return plot.Point{f64(idx), f64(idx * idx)}
}

fn zero(idx i32, _ voidptr) plot.Point {
	return plot.Point{f64(idx), 0}
}

struct ItemProbe {
mut:
	limits  map[string]plot.Rect
	present map[string]bool
	color   imgui.Vec4
	pie     []f64 // the values the pie chart formatter got, in order
	// the texture references of the window's draw commands after the image plots
	tex_ids   []u64
	tex_datas []voidptr
}

// record_value is a Formatter that records the values of the slices it labels.
fn record_value(value f64, buff &char, size i32, user_data voidptr) i32 {
	mut p := unsafe { &ItemProbe(user_data) }
	p.pie << value
	return plot.format_into(buff, size, '')
}

fn test_getter_items_and_others() {
	mut e := new_env()
	defer {
		e.free()
	}
	mut p := &ItemProbe{}
	kinds := ['line_g', 'scatter_g', 'stairs_g', 'shaded_g', 'bars_g', 'digital_g', 'image',
		'image_data', 'text', 'dummy']
	// A texture Dear ImGui would manage (ImTextureData), which a plain texture id cannot
	// name: plot_image takes an imgui.TextureRef, like imgui.image().
	td := C.ImTextureData_ImTextureData()
	defer {
		C.ImTextureData_destroy(td)
	}
	e.h.run(2, fn [mut p, kinds, td] (mut h testing.Harness) {
		for i, kind in kinds {
			if i % 4 != 0 {
				imgui.same_line()
			}
			if !plot.begin_plot(kind, size: imgui.vec2(230, 150)) {
				continue
			}
			match kind {
				'line_g' { plot.plot_line_g(kind, square, unsafe { nil }, 4) }
				'scatter_g' { plot.plot_scatter_g(kind, square, unsafe { nil }, 4) }
				'stairs_g' { plot.plot_stairs_g(kind, square, unsafe { nil }, 4) }
				'shaded_g' {
					plot.plot_shaded_g(kind, square, unsafe { nil }, zero, unsafe { nil }, 4)
				}
				'bars_g' { plot.plot_bars_g(kind, square, unsafe { nil }, 4, 0.5) }
				'digital_g' { plot.plot_digital_g(kind, square, unsafe { nil }, 4) }
				'image' {
					plot.plot_image(kind, imgui.texture_ref(77), plot.point(1, 2), plot.point(3,
						4),
						tint_col: red
					)
				}
				'image_data' {
					plot.plot_image(kind, imgui.TextureRef{ tex_data: td }, plot.point(5, 6),
						plot.point(7, 8))
				}
				'text' { plot.plot_text('100% %s', 5, 6, pix_offset: imgui.vec2(10, 0)) }
				'dummy' { plot.plot_dummy(kind, line_color: blue) }
				else {}
			}
			p.limits[kind] = plot.plot_limits()
			p.present[kind] = if _ := item(kind) { true } else { false }
			if kind == 'dummy' {
				p.color = plot.last_item_color()
			}
			plot.end_plot()
		}
		p.tex_ids = []
		p.tex_datas = []
		for cmd in imgui.window_draw_list().commands() {
			p.tex_ids << cmd.TexRef._TexID
			p.tex_datas << voidptr(cmd.TexRef._TexData)
		}
	})
	assert u64(77) in p.tex_ids
	assert voidptr(td) in p.tex_datas
	assert p.limits['image_data'] == plot.rect(5, 7, 6, 8)
	for kind in ['line_g', 'scatter_g', 'stairs_g', 'shaded_g'] {
		assert p.limits[kind] == plot.rect(0, 3, 0, 9), kind
		assert p.present[kind], kind
	}
	assert p.limits['bars_g'] == plot.rect(-0.25, 3.25, 0, 9)
	assert p.present['digital_g']
	assert p.limits['image'] == plot.rect(1, 3, 2, 4)
	assert p.limits['text'].x.contains(5) && p.limits['text'].y.contains(6)
	assert p.present['dummy'] && p.color == blue
}

// The data layout options of Spec, and per-kind flags combined with Spec.item_flags.
fn test_spec_offset_stride_and_flags() {
	mut e := new_env()
	defer {
		e.free()
	}
	mut p := &ItemProbe{}
	e.h.run(2, fn [mut p] (mut h testing.Harness) {
		// every second value: 1, 2, 3 (the 100s are skipped)
		if plot.begin_plot('stride', size: imgui.vec2(200, 150)) {
			plot.plot_line('l', [f32(1), 100, 2, 100, 3, 100], stride: 8)
			p.limits['stride'] = plot.plot_limits()
			plot.end_plot()
		}
		// offset 2: the line starts at the third value (the data wraps around)
		if plot.begin_plot('offset', size: imgui.vec2(200, 150)) {
			plot.plot_line_xy('l', [0.0, 1, 2], [5.0, 6, 7], offset: 2)
			p.limits['offset'] = plot.plot_limits()
			plot.end_plot()
		}
		// the order ImPlot reads the values in: the pie chart labels the slices in order
		p.pie = []f64{}
		if plot.begin_plot('order', size: imgui.vec2(200, 150)) {
			// offset 1: 2, 3, 1
			plot.plot_pie_chart_formatter(['a', 'b', 'c'], [1.0, 2, 3], 0.5, 0.5, 0.4, record_value,
				fmt_data: voidptr(p)
				offset:   1
			)
			// stride 16 and offset 2: every second value (4, 5, 6), from the third one
			plot.plot_pie_chart_formatter(['d', 'e', 'f'], [4.0, 100, 5, 100, 6], 0.5, 0.5, 0.4,
				record_value,
				fmt_data: voidptr(p)
				stride:   16
				offset:   2
			)
			plot.end_plot()
		}
		// horizontal bars: the values are on x
		if plot.begin_plot('horizontal', size: imgui.vec2(200, 150)) {
			plot.plot_bars('b', [1.0, 2, 3], flags: .horizontal, fill_color: red)
			p.limits['horizontal'] = plot.plot_limits()
			p.color = plot.last_item_color()
			plot.end_plot()
		}
		// ItemFlags.no_fit: the axes keep their default range
		if plot.begin_plot('no_fit', size: imgui.vec2(200, 150)) {
			plot.plot_bars('b', [10.0, 20, 30], flags: .horizontal, item_flags: .no_fit)
			p.limits['no_fit'] = plot.plot_limits()
			plot.end_plot()
		}
	})
	assert p.limits['stride'] == plot.rect(0, 2, 1, 3)
	assert p.limits['offset'] == plot.rect(0, 2, 5, 7)
	assert p.pie == [2.0, 3, 1, 6, 4, 5], '${p.pie}'
	assert p.limits['horizontal'].x == plot.Range{0, 3}
	assert p.limits['horizontal'].y.contains(-0.3) && p.limits['horizontal'].y.contains(2.3)
	assert p.color == red
	assert p.limits['no_fit'] == plot.rect(0, 1, 0, 1)
}

// colors_since is the set of colours of the vertices added to the plot's draw list since
// it had `start` of them.
fn colors_since(start int) []u32 {
	dl := plot.plot_draw_list()
	mut out := []u32{}
	for i in start .. int(dl.VtxBuffer.Size) {
		col := unsafe { dl.VtxBuffer.Data[i].col }
		if col !in out {
			out << col
		}
	}
	return out
}

fn vtx_count() int {
	return int(plot.plot_draw_list().VtxBuffer.Size)
}

struct ColorProbe {
mut:
	cols map[string][]u32
}

// The per-point colour arrays of Spec and its scalar colours, in the vertices the items
// draw.
fn test_spec_colors_reach_items() {
	mut e := new_env()
	defer {
		e.free()
	}
	mut p := &ColorProbe{}
	rgb := [red.u32(), green.u32(), blue.u32()]
	e.h.run(2, fn [mut p, rgb] (mut h testing.Harness) {
		if plot.begin_plot('colors', size: imgui.vec2(400, 300), flags: .no_legend) {
			plot.setup_axes_limits(-1, 4, -1, 4, cond: .always)
			plot.setup_finish()
			mut start := vtx_count()
			plot.plot_line('line', [1.0, 2, 3], line_colors: rgb)
			p.cols['line'] = colors_since(start)
			start = vtx_count()
			plot.plot_bars('bars', [1.0, 2, 3], fill_colors: rgb, fill_alpha: 0.5, line_weight: 0)
			p.cols['bars'] = colors_since(start)
			start = vtx_count()
			plot.plot_scatter('markers', [1.0, 2, 3],
				marker:             .square
				marker_line_colors: rgb
				marker_fill_colors: [blue.u32(), blue.u32(), blue.u32()]
			)
			p.cols['markers'] = colors_since(start)
			start = vtx_count()
			plot.plot_scatter('marker', [1.0, 2, 3],
				marker:            .square
				marker_line_color: red
				marker_fill_color: green
				fill_alpha:        0.5
			)
			p.cols['marker'] = colors_since(start)
			plot.end_plot()
		}
	})
	half := fn (c imgui.Vec4) u32 {
		return imgui.Vec4{c.x, c.y, c.z, 0.5}.u32()
	}
	// a colour per segment
	assert red.u32() in p.cols['line'] && green.u32() in p.cols['line'], '${p.cols['line']}'
	// a fill colour per bar, times fill_alpha
	for c in [red, green, blue] {
		assert half(c) in p.cols['bars'], '${p.cols['bars']}'
	}
	// an edge colour per marker and the fill colours
	for c in rgb {
		assert c in p.cols['markers'], '${p.cols['markers']}'
	}
	// the scalar marker colours: edges and faces (times fill_alpha)
	assert red.u32() in p.cols['marker'] && half(green) in p.cols['marker'], '${p.cols['marker']}'
	assert green.u32() !in p.cols['marker']
}

// ---- tools, driven by the mouse

struct ToolProbe {
mut:
	x        f64 = 5
	y        f64 = 5
	lx       f64 = 2
	ly       f64 = 8
	rx1      f64 = 6
	ry1      f64 = 6
	rx2      f64 = 9
	ry2      f64 = 9
	pix      map[string]imgui.Vec2
	changed  int
	held     int
	hovered  int
	clicked  int
	others   int
	ann      []string
	clamp    []bool
	tags     []string
	tag_axes []plot.Axis
	point    plot.DragToolResult // drag_point's result in the last frame
}

fn tools_ui(mut p ToolProbe) testing.UiFn {
	return fn [mut p] (mut h testing.Harness) {
		if plot.begin_plot('tools', size: imgui.vec2(600, 400), flags: .no_legend | .no_menus) {
			plot.setup_axes_limits(0, 10, 0, 10, cond: .always)
			r := plot.drag_point(1, &p.x, &p.y, plot.auto_col, size: 6)
			p.point = r
			if r.changed {
				p.changed++
			}
			if r.held {
				p.held++
			}
			if r.hovered {
				p.hovered++
			}
			if r.clicked {
				p.clicked++
			}
			for o in [plot.drag_line_x(2, &p.lx, green, thickness: 2),
				plot.drag_line_y(3, &p.ly, blue), plot.drag_rect(4, &p.rx1, &p.ry1, &p.rx2,
					&p.ry2, red)] {
				if o.changed {
					p.others++
				}
			}
			p.pix['point'] = plot.plot_to_pixels_f64(p.x, p.y)
			p.pix['target'] = plot.plot_to_pixels_f64(7, 3)
			p.pix['lx'] = plot.plot_to_pixels_f64(p.lx, 1)
			p.pix['ly'] = plot.plot_to_pixels_f64(1, p.ly)
			p.pix['rect'] = plot.plot_to_pixels_f64((p.rx1 + p.rx2) / 2, (p.ry1 + p.ry2) / 2)
			p.pix['one'] = plot.plot_to_pixels_f64(1, 1)
			// annotations and tags keep their text until the plot ends
			ctx := C.ImPlot_GetCurrentContext()
			base := ctx.Annotations.Size
			plot.annotation(2.123456, 2, red, imgui.vec2(10, -10), true, round: true)
			plot.annotation_text(3, 3, plot.auto_col, imgui.vec2(0, 0), false, '100% %s %n')
			p.ann = []string{}
			p.clamp = []bool{}
			for i in base .. ctx.Annotations.Size {
				p.ann << unsafe { cstring_to_vstring(C.ImPlotAnnotationCollection_GetText(&ctx.Annotations, i)) }
				p.clamp << unsafe { ctx.Annotations.Annotations.Data[i].Clamp }
			}
			tbase := ctx.Tags.Size
			plot.tag_x(2.123456, red, round: true)
			plot.tag_x_text(4, green, 'x%d')
			plot.tag_y(7.123456, blue)
			plot.tag_y_text(8, red, 'y%s')
			p.tags = []string{}
			p.tag_axes = []plot.Axis{}
			for i in tbase .. ctx.Tags.Size {
				p.tags << unsafe { cstring_to_vstring(C.ImPlotTagCollection_GetText(&ctx.Tags, i)) }
				p.tag_axes << unsafe { ctx.Tags.Tags.Data[i].Axis }
			}
			plot.end_plot()
		}
	}
}

fn test_drag_tools() {
	mut e := new_env()
	defer {
		e.free()
	}
	mut p := &ToolProbe{}
	ui := tools_ui(mut p)
	e.h.frame(ui)
	e.h.frame(ui)
	assert !p.point.hovered && !p.point.clicked && !p.point.held
	// the flags of each frame: hovered, then held while pressed, clicked on release
	hover(mut e.h, p.pix['point'], ui)
	assert p.point.hovered && !p.point.clicked && !p.point.held && !p.point.changed
	e.h.mouse_down(.left)
	e.h.frame(ui)
	assert p.point.held && p.point.hovered && !p.point.clicked
	e.h.mouse_up(.left)
	e.h.frame(ui)
	assert p.point.clicked && !p.point.held
	e.h.frame(ui)
	assert !p.point.clicked && p.point.hovered
	assert p.changed == 0 && p.clicked == 1 && p.x == 5 && p.y == 5
	p.held, p.hovered, p.clicked = 0, 0, 0
	// drag the point from (5, 5) to (7, 3)
	e.h.drag(p.pix['point'], p.pix['target'], ui)
	assert p.changed > 0 && p.held > 0 && p.hovered > 0
	assert close(p.x, 7, 0.05) && close(p.y, 3, 0.05), '${p.x} ${p.y}'
	assert p.others == 0
	// a click without moving reports clicked, not changed
	p.changed = 0
	e.h.click(p.pix['point'], ui)
	assert p.clicked > 0 && p.changed == 0
	// the vertical line moves along x only, the horizontal one along y only
	e.h.drag(p.pix['lx'], p.pix['lx'] + imgui.vec2(60, 30), ui)
	assert p.lx > 2.5 && p.ly == 8, '${p.lx} ${p.ly}'
	lx := p.lx
	e.h.drag(p.pix['ly'], p.pix['ly'] + imgui.vec2(30, 40), ui)
	assert p.ly < 7.5 && p.lx == lx, '${p.lx} ${p.ly}'
	// the rectangle moves as a whole when dragged by its middle
	w := p.rx2 - p.rx1
	e.h.drag(p.pix['rect'], p.pix['rect'] + imgui.vec2(-60, 0), ui)
	assert p.rx1 < 6 && close(p.rx2 - p.rx1, w, 1e-6), '${p.rx1} ${p.rx2}'
	assert p.others >= 3
	// annotations and tags: the texts are drawn as given, never as formats
	assert p.ann.len == 2 && p.ann[1] == '100% %s %n', '${p.ann}'
	// round: the value is rounded to the axis' precision (unrounded: 2.12346)
	assert p.ann[0].starts_with('2') && !p.ann[0].contains('2.12346'), p.ann[0]
	assert p.clamp == [true, false]
	assert p.tags.len == 4 && p.tags[1] == 'x%d' && p.tags[3] == 'y%s', '${p.tags}'
	assert p.tags[0].starts_with('2') && !p.tags[0].contains('2.12346'), p.tags[0]
	assert p.tags[2] == '7.12346', p.tags[2]
	assert p.tag_axes == [plot.Axis.x1, .x1, .y1, .y1]
}

// ---- hovering, conversions, selection

struct UtilProbe {
mut:
	hovered      bool
	axis_hovered bool
	mouse        plot.Point
	mouse_pix    imgui.Vec2
	pos          imgui.Vec2
	size         imgui.Vec2
	round_trip   []imgui.Vec2
	round_plot   []plot.Point
	selected     bool
	selection    plot.Rect
	limits       plot.Rect
	cancel       bool
}

fn util_ui(mut p UtilProbe) testing.UiFn {
	return fn [mut p] (mut h testing.Harness) {
		if plot.begin_plot('util', size: imgui.vec2(600, 400), flags: .no_legend) {
			plot.setup_axes_limits(0, 10, 0, 10)
			plot.plot_line('l', [1.0, 2])
			p.hovered = plot.is_plot_hovered()
			p.axis_hovered = plot.is_axis_hovered(.x1)
			p.mouse = plot.plot_mouse_pos()
			p.mouse_pix = imgui.Vec2.from_c(imgui.io().MousePos)
			p.pos = plot.plot_pos()
			p.size = plot.plot_size()
			q := plot.point(2.5, 7.5)
			pix := plot.plot_to_pixels(q)
			p.round_plot = [plot.pixels_to_plot(pix), plot.pixels_to_plot_f32(pix.x, pix.y)]
			p.round_trip = [
				plot.plot_to_pixels_f64(2.5, 7.5, x_axis: .x1, y_axis: .y1),
				pix,
			]
			p.selected = plot.is_plot_selected()
			p.selection = plot.plot_selection()
			p.limits = plot.plot_limits()
			if p.cancel {
				plot.cancel_plot_selection()
				p.cancel = false
			}
			plot.end_plot()
		}
	}
}

fn test_hover_conversions_and_selection() {
	mut e := new_env()
	defer {
		e.free()
	}
	mut p := &UtilProbe{}
	ui := util_ui(mut p)
	e.h.frame(ui)
	assert !p.hovered
	assert p.size.x > 500 && p.size.y > 300
	assert close_vec2(p.round_trip[0], p.round_trip[1], 0.01)
	assert close(p.round_plot[0].x, 2.5, 0.05) && close(p.round_plot[0].y, 7.5, 0.05)
	assert close(p.round_plot[1].x, 2.5, 0.05) && close(p.round_plot[1].y, 7.5, 0.05)
	center := p.pos + imgui.vec2(p.size.x / 2, p.size.y / 2)
	// Dear ImGui reports an item as hovered from the second frame over it
	hover(mut e.h, center, ui)
	assert p.hovered && !p.axis_hovered
	assert close(p.mouse.x, 5, 0.05) && close(p.mouse.y, 5, 0.05), '${p.mouse}'
	// below the plot area: the x axis
	hover(mut e.h, imgui.vec2(center.x, p.pos.y + p.size.y + 8), ui)
	assert p.axis_hovered && !p.hovered
	// box selection with the right button, from plot (2, 8) to (6, 4)
	from := plot_pix(p, 2, 8)
	to := plot_pix(p, 6, 4)
	hover(mut e.h, from, ui)
	e.h.mouse_down(.right)
	e.h.frame(ui)
	e.h.mouse_move(to)
	e.h.frame(ui)
	e.h.frame(ui)
	assert p.selected
	assert close(p.selection.x.min, 2, 0.05) && close(p.selection.x.max, 6, 0.05), '${p.selection}'
	assert close(p.selection.y.min, 4, 0.05) && close(p.selection.y.max, 8, 0.05), '${p.selection}'
	// cancelled: releasing the button no longer zooms
	p.cancel = true
	e.h.frame(ui)
	e.h.frame(ui)
	assert !p.selected
	e.h.mouse_up(.right)
	e.h.frame(ui)
	e.h.frame(ui)
	assert p.limits == plot.rect(0, 10, 0, 10)
	// a selection that is released zooms to it
	drag(mut e.h, from, to, ui, button: .right)
	e.h.frame(ui)
	assert close(p.limits.x.min, 2, 0.05) && close(p.limits.x.max, 6, 0.05), '${p.limits}'
}

fn plot_pix(p &UtilProbe, x f64, y f64) imgui.Vec2 {
	return imgui.vec2(f32(p.pos.x + p.size.x * x / 10), f32(p.pos.y + p.size.y * (1 - y / 10)))
}

// ---- legend

struct LegendProbe {
mut:
	entry      map[string]imgui.Vec2
	shown      map[string]bool
	hovered    bool
	popup      int
	hidden_set bool = true
}

fn legend_ui(mut p LegendProbe) testing.UiFn {
	return fn [mut p] (mut h testing.Harness) {
		if plot.begin_plot('legend', size: imgui.vec2(600, 400)) {
			plot.plot_line('a', [1.0, 2])
			if plot.begin_legend_popup('a') {
				p.popup++
				imgui.text('options of a')
				plot.end_legend_popup()
			}
			plot.plot_line('b', [2.0, 1])
			plot.hide_next_item(hidden: p.hidden_set, cond: .always)
			plot.plot_line('c', [3.0, 1])
			p.hovered = plot.is_legend_entry_hovered('a')
			for i, l in ['a', 'b', 'c'] {
				if it := item(l) {
					p.entry[l] = legend_entry(i)
					p.shown[l] = it.Show
				}
			}
			plot.end_plot()
		}
	}
}

fn test_legend() {
	mut e := new_env()
	defer {
		e.free()
	}
	mut p := &LegendProbe{}
	ui := legend_ui(mut p)
	e.h.run(2, ui)
	assert p.shown['a'] && p.shown['b'] && !p.shown['c']
	assert !p.hovered
	hover(mut e.h, p.entry['a'], ui)
	assert p.hovered
	// a click on a legend entry hides the item, a second one shows it again
	click(mut e.h, p.entry['a'], ui)
	assert !p.shown['a'] && p.shown['b']
	click(mut e.h, p.entry['a'], ui)
	assert p.shown['a']
	// a right click opens the entry's popup
	assert p.popup == 0
	click(mut e.h, p.entry['a'], ui, button: .right)
	e.h.frame(ui)
	assert p.popup > 0
	p.hidden_set = false
	e.h.frame(ui)
	assert p.shown['c']
}

// ---- drag and drop

struct DndProbe {
mut:
	value   int = 42
	entry   imgui.Vec2
	center  imgui.Vec2
	x_axis  imgui.Vec2
	y_axis  imgui.Vec2
	legend  imgui.Vec2
	source  map[string]int
	target  map[string]int
	dropped map[string]int
}

fn accept(mut p DndProbe, name string) {
	p.target[name]++
	payload := C.igAcceptDragDropPayload(c'V_INT', unsafe { imgui.DragDropFlags(0) })
	if payload != unsafe { nil } {
		p.dropped[name] = unsafe { *&int(payload.Data) }
	}
}

fn dnd_ui(mut p DndProbe) testing.UiFn {
	return fn [mut p] (mut h testing.Harness) {
		if plot.begin_plot('dnd', size: imgui.vec2(600, 400)) {
			plot.plot_line('a', [1.0, 2])
			if plot.begin_drag_drop_source_item('a') {
				p.source['item']++
				C.igSetDragDropPayload(c'V_INT', &p.value, sizeof(int), imgui.Cond.always)
				plot.end_drag_drop_source()
			}
			if plot.begin_drag_drop_source_plot() {
				p.source['plot']++
				C.igSetDragDropPayload(c'V_INT', &p.value, sizeof(int), imgui.Cond.always)
				plot.end_drag_drop_source()
			}
			if plot.begin_drag_drop_source_axis(.y1) {
				p.source['axis']++
				C.igSetDragDropPayload(c'V_INT', &p.value, sizeof(int), imgui.Cond.always)
				plot.end_drag_drop_source()
			}
			if plot.begin_drag_drop_target_plot() {
				accept(mut p, 'plot')
				plot.end_drag_drop_target()
			}
			if plot.begin_drag_drop_target_axis(.x1) {
				accept(mut p, 'axis')
				plot.end_drag_drop_target()
			}
			if plot.begin_drag_drop_target_legend() {
				accept(mut p, 'legend')
				plot.end_drag_drop_target()
			}
			p.entry = legend_entry(0)
			pos, size := plot.plot_pos(), plot.plot_size()
			p.center = pos + imgui.vec2(size.x / 2, size.y / 2)
			p.x_axis = imgui.vec2(p.center.x, pos.y + size.y + 8)
			p.y_axis = imgui.vec2(pos.x - 8, p.center.y)
			p.legend = p.entry
			plot.end_plot()
		}
	}
}

fn test_drag_and_drop() {
	mut e := new_env()
	defer {
		e.free()
	}
	mut p := &DndProbe{}
	ui := dnd_ui(mut p)
	e.h.run(2, ui)
	// a legend entry dropped on the plot area, then on the x axis
	drag(mut e.h, p.entry, p.center, ui)
	assert p.source['item'] > 0 && p.target['plot'] > 0
	assert p.dropped['plot'] == 42
	drag(mut e.h, p.entry, p.x_axis, ui)
	assert p.dropped['axis'] == 42
	// the plot area and the y axis are sources while Ctrl is held
	p.value = 7
	e.h.key_down(.mod_ctrl)
	drag(mut e.h, p.center, p.legend, ui)
	assert p.source['plot'] > 0
	assert p.dropped['legend'] == 7, '${p.target} ${p.dropped}'
	drag(mut e.h, p.y_axis, p.center, ui)
	e.h.key_up(.mod_ctrl)
	e.h.frame(ui)
	assert p.source['axis'] > 0, '${p.source}'
}

// ---- styling

struct StyleProbe {
mut:
	pushed_color imgui.Vec4
	pushed_u32   imgui.Vec4
	pushed_var   f32
	pushed_int   f32
	pushed_vec2  imgui.Vec2
	markers      []plot.Marker
	item_color   imgui.Vec4
	colormap     []imgui.Vec4
	draw_list    bool
	clip_min     imgui.Vec2
	plot_pos     imgui.Vec2
	slider       bool
	slider_t     f32 = 0.5
	slider_col   imgui.Vec4
	button       bool
	selectors    int
	current_name string
	editor_h     f32
}

fn test_style_colors_and_vars() {
	mut e := new_env()
	defer {
		e.free()
	}
	mut s := plot.style()
	frame_bg := int(plot.Col.frame_bg)
	assert s.Colors[frame_bg].w == -1 // auto by default
	plot.style_colors_dark()
	assert s.Colors[frame_bg].w != -1
	plot.style_colors_auto()
	assert s.Colors[frame_bg].w == -1
	plot.style_colors_light()
	light := imgui.Vec4.from_c(s.Colors[int(plot.Col.plot_bg)])
	plot.style_colors_classic()
	assert imgui.Vec4.from_c(s.Colors[int(plot.Col.plot_bg)]) != light
	mut other := *s
	plot.style_colors_dark(dst: &other)
	assert other.Colors[frame_bg].w != -1
	plot.style_colors_auto(dst: &other)
	assert other.Colors[frame_bg].w == -1
	plot.style_colors_auto()
	// default_style: ImPlot's defaults, whatever the current style is
	s.PlotDefaultSize = C.ImVec2_c{123, 45}
	s.Colors[frame_bg] = red.c()
	def := plot.default_style()
	assert imgui.Vec2.from_c(def.PlotDefaultSize) == imgui.vec2(400, 300)
	assert imgui.Vec2.from_c(def.PlotPadding) == imgui.vec2(10, 10)
	assert def.PlotBorderSize == 1 && def.Colormap == .deep && def.Colors[frame_bg].w == -1
	unsafe {
		*s = def
	}
	assert imgui.Vec2.from_c(s.PlotDefaultSize) == imgui.vec2(400, 300)
	assert s.Colors[frame_bg].w == -1
	assert plot.style_color_name(.frame_bg) == 'FrameBg'
	assert plot.marker_name(.circle) == 'Circle'
	mut p := &StyleProbe{}
	ui := fn [mut p] (mut h testing.Harness) {
		st := plot.style()
		plot.push_style_color(.plot_bg, red)
		plot.push_style_color_u32(.frame_bg, green.u32())
		p.pushed_color = imgui.Vec4.from_c(st.Colors[int(plot.Col.plot_bg)])
		p.pushed_u32 = imgui.Vec4.from_c(st.Colors[int(plot.Col.frame_bg)])
		plot.push_style_var(.plot_border_size, 3)
		plot.push_style_var_int(.minor_alpha, 1)
		plot.push_style_var_vec2(.plot_padding, imgui.vec2(20, 30))
		p.pushed_var = st.PlotBorderSize
		p.pushed_int = st.MinorAlpha
		p.pushed_vec2 = imgui.Vec2.from_c(st.PlotPadding)
		if plot.begin_plot('style', size: imgui.vec2(400, 300)) {
			p.markers = [plot.next_marker(), plot.next_marker()]
			plot.plot_line('l', [1.0, 2], line_color: red)
			p.item_color = plot.last_item_color()
			dl := plot.plot_draw_list()
			p.draw_list = dl != unsafe { nil }
			plot.push_plot_clip_rect(expand: 0)
			p.clip_min = imgui.Vec2.from_c(C.ImDrawList_GetClipRectMin(dl))
			p.plot_pos = plot.plot_pos()
			plot.pop_plot_clip_rect()
			plot.end_plot()
		}
		plot.pop_style_var(count: 3)
		plot.pop_style_color(count: 2)
	}
	e.h.run(2, ui)
	assert p.pushed_color == red
	assert p.pushed_u32 == green
	assert p.pushed_var == 3 && p.pushed_int == 1 && p.pushed_vec2 == imgui.vec2(20, 30)
	// popped again
	assert s.Colors[int(plot.Col.plot_bg)].w == -1 && s.PlotBorderSize == 1
	assert int(p.markers[1]) == (int(p.markers[0]) + 1) % int(plot.Marker.count)
	assert p.item_color == red
	assert p.draw_list
	assert close_vec2(p.clip_min, p.plot_pos, 1)
}

fn test_colormaps() {
	mut e := new_env()
	defer {
		e.free()
	}
	n := plot.colormap_count()
	assert n >= 16
	assert plot.colormap_name(.viridis) == 'Viridis'
	// colormap_auto names the current colormap; other negative values name none
	assert plot.colormap_name(plot.colormap_auto) == 'Deep'
	for v in [i32(-2), 1000] {
		assert plot.colormap_name(unsafe { plot.Colormap(v) }) == '', '${v}'
	}
	assert plot.colormap_index('Jet') == .jet
	assert plot.colormap_index('no such colormap') == plot.colormap_auto
	mine := plot.add_colormap('mine', [red, green, blue])
	assert int(mine) == n && plot.colormap_count() == n + 1
	assert plot.colormap_name(mine) == 'mine' && plot.colormap_index('mine') == mine
	assert plot.colormap_size(cmap: mine) == 3
	assert plot.colormap_color(1, cmap: mine) == green
	assert plot.colormap_color(4, cmap: mine) == green // modulo the size
	packed := plot.add_colormap_u32('packed', [red.u32(), blue.u32()], qual: false)
	assert plot.colormap_size(cmap: packed) == 2
	assert plot.sample_colormap(0, cmap: packed) == red
	assert plot.sample_colormap(1, cmap: packed) == blue
	assert plot.colormap_size() == 10 // the default colormap, Deep
	mut p := &StyleProbe{}
	ui := fn [mut p, mine] (mut h testing.Harness) {
		plot.push_colormap(mine)
		p.current_name = plot.colormap_name(plot.colormap_auto)
		if plot.begin_plot('cmap', size: imgui.vec2(300, 200)) {
			p.colormap = [plot.next_colormap_color(), plot.next_colormap_color(),
				plot.sample_colormap(0)]
			plot.end_plot()
		}
		plot.pop_colormap()
		plot.push_colormap_by_name('mine')
		plot.colormap_scale('scale', 0, 10, size: imgui.vec2(80, 200), format: '%.1f')
		h.record('scale')
		changed, col := plot.colormap_slider('t', &p.slider_t, format: '%.2f')
		if changed {
			p.slider = true
		}
		p.slider_col = col
		h.record('slider')
		if plot.colormap_button('button', size: imgui.vec2(120, 30)) {
			p.button = true
		}
		h.record('button')
		plot.item_icon(red)
		h.record('icon')
		plot.item_icon_u32(green.u32())
		h.record('icon_u32')
		plot.colormap_icon(mine)
		h.record('colormap_icon')
		plot.pop_colormap(count: 1)
		plot.bust_color_cache()
		plot.bust_color_cache(plot_title_id: 'cmap')
	}
	e.h.run(2, ui)
	assert p.colormap == [red, green, red]
	assert p.current_name == 'mine'
	assert e.h.item('scale').size().y == 200
	line := imgui.text_line_height()
	for name in ['icon', 'icon_u32', 'colormap_icon'] {
		sz := e.h.item(name).size()
		assert sz.y == line && sz.x > 0 && sz.x <= line, '${name} ${sz}'
	}
	assert p.slider_col == plot.sample_colormap(0.5, cmap: mine)
	e.h.click_item('button', ui)
	assert p.button
	// a click on the slider's left end moves t to 0
	r := e.h.item('slider')
	e.h.click(imgui.vec2(r.min.x + 2, (r.min.y + r.max.y) / 2), ui)
	assert p.slider && p.slider_t < 0.1, '${p.slider_t}'
	assert p.slider_col == plot.sample_colormap(p.slider_t, cmap: mine)
}

fn test_input_map() {
	mut e := new_env()
	defer {
		e.free()
	}
	m := plot.input_map()
	assert m.Pan == .left && m.Select == .right
	plot.map_input_reverse()
	assert m.Pan == .right && m.Select == .left
	plot.map_input_default()
	assert m.Pan == .left
	mut other := *m
	plot.map_input_reverse(dst: &other)
	assert other.Pan == .right && m.Pan == .left
	plot.map_input_default(dst: &other)
	assert other.Pan == .left
}

struct Windows {
mut:
	metrics bool = true
	demo    bool = true
}

fn test_tool_windows() {
	mut e := new_env()
	defer {
		e.free()
	}
	mut p := &StyleProbe{}
	mut open := &Windows{}
	ui := fn [mut p, mut open] (mut h testing.Harness) {
		if plot.show_style_selector('style') {
			p.selectors++
		}
		if plot.show_colormap_selector('colormap') {
			p.selectors++
		}
		if plot.show_input_map_selector('input') {
			p.selectors++
		}
		y0 := imgui.cursor_pos().y
		plot.show_style_editor()
		p.editor_h = imgui.cursor_pos().y - y0
		def := plot.default_style()
		plot.show_style_editor(ref: &def)
		plot.show_user_guide()
		plot.show_metrics_window()
		plot.show_metrics_window_closable(&open.metrics)
		plot.show_demo_window()
		plot.show_demo_window_closable(&open.demo)
	}
	e.h.run(3, ui)
	assert p.selectors == 0
	assert C.igFindWindowByName(c'ImPlot Demo') != unsafe { nil }
	assert C.igFindWindowByName(c'ImPlot Metrics') != unsafe { nil }
	assert open.metrics && open.demo
	// the editor drew its widgets into the window
	assert p.editor_h > 100, '${p.editor_h}'
}

// show_metrics_window_closable and show_demo_window_closable: their close buttons set
// `open` to false.
fn test_tool_windows_close() {
	mut e := new_env()
	defer {
		e.free()
	}
	mut open := &Windows{}
	// the metrics window appears last, on top of the demo window
	ui := fn [mut open] (mut h testing.Harness) {
		if open.demo {
			plot.show_demo_window_closable(&open.demo)
		}
		if open.metrics {
			plot.show_metrics_window_closable(&open.metrics)
		}
	}
	e.h.run(2, ui)
	click(mut e.h, close_button(c'ImPlot Metrics'), ui)
	assert !open.metrics && open.demo
	click(mut e.h, close_button(c'ImPlot Demo'), ui)
	assert !open.demo
}

// close_button is the centre of the close button of window `name`, at the right end of
// its title bar.
fn close_button(name &char) imgui.Vec2 {
	w := C.igFindWindowByName(name)
	assert w != unsafe { nil }
	pos := imgui.Vec2.from_c(w.Pos)
	size := imgui.Vec2.from_c(w.Size)
	st := imgui.style()
	fs := imgui.font_size()
	return imgui.vec2(pos.x + size.x - st.FramePadding.x - fs / 2, pos.y + st.FramePadding.y +
		fs / 2)
}
