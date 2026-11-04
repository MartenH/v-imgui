// V compiles this module without warnings: every program and test of the repository
// passes V's checker with -W (warnings are errors), so the module's own test output is
// free of them and a later V that turns one into an error does not break the build.
module main

import os

const root = os.real_path(os.join_path(os.dir(@FILE), '..'))
const work = os.join_path(root, 'build', 'warnings-test')

struct Check {
	target string
	code   int
	output string
}

// check runs V's checker (no C compilation) with warnings as errors on `target`, with
// this checkout as module `imgui` (the module path that `make` creates, see setup).
fn check(target string) Check {
	res := os.exec([@VEXE, '-cc', 'gcc', '-W', '-check', target])
	return Check{
		target: target
		code:   res.exit_code
		output: res.output
	}
}

// targets returns every V program and test of the repository: the examples, the tests,
// the tools and their tests (together they import all of imgui, imgui.plot and
// imgui.testing).
fn targets() []string {
	mut out := []string{}
	for name in os.ls(os.join_path(root, 'examples')) or { panic(err) } {
		out << os.join_path(root, 'examples', name)
	}
	for name in os.ls(os.join_path(root, 'tests')) or { panic(err) } {
		path := os.join_path(root, 'tests', name)
		if name.ends_with('_test.v') || os.is_dir(path) {
			out << path
		}
	}
	out << os.join_path(root, 'tools', 'gen')
	out << os.join_path(root, 'tools', 'coverage')
	out << os.join_path(root, 'tools', 'coverage', 'coverage_test.v')
	out << os.join_path(root, 'tools', 'coverage', 'defaults_test.v')
	out.sort()
	return out
}

// module_path returns the private module path that `make` made, whose `imgui` is this
// checkout: VMODULES as make sets it, build/vmodules, or on Windows a directory of it.
fn module_path() string {
	mut cands := []string{}
	if env := os.getenv_opt('VMODULES') {
		cands << env
	}
	b := os.join_path(root, 'build', 'vmodules')
	cands << b
	for d in os.ls(b) or { []string{} } {
		cands << os.join_path(b, d)
	}
	for c in cands {
		link := os.join_path(c, 'imgui')
		if os.exists(link) && os.real_path(link) == root {
			return c
		}
	}
	panic('no module path with this checkout as `imgui` (${b}): run `make`')
}

fn setup() {
	os.setenv('VMODULES', module_path(), true)
	os.setenv('V_MACOS_V3_NO_FALLBACK', '1', true)
}

// The check fails on a warning: a voidptr cast outside `unsafe` (the warning that
// context.v once had) is an error with -W.
fn test_the_check_finds_a_warning() {
	setup()
	os.mkdir_all(work) or { panic(err) }
	bad := os.join_path(work, 'warns.v')
	os.write_file(bad, 'fn main() {\n\tp := voidptr(0)\n\tq := &char(p)\n\tprintln(q == unsafe { nil })\n}\n')!
	c := check(bad)
	assert c.code != 0, c.output
	assert c.output.contains('only allowed in `unsafe` code'), c.output
	good := os.join_path(work, 'clean.v')
	os.write_file(good, 'fn main() {\n\tp := voidptr(0)\n\tq := unsafe { &char(p) }\n\tprintln(q == unsafe { nil })\n}\n')!
	c2 := check(good)
	assert c2.code == 0, c2.output
}

fn test_every_program_and_test_checks_without_warnings() {
	setup()
	all := targets()
	assert all.len > 30
	mut threads := []thread Check{}
	for t in all {
		threads << spawn check(t)
	}
	failed := threads.wait().filter(it.code != 0).map('${it.target}:\n${it.output}')
	assert failed == [], failed.join('\n')
}
