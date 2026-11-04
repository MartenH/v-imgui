// coverage - measures how much of the public Dear ImGui API the idiomatic layer wraps
// and how much of the idiomatic layer the tests call.
//
// Usage: v run tools/coverage [repo_root] [--out DIR]
//
// Reads build/cimgui/generator/output/definitions.json (the public API), the
// hand-written .v files of module imgui, tests/*.v, testing/*.v (imgui.testing) and
// coverage/{groups,raw_only}/*.txt. Writes COVERAGE.md into DIR (default: the repo
// root; only when its content changed) and prints a report (see Analysis.report).
// Exits with 1 when an input is invalid or a group is over a threshold.
module main

import os

fn main() {
	mut args := os.args[1..].clone()
	mut out_dir := ''
	i := args.index('--out')
	if i >= 0 {
		if i + 1 >= args.len {
			eprintln('usage: coverage [repo_root] [--out DIR]')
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
	if a.errors.len > 0 || a.failures.len > 0 {
		exit(1)
	}
}

// read_inputs collects everything analyze() needs from a checkout.
fn read_inputs(root string) !Inputs {
	defs := os.join_path(root, 'build', 'cimgui', 'generator', 'output', 'definitions.json')
	if !os.exists(defs) {
		return error('${defs} not found: run `make fetch`')
	}
	return Inputs{
		api:           load_api(defs)!
		module_files:  read_v_files(root, '', fn (name string, src string) bool {
			return !name.starts_with('gen_') && !name.ends_with('_test.v')
		})!
		test_files:    read_v_files(root, 'tests', fn (name string, src string) bool {
			return !src.starts_with('// Code generated')
		})!
		harness_files: read_v_files(root, 'testing', fn (name string, src string) bool {
			return !name.ends_with('_test.v')
		})!
		groups:        read_txt_files(os.join_path(root, 'coverage', 'groups'))!
		raw_only:      read_txt_files(os.join_path(root, 'coverage', 'raw_only'))!
		pin:           pin_text(root)
	}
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
	src := os.read_file(os.join_path(root, 'scripts', 'fetch_cimgui.sh')) or { return 'cimgui' }
	mut cimgui := ''
	mut imgui := ''
	mut note := ''
	for line in src.split_into_lines() {
		if line.starts_with('CIMGUI_REV=') {
			cimgui = line.all_after('=').all_before(' ')
		} else if line.starts_with('IMGUI_REV=') {
			imgui = line.all_after('=').all_before(' ')
			if line.contains('#') {
				note = ' (${line.all_after('#').trim_space()})'
			}
		}
	}
	return 'Pinned: Dear ImGui `${imgui}`${note} through cimgui `${cimgui}`'
}
