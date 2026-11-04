// The argument checks of imgui.plot that end in a panic: tests/plot_checks/main.v is
// built once and run for each case, which must exit with the panic message (or, for
// the `_ok` cases, succeed).
module main

import os

const root = os.real_path(os.join_path(os.dir(@FILE), '..'))
const prog = build_checks()

fn build_checks() string {
	dir := os.join_path(root, 'build', 'plot-checks')
	os.mkdir_all(dir) or { panic(err) }
	exe := os.join_path(dir, 'plot_checks')
	os.setenv('V_MACOS_V3_NO_FALLBACK', '1', true)
	res := os.exec([@VEXE, '-cc', 'gcc', '-o', exe, os.join_path(root, 'tests', 'plot_checks')])
	assert res.exit_code == 0, res.output
	return exe
}

fn run_case(kind string) os.Result {
	return os.exec([prog, kind])
}

fn panics(kind string, msg string) {
	res := run_case(kind)
	assert res.exit_code != 0, '${kind}: no panic\n${res.output}'
	assert res.output.contains('V panic: imgui.plot: ${msg}'), '${kind}:\n${res.output}'
}

fn succeeds(kind string) {
	res := run_case(kind)
	assert res.exit_code == 0 && res.output.contains('ok ${kind}'), '${kind}:\n${res.output}'
}

fn test_bar_groups_bounds() {
	succeeds('bar_groups_ok')
	panics('bar_groups_short', 'plot_bar_groups needs 2 x 2 values, got 3')
	// a stride below the element size: without .stacked ImPlot reads item i from
	// values[i * group_count]
	panics('bar_groups_stride', 'plot_bar_groups needs 2 x 4 values, got 2')
	succeeds('bar_groups_stacked_ok')
}

fn test_subplots_checks() {
	succeeds('subplots_ok')
	panics('subplots_short_rows', 'begin_subplots: row_ratios has 1 entries for 2')
	panics('subplots_short_cols', 'begin_subplots: col_ratios has 1 entries for 2')
	panics('subplots_no_rows', 'begin_subplots needs rows > 0 and cols > 0, not 0 x 2')
}

fn test_spec_checks() {
	panics('per_point_short', 'Spec.line_colors has 2 entries for 3 points')
	panics('negative_stride', 'Spec.stride must be -1')
}
