// coverage - measures how much of the public Dear ImGui and ImPlot APIs the idiomatic
// layer wraps and how much of the idiomatic layer the tests call.
//
// Usage: v run tools/coverage [repo_root] [--out DIR] [--defaults]
//
// Reads build/cimgui/generator/output/definitions.json and
// build/cimplot/generator/output/definitions.json (the public APIs), the hand-written
// .v files of module imgui and of module imgui.plot (plot/), their generated enums,
// tests/*.v, testing/*.v (imgui.testing), coverage/{groups,raw_only}/*.txt and
// coverage/defaults_allow.txt. Writes COVERAGE.md into DIR (default: the repo
// root; only when its content changed) and prints a report (see Analysis.report).
// With --defaults it also prints every argument the C++-defaults check classified
// (defaults.v), one per line. Exits with 1 when an input is invalid, a group is over a
// threshold or an argument breaks the defaults rule.
module main

import os

fn main() {
	mut args := os.args[1..].clone()
	mut out_dir := ''
	all_defaults := '--defaults' in args
	args = args.filter(it != '--defaults')
	i := args.index('--out')
	if i >= 0 {
		if i + 1 >= args.len {
			eprintln('usage: coverage [repo_root] [--out DIR] [--defaults]')
			exit(2)
		}
		out_dir = args[i + 1]
		args.delete_many(i, 2)
	}
	root := os.real_path(if args.len > 0 { args[0] } else { '.' })
	if out_dir == '' {
		out_dir = root
	}
	inp := read_inputs(root) or {
		eprintln('coverage: ${err}')
		exit(2)
	}
	a := analyze(inp)
	md := a.markdown()
	path := os.join_path(out_dir, 'COVERAGE.md')
	old := os.read_file(path) or { '' }
	if old != md {
		os.write_file(path, md) or {
			eprintln('coverage: ${err}')
			exit(2)
		}
		eprintln('coverage: wrote ${path}')
	}
	print(a.report())
	if all_defaults {
		for u in a.defaults {
			print(u.line_text())
		}
	}
	if a.errors.len > 0 || a.failures.len > 0 {
		exit(1)
	}
}

// read_inputs collects everything analyze() needs from a checkout.
fn read_inputs(root string) !Inputs {
	mut api := []ApiFn{}
	for src, a in {
		'cimgui':  Api.imgui
		'cimplot': Api.plot
	} {
		defs := os.join_path(root, 'build', src, 'generator', 'output', 'definitions.json')
		if !os.exists(defs) {
			return error('${defs} not found: run `make fetch`')
		}
		api << load_api(defs, a)!
	}
	is_module_file := fn (name string, src string) bool {
		return !name.starts_with('gen_') && !name.ends_with('_test.v')
	}
	return Inputs{
		api:            api
		module_files:   read_v_files(root, '', is_module_file)!
		plot_files:     read_v_files(root, 'plot', is_module_file)!
		struct_files:   struct_files(root)!
		test_files:     read_v_files(root, 'tests', fn (name string, src string) bool {
			return !src.starts_with('// Code generated')
		})!
		harness_files:  read_v_files(root, 'testing', fn (name string, src string) bool {
			return !name.ends_with('_test.v')
		})!
		groups:         read_txt_files(os.join_path(root, 'coverage', 'groups'))!
		raw_only:       read_txt_files(os.join_path(root, 'coverage', 'raw_only'))!
		enum_files:     enum_files(root)!
		defaults_allow: os.read_file(os.join_path(root, defaults_allow_path)) or { '' }
		pin:            pin_text(root)
		plot_pin:       plot_pin_text(root)
	}
}

// struct_files returns the generated struct and C function declarations of both
// modules.
fn struct_files(root string) !map[string]string {
	mut out := map[string]string{}
	for path in ['gen_structs.c.v', 'gen_funcs.c.v', 'plot/gen_structs.c.v', 'plot/gen_funcs.c.v'] {
		full := os.join_path(root, path)
		if os.exists(full) {
			out[path] = os.read_file(full)!
		}
	}
	return out
}

// enum_files returns the generated enums of both modules.
fn enum_files(root string) !map[string]string {
	mut out := map[string]string{}
	for path in ['gen_enums.v', 'plot/gen_enums.v'] {
		full := os.join_path(root, path)
		if os.exists(full) {
			out[path] = os.read_file(full)!
		}
	}
	return out
}

fn read_v_files(root string, dir string, keep fn (name string, src string) bool) !map[string]string {
	mut out := map[string]string{}
	full := os.join_path(root, dir)
	if !os.is_dir(full) {
		return out
	}
	for name in os.ls(full)! {
		if !name.ends_with('.v') {
			continue
		}
		src := os.read_file(os.join_path(full, name))!
		if keep(name, src) {
			out[if dir == '' { name } else { '${dir}/${name}' }] = src
		}
	}
	return out
}

// read_txt_files maps <name> to the content of <dir>/<name>.txt.
fn read_txt_files(dir string) !map[string]string {
	mut out := map[string]string{}
	if !os.is_dir(dir) {
		return out
	}
	for name in os.ls(dir)! {
		if name.ends_with('.txt') {
			out[name.all_before_last('.txt')] = os.read_file(os.join_path(dir, name))!
		}
	}
	return out
}

// pin_text names the pinned cimgui and Dear ImGui, from scripts/fetch_cimgui.sh.
fn pin_text(root string) string {
	cimgui, imgui, note := read_pin(root, 'fetch_cimgui.sh', 'CIMGUI_REV=', 'IMGUI_REV=')
	return 'Pinned: Dear ImGui `${imgui}`${note} through cimgui `${cimgui}`'
}

// plot_pin_text names the pinned cimplot and ImPlot, from scripts/fetch_cimplot.sh.
fn plot_pin_text(root string) string {
	cimplot, implot, _ := read_pin(root, 'fetch_cimplot.sh', 'CIMPLOT_REV=', 'IMPLOT_REV=')
	return 'Pinned: ImPlot `${implot}` through cimplot `${cimplot}`'
}

// read_pin returns the wrapper and library revisions of a fetch script, and the
// comment after the library's.
fn read_pin(root string, script string, wrapper_var string, lib_var string) (string, string, string) {
	src := os.read_file(os.join_path(root, 'scripts', script)) or { return '', '', '' }
	mut wrapper := ''
	mut lib := ''
	mut note := ''
	for line in src.split_into_lines() {
		if line.starts_with(wrapper_var) {
			wrapper = line.all_after('=').all_before(' ')
		} else if line.starts_with(lib_var) {
			lib = line.all_after('=').all_before(' ')
			if line.contains('#') {
				note = ' (${line.all_after('#').trim_space()})'
			}
		}
	}
	return wrapper, lib, note
}
