// The raw ImPlot binding (module imgui.plot) at run time: an ImPlot context next to a
// headless Dear ImGui context, and frames with a plot and a line, through the generated
// C declarations only. A failed IM_ASSERT in ImPlot or Dear ImGui aborts the test, and
// ImPlot runs with the Dear ImGui configuration of build/libvimgui.a (a mismatch would
// corrupt the shared structs).
module main

import imgui
import imgui.plot
import imgui.testing

struct PlotProbe {
mut:
	began    int
	size     imgui.Vec2
	limits   C.ImPlotRect_c
	hovered  bool
	item_col imgui.Vec4
}

// default_spec returns ImPlotSpec's defaults (its C++ constructor) by value.
fn default_spec() C.ImPlotSpec_c {
	p := C.ImPlotSpec_ImPlotSpec()
	spec := *p
	C.ImPlotSpec_destroy(p)
	return spec
}

fn test_plot_line_frame() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	ctx := C.ImPlot_CreateContext()
	defer {
		C.ImPlot_DestroyContext(ctx)
	}
	assert ctx != unsafe { nil }
	assert C.ImPlot_GetCurrentContext() == ctx

	ys := []f32{len: 10, init: f32(index * index)}
	spec := default_spec()
	// ImPlotSpec's C++ defaults arrived through the C struct (the layout test checks it).
	assert spec.LineWeight == 1 && spec.MarkerSize == 4 && spec.Stride == -1
	assert spec.LineColors == unsafe { nil } && spec.Marker == .none
	mut p := &PlotProbe{}
	ui := fn [mut p, ys, spec] (mut h testing.Harness) {
		if C.ImPlot_BeginPlot(c'line plot', imgui.vec2(400, 300).c(), plot.Flags.no_legend) {
			p.began++
			C.ImPlot_PlotLine_FloatPtrInt(c'squares', ys.data, i32(ys.len), 1.0, 0.0,
				spec)
			p.item_col = imgui.Vec4.from_c(C.ImPlot_GetLastItemColor())
			p.size = imgui.Vec2.from_c(C.ImPlot_GetPlotSize())
			p.limits = C.ImPlot_GetPlotLimits(plot.Axis.x1, plot.Axis.y1)
			p.hovered = C.ImPlot_IsPlotHovered()
			C.ImPlot_EndPlot()
		}
		h.record('plot')
	}
	// The first frame fits the axes to the data; the second one reports the fit.
	h.run(2, ui)
	assert p.began == 2
	assert p.size.x > 100 && p.size.y > 100, '${p.size}'
	assert p.size.x <= 400 && p.size.y <= 300, '${p.size}'
	assert p.limits.X.Min <= 0 && p.limits.X.Max >= 9, '${p.limits.X.Min}..${p.limits.X.Max}'
	assert p.limits.Y.Min <= 0 && p.limits.Y.Max >= 81, '${p.limits.Y.Min}..${p.limits.Y.Max}'
	assert p.item_col.w > 0 // the line got a colour from the colormap
	assert !p.hovered
	r := h.item('plot')
	assert r.size().x == 400 && r.size().y == 300, '${r.size()}'
}
