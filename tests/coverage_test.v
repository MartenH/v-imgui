// The coverage report (tools/coverage) of the committed tree: COVERAGE.md is current,
// every coverage/ input is valid, and every group is within its thresholds (Dear ImGui's
// and ImPlot's). Needs the cimgui checkout (`make fetch`); fails without it.
module main

import os

const root = os.real_path(os.join_path(os.dir(@FILE), '..'))
const work = os.join_path(root, 'build', 'coverage-test')
const have_cimgui = os.exists(os.join_path(root, 'build', 'cimgui', 'generator', 'output',
	'definitions.json'))
const run = run_coverage()

struct Run {
	exit_code int
	report    []string
	markdown  string
}

// run_coverage builds the tool and runs it on this checkout, writing COVERAGE.md into
// build/coverage-test/out (the committed one is left alone).
fn run_coverage() Run {
	if !have_cimgui {
		return Run{}
	}
	os.rmdir_all(work) or {}
	out := os.join_path(work, 'out')
	os.mkdir_all(out) or { panic(err) }
	tool := os.join_path(work, 'coverage')
	os.setenv('V_MACOS_V3_NO_FALLBACK', '1', true)
	build := os.exec([@VEXE, '-cc', 'gcc', '-o', tool, os.join_path(root, 'tools', 'coverage')])
	assert build.exit_code == 0, build.output
	res := os.exec([tool, root, '--out', out])
	return Run{
		exit_code: res.exit_code
		report:    res.output.split_into_lines()
		markdown:  os.read_file(os.join_path(out, 'COVERAGE.md')) or { '' }
	}
}

// skip is never true: the report needs the cimgui checkout, which the other tests need
// too (`make test` fetches it). Without it the test fails instead of passing silently.
fn skip() bool {
	assert have_cimgui, 'no cimgui checkout: run `make fetch`'
	return false
}

fn test_coverage_md_is_current() {
	if skip() {
		return
	}
	assert run.markdown != '', run.report.join('\n')
	assert run.markdown == os.read_file(os.join_path(root, 'COVERAGE.md'))!, 'COVERAGE.md is stale: run `make coverage`'
}

fn test_raw_only_and_group_files_are_valid() {
	if skip() {
		return
	}
	// unknown names, functions that are also wrapped, bad reasons, entries in another
	// group's file, functions owned twice
	errors := run.report.filter(it.starts_with('error: '))
	assert errors == [], errors.join('\n')
}

// Each group's missing functions and untested wrappers are at most its thresholds
// (coverage/groups/<group>.txt), and both are 0 for every group: the final state of
// PLAN.md (M2 for Dear ImGui, M3 for ImPlot).
fn test_groups_meet_their_thresholds() {
	if skip() {
		return
	}
	failures := run.report.filter(it.starts_with('threshold: '))
	assert failures == [], failures.join('\n')
	assert run.exit_code == 0, run.report.join('\n')
	groups := run.report.filter(it.starts_with('group '))
	assert groups.len == 10, run.report.join('\n')
	for g in groups {
		f := g.fields()
		v := fn [f] (key string) int {
			i := f.index(key)
			assert i > 0 && i + 1 < f.len, key
			return f[i + 1].int()
		}
		assert v('missing') <= v('max_missing'), g
		assert v('unexercised') <= v('max_unexercised'), g
		// every group is complete (PLAN.md, M2 and M3): nothing missing, every wrapper
		// tested, and the thresholds cannot be raised again
		assert v('missing') == 0, g
		assert v('unexercised') == 0, g
		assert v('max_missing') == 0, g
		assert v('max_unexercised') == 0, g
	}
	// every public function is counted once, Dear ImGui's and ImPlot's separately
	for prefix in ['total ', 'plot_total '] {
		total := run.report.filter(it.starts_with(prefix))[0].fields()
		assert total[1].int() == total[3].int() + total[5].int() + total[7].int()
		assert total[1].int() > 400, prefix
		assert total[7].int() == 0, 'missing: ${total}'
	}
	// every wrapper is called by a test
	for prefix in ['wrappers ', 'plot_wrappers '] {
		w := run.report.filter(it.starts_with(prefix))[0].fields()
		assert w[1].int() > 0 && w[1].int() == w[3].int(), w.join(' ')
	}
}
