// The coverage report (tools/coverage) of the committed tree: COVERAGE.md is current,
// every coverage/ input is valid, every group is within its thresholds (Dear ImGui's and
// ImPlot's), and README.md and PLAN.md quote its current figures. Needs the cimgui
// checkout (`make fetch`); fails without it.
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

// Every argument passed for a C++ parameter with a default is an option with that
// default, accepted by a rule, or allow-listed (coverage/defaults_allow.txt), in both
// modules; the allow-list has no stale line (an error above).
fn test_defaults_rule_has_no_violations() {
	if skip() {
		return
	}
	violations := run.report.filter(it.starts_with('defaults: '))
	assert violations == [], violations.join('\n')
	for prefix in ['defaults ', 'plot_defaults '] {
		lines := run.report.filter(it.starts_with(prefix))
		assert lines.len == 1, run.report.join('\n')
		f := lines[0].fields()
		// defaults N option N rule N allowed N violations N
		assert f.len == 10 && f[9] == '0', lines[0]
		assert f[1].int() > 100 && f[3].int() > f[7].int(), lines[0]
		assert f[1].int() == f[3].int() + f[5].int() + f[7].int(), lines[0]
	}
}

// figures returns the numbers of the report by line: 'total' -> {'total': 751, 'wrapped':
// 618, ...}, 'wrappers' -> {'wrappers': 636, 'exercised': 636}, 'group core' ->
// {'functions': 233, ...}.
fn figures(report []string) map[string]map[string]int {
	mut out := map[string]map[string]int{}
	for line in report {
		f := line.fields()
		if f.len < 2 {
			continue
		}
		mut key := f[0]
		mut i := 0
		if key == 'group' {
			key = 'group ${f[1]}'
			i = 2
		} else if key !in ['total', 'wrappers', 'plot_total', 'plot_wrappers'] {
			continue
		}
		mut m := map[string]int{}
		for i + 1 < f.len {
			m[f[i]] = f[i + 1].int()
			i += 2
		}
		out[key] = m.clone()
	}
	return out
}

// prose returns `doc` with every run of white space as one space, so that a phrase can
// be found however the markdown wraps it.
fn prose(doc string) string {
	return doc.fields().join(' ')
}

// table_cells returns the cells of the markdown table row of `doc` whose first cell
// starts with `first` (none: []).
fn table_cells(doc string, first string) []string {
	for line in doc.split_into_lines() {
		if line.starts_with('| ${first}') {
			return line.trim('|').split('|').map(it.trim_space())
		}
	}
	return []
}

// stale_figures returns the coverage figures in the prose of `doc` that are not current:
// a number before `wrapped`, `raw-only`, `public`/`cimgui`/`overloads` or `wrappers`
// (also `N of M wrappers`) that is none of the values `allowed` has for that word.
fn stale_figures(doc string, allowed map[string][]int) []string {
	words := prose(doc).split(' ').map(it.trim('(),.;:`*'))
	mut out := []string{}
	for i in 0 .. words.len - 1 {
		w := words[i]
		if w == '' || !w.bytes().all(it.is_digit()) {
			continue
		}
		mut next := words[i + 1]
		if next == 'of' && i + 3 < words.len && words[i + 3] == 'wrappers' {
			// `N of M wrappers`: both are wrapper counts
			next = 'wrappers'
			if words[i + 2].int() !in allowed[next] {
				out << '${words[i + 2]} ${next}'
			}
		}
		if next in ['public', 'cimgui'] {
			next = 'overloads'
		}
		if next in allowed && w.int() !in allowed[next] {
			out << '${w} ${next}'
		}
	}
	return out
}

fn test_stale_figures_finds_old_numbers() {
	allowed := {
		'wrapped':   [618, 412]
		'raw-only':  [133, 23]
		'overloads': [751, 435]
		'wrappers':  [636, 171]
	}
	assert stale_figures('all 751 public overloads, 618 wrapped and 133\nraw-only; all 636 wrappers, 171 of 171 wrappers tested',
		allowed) == []
	assert stale_figures('617 wrapped and 134\nraw-only, (751 cimgui overloads), all 631 wrappers, 170 of 171 wrappers',
		allowed) == ['617 wrapped', '134 raw-only', '631 wrappers', '170 wrappers']
	assert stale_figures('8 groups, 0 of 26 files changed', allowed) == []
}

// README.md and PLAN.md quote COVERAGE.md's figures by hand: they are the figures of
// the current report (the coverage summary of README.md, PLAN.md's results of M2 and
// M3), and no other coverage figure in their prose (or CONTRIBUTING.md's) is out of date.
fn test_readme_and_plan_quote_the_current_coverage() {
	if skip() {
		return
	}
	fig := figures(run.report)
	t := fig['total']
	w := fig['wrappers']
	pt := fig['plot_total']
	pw := fig['plot_wrappers']
	assert t.len > 0 && w.len > 0 && pt.len > 0 && pw.len > 0, run.report.join('\n')
	readme := os.read_file(os.join_path(root, 'README.md'))!
	plan := os.read_file(os.join_path(root, 'PLAN.md'))!
	contributing := os.read_file(os.join_path(root, 'CONTRIBUTING.md'))!

	// README.md: the coverage summary table
	for first, want in {
		'Dear ImGui (': [t['total'], t['wrapped'], t['raw_only'], t['missing'], w['exercised'],
			w['wrappers']]
		'ImPlot (':     [pt['plot_total'], pt['wrapped'], pt['raw_only'], pt['missing'],
			pw['exercised'], pw['plot_wrappers']]
	} {
		cells := table_cells(readme, first)
		assert cells.len == 6, 'README.md has no row `| ${first}`'
		got := '${cells[1]} ${cells[2]} ${cells[3]} ${cells[4]} ${cells[5]}'
		assert got == '${want[0]} ${want[1]} ${want[2]} ${want[3]} ${want[4]} of ${want[5]}', 'README.md, row `${first}`: run `make coverage` and update it'
	}

	// PLAN.md, M2: the result and its table (every Dear ImGui group)
	p := prose(plan)
	for phrase in [
		'all ${t['total']} public overloads are covered, ${t['wrapped']} wrapped and ${t['raw_only']} raw-only with a reason, ${t['missing']} missing; all ${w['wrappers']} wrappers are called by tests.',
		'the wrapper column adds up to more than ${w['wrappers']}.',
		'wraps all ${pt['plot_total']} public overloads (${pt['wrapped']} wrapped, ${pt['raw_only']} raw-only with reasons)',
		'the ImPlot part of COVERAGE.md has ${pt['plot_total']} overloads, ${pt['wrapped']} wrapped, ${pt['raw_only']} raw-only, ${pt['missing']} missing, and ${pw['exercised']} of ${pw['plot_wrappers']} wrappers tested',
	] {
		assert p.contains(phrase), 'PLAN.md does not say: ${phrase}'
	}
	m2 := plan.all_after('## M2').all_before('\n## ').all_after('| group | functions | wrapped |').all_before('\n\n')
	mut groups := 0
	for key, g in fig {
		if !key.starts_with('group ') || key == 'group plot' {
			continue
		}
		name := key.all_after('group ')
		cells := table_cells(m2, '${name} |')
		assert cells.len == 7, 'PLAN.md, M2: no row for group ${name}'
		got := cells[1..6].join(' ')
		assert got == '${g['functions']} ${g['wrapped']} ${g['raw_only']} ${g['missing']} ${g['wrappers']}', 'PLAN.md, M2, group ${name}: run `make coverage` and update it'
		groups++
	}
	assert groups == 9

	// no other figure in the prose is out of date
	allowed := {
		'wrapped':   [t['wrapped'], pt['wrapped']]
		'raw-only':  [t['raw_only'], pt['raw_only']]
		'overloads': [t['total'], pt['plot_total']]
		'wrappers':  [w['wrappers'], w['exercised'], pw['plot_wrappers'], pw['exercised']]
	}
	for name, doc in {
		'README.md':       readme
		'PLAN.md':         plan
		'CONTRIBUTING.md': contributing
	} {
		stale := stale_figures(doc, allowed)
		assert stale == [], '${name} quotes out-of-date coverage figures: ${stale}'
	}
}
