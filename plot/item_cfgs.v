module plot

import imgui

// The option structs of the plot_* functions. Each embeds Spec (style, offset, stride,
// item_flags) and adds the function's own defaulted parameters and its flags, which
// are combined with Spec.item_flags.

@[params]
pub struct PlotLineCfg {
	Spec
pub:
	xscale f64 = 1 // x step between values
	xstart f64 // x of the first value
	flags  LineFlags
}

// PlotLineXyCfg is for plot_line_xy and plot_line_g.
@[params]
pub struct PlotLineXyCfg {
	Spec
pub:
	flags LineFlags
}

@[params]
pub struct PlotScatterCfg {
	Spec
pub:
	xscale f64 = 1 // x step between values
	xstart f64 // x of the first value
	flags  ScatterFlags
}

// PlotScatterXyCfg is for plot_scatter_xy and plot_scatter_g.
@[params]
pub struct PlotScatterXyCfg {
	Spec
pub:
	flags ScatterFlags
}

@[params]
pub struct PlotBubblesCfg {
	Spec
pub:
	xscale f64 = 1 // x step between values
	xstart f64 // x of the first value
	flags  BubblesFlags
}

@[params]
pub struct PlotBubblesXyCfg {
	Spec
pub:
	flags BubblesFlags
}

@[params]
pub struct PlotPolygonCfg {
	Spec
pub:
	flags PolygonFlags
}

@[params]
pub struct PlotStairsCfg {
	Spec
pub:
	xscale f64 = 1 // x step between values
	xstart f64 // x of the first value
	flags  StairsFlags
}

// PlotStairsXyCfg is for plot_stairs_xy and plot_stairs_g.
@[params]
pub struct PlotStairsXyCfg {
	Spec
pub:
	flags StairsFlags
}

@[params]
pub struct PlotShadedCfg {
	Spec
pub:
	yref   f64 // the other edge of the region; +-math.inf(1) for an infinite fill
	xscale f64 = 1 // x step between values
	xstart f64 // x of the first value
	flags  ShadedFlags
}

@[params]
pub struct PlotShadedXyCfg {
	Spec
pub:
	yref  f64 // the other edge of the region; +-math.inf(1) for an infinite fill
	flags ShadedFlags
}

// PlotShadedBetweenCfg is for plot_shaded_between and plot_shaded_g.
@[params]
pub struct PlotShadedBetweenCfg {
	Spec
pub:
	flags ShadedFlags
}

@[params]
pub struct PlotBarsCfg {
	Spec
pub:
	bar_size f64 = 0.67 // bar width in plot units
	shift    f64 // added to the x (or y, horizontal) of every bar
	flags    BarsFlags
}

// PlotBarsXyCfg is for plot_bars_xy and plot_bars_g.
@[params]
pub struct PlotBarsXyCfg {
	Spec
pub:
	flags BarsFlags
}

@[params]
pub struct PlotBarGroupsCfg {
	Spec
pub:
	group_size f64 = 0.67 // width of a group in plot units
	shift      f64 // added to the x (or y, horizontal) of every group
	flags      BarGroupsFlags
}

// PlotErrorBarsCfg is for plot_error_bars and plot_error_bars_neg_pos.
@[params]
pub struct PlotErrorBarsCfg {
	Spec
pub:
	flags ErrorBarsFlags
}

@[params]
pub struct PlotStemsCfg {
	Spec
pub:
	ref   f64 // y where the stems start
	scale f64 = 1 // x step between values
	start f64 // x of the first value
	flags StemsFlags
}

@[params]
pub struct PlotStemsXyCfg {
	Spec
pub:
	ref   f64 // y where the stems start
	flags StemsFlags
}

@[params]
pub struct PlotInfLinesCfg {
	Spec
pub:
	flags InfLinesFlags
}

@[params]
pub struct PlotPieChartCfg {
	Spec
pub:
	// label_fmt is the printf format of the slice labels, applied to one f64 ('': no
	// labels). Never from untrusted input.
	label_fmt string = '%.1f'
	angle0    f64    = 90 // angle of the first slice's start, in degrees
	flags     PieChartFlags
}

@[params]
pub struct PlotPieChartFormatterCfg {
	Spec
pub:
	fmt_data voidptr // passed to the formatter
	angle0   f64 = 90 // angle of the first slice's start, in degrees
	flags    PieChartFlags
}

@[params]
pub struct PlotHeatmapCfg {
	Spec
pub:
	scale_min f64 // the values mapped to the ends of the colormap; both 0: the data's range
	scale_max f64
	// label_fmt is the printf format of the cell labels, applied to one f64 ('': no
	// labels). Never from untrusted input.
	label_fmt  string = '%.1f'
	bounds_min Point // plot coordinates of the heatmap's corners
	bounds_max Point = Point{1, 1}
	flags      HeatmapFlags
}

@[params]
pub struct PlotHistogramCfg {
	Spec
pub:
	bins      int = int(Bin.sturges) // a bin count > 0, or a Bin method: int(plot.Bin.sqrt), ...
	bar_scale f64 = 1                // scale of the bar heights
	range     Range // the binned range; zero: the data's min..max
	flags     HistogramFlags
}

@[params]
pub struct PlotHistogram2dCfg {
	Spec
pub:
	x_bins int = int(Bin.sturges) // a bin count > 0, or a Bin method: int(plot.Bin.sqrt), ...
	y_bins int = int(Bin.sturges)
	range  Rect // the binned ranges; zero: the data's ranges
	flags  HistogramFlags
}

// PlotDigitalCfg is for plot_digital and plot_digital_g.
@[params]
pub struct PlotDigitalCfg {
	Spec
pub:
	flags DigitalFlags
}

@[params]
pub struct PlotImageCfg {
	Spec
pub:
	uv0      imgui.Vec2 // texture coordinates of bounds_min's corner (y down)
	uv1      imgui.Vec2 = imgui.Vec2{1, 1}
	tint_col imgui.Vec4 = imgui.Vec4{1, 1, 1, 1}
	flags    ImageFlags
}

@[params]
pub struct PlotTextCfg {
	Spec
pub:
	pix_offset imgui.Vec2 // offset in pixels
	flags      TextFlags
}

@[params]
pub struct PlotDummyCfg {
	Spec
pub:
	flags DummyFlags
}
