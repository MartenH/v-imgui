module main

// The hand-maintained inputs of the coverage report, under coverage/:
//
//   groups/<group>.txt    the functions a group owns (see CONTRIBUTING.md) and its
//                         thresholds; core.txt holds only thresholds: core owns every
//                         Dear ImGui function no other group lists; plot.txt likewise
//                         for the ImPlot functions
//   raw_only/<group>.txt  public functions that deliberately have no idiomatic wrapper,
//                         one per line: `cimgui_name  reason`
//
// Lines starting with # and blank lines are ignored everywhere.

const core_group = 'core'

// plot_group owns every ImPlot function no other group lists.
const plot_group = 'plot'

// default_groups own the functions of their API that no other group lists, so their
// files hold only thresholds.
const default_groups = [core_group, plot_group]

// The reasons a function may be raw-only. `<fn>` is the hand-written pub fn that
// provides what the function does (its display name: `text`, `ListClipper.new`,
// `C.ImDrawList.add_line`).
const reason_help = {
	'printf':     'printf:<fn>   variadic with a format string; <fn> draws the same text unformatted'
	'va_list':    'va_list:<fn>  takes a va_list (V cannot make one); <fn> does the same'
	'overload':   'overload:<fn> another overload of the same C++ function is wrapped by <fn>, which does everything this one does'
	'template':   'template      a C++ template (ImVector<T>) that cimgui does not instantiate in C'
	'owned':      'owned         constructor or destructor of a struct that only Dear ImGui creates and frees (ImGuiIO, ImFont, ...)'
	'literal':    'literal       constructor or destructor of a value type V creates as a struct literal (Vec2{...})'
	'allocator':  "allocator     replaces or calls Dear ImGui's allocator; only for C/C++ hosts"
	'backend':    'backend       only for platform or renderer backends, which the host or C++ code provides'
	'deprecated': 'deprecated    kept by Dear ImGui for old code only'
	'other':      'other:<text>  anything else, explained in <text>'
}

struct RawOnly {
	name  string
	kind  string // printf, va_list, overload, template, ...
	arg   string // the <fn> or <text> after the colon
	file  string
	line  int
	group string
}

fn (r RawOnly) reason() string {
	return if r.arg == '' { r.kind } else { '${r.kind}:${r.arg}' }
}

struct Group {
mut:
	name            string
	max_missing     int = -1
	max_unexercised int = -1
	owns            []string
	file            string
}

// parse_group reads coverage/groups/<name>.txt:
//
//   max_missing 12
//   max_unexercised 0
//   igDragFloat2
//   ...
fn parse_group(name string, file string, src string, mut errors []string) Group {
	mut g := Group{
		name: name
		file: file
	}
	for n, raw in src.split_into_lines() {
		line := raw.all_before('#').trim_space()
		if line == '' {
			continue
		}
		f := line.fields()
		where := '${file}:${n + 1}'
		if f[0] in ['max_missing', 'max_unexercised'] {
			if f.len != 2 || !f[1].is_int() || f[1].int() < 0 {
				errors << '${where}: expected `${f[0]} <count>`'
				continue
			}
			if f[0] == 'max_missing' {
				g.max_missing = f[1].int()
			} else {
				g.max_unexercised = f[1].int()
			}
			continue
		}
		if f.len != 1 {
			errors << '${where}: expected one cimgui function name per line, got `${line}`'
			continue
		}
		if name in default_groups {
			errors << '${where}: ${name} owns every function no other group lists; do not list ${f[0]}'
			continue
		}
		g.owns << f[0]
	}
	if g.max_missing < 0 {
		errors << '${file}: no `max_missing <count>` line'
	}
	if g.max_unexercised < 0 {
		errors << '${file}: no `max_unexercised <count>` line'
	}
	return g
}

// parse_raw_only reads coverage/raw_only/<group>.txt.
fn parse_raw_only(group string, file string, src string, mut errors []string) []RawOnly {
	mut out := []RawOnly{}
	for n, raw in src.split_into_lines() {
		line := raw.trim_space()
		if line == '' || line.starts_with('#') {
			continue
		}
		where := '${file}:${n + 1}'
		name := line.fields()[0]
		reason := line[name.len..].trim_space()
		if reason == '' {
			errors << '${where}: ${name} has no reason (one of: ${reason_help.keys().join(', ')})'
			continue
		}
		kind := reason.all_before(':')
		arg := if reason.contains(':') { reason.all_after(':').trim_space() } else { '' }
		if kind !in reason_help {
			errors << '${where}: ${name}: unknown reason `${kind}` (one of: ${reason_help.keys().join(', ')})'
			continue
		}
		needs_arg := kind in ['printf', 'va_list', 'overload', 'other']
		if needs_arg && arg == '' {
			errors << '${where}: ${name}: `${kind}` needs an argument: ${reason_help[kind]}'
			continue
		}
		if !needs_arg && reason.contains(':') {
			errors << '${where}: ${name}: `${kind}` takes no argument'
			continue
		}
		if needs_arg && kind != 'other' && arg.contains(' ') {
			errors << '${where}: ${name}: `${kind}:` takes one function name, got `${arg}`'
			continue
		}
		out << RawOnly{
			name:  name
			kind:  kind
			arg:   arg
			file:  file
			line:  n + 1
			group: group
		}
	}
	return out
}
