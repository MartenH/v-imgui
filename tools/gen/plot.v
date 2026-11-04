module main

// The ImPlot binding (module imgui.plot, generated into plot/) from cimplot, which is
// generated against cimgui: its C declarations use cimgui's C-mode types (ImVec2_c,
// ImDrawList, ImGuiMouseButton, ...). See use_base for how they are shared.
//
// - Enums: `ImPlot` is stripped (`ImPlotAxisFlags_` -> `plot.AxisFlags`,
//   `ImPlotFlags_` -> `plot.Flags`, `ImAxis_` -> `plot.Axis`).
// - Structs: cimplot renames the value types in C mode like cimgui does
//   (ImPlotPoint -> ImPlotPoint_c, ...); the layout test compares them with the C++ types.
// - Functions: every cimplot function, including the per-type instances of ImPlot's
//   templates (`ImPlot_PlotLine_FloatPtrInt`, `ImPlot_PlotLine_doublePtrInt`, ...).
const plot_target = Target{
	name:              'plot'
	vmod:              'plot'
	import_path:       'imgui.plot'
	qual:              'plot'
	src:               'cimplot'
	sub:               'implot'
	header:            'cimplot.h'
	dir:               'plot'
	cprefix:           'vimplot'
	enum_prefixes:     ['ImPlot', 'Im']
	c_suffixed:        ['ImPlotAxis', 'ImPlotDateTimeSpec', 'ImPlotPoint', 'ImPlotRange', 'ImPlotRect',
		'ImPlotSpec', 'ImPlotTick', 'ImPlotTime']
	value_coded_masks: []
	cpp_marker:        '#ifndef CIMGUI_DEFINE_ENUMS_AND_STRUCTS\ntypedef ImPlot::Formatter_Time_Data'
	version_line:      '//based on implot.h file version '
	cpp_includes:      ['implot.h', 'implot_internal.h', 'cimplot.h']
	flag_sample:       'plot.Flags.no_title'
	extra_typedefs:    {
		// cimplot.h: the getter that the *G plot functions take (the C side of ImPlotGetter)
		'ImPlotPoint_getter': 'void* (*)(void* data, int idx, ImPlotPoint_c* point);'
	}
}
