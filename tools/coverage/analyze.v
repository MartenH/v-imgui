module main

// Classifies every public function as wrapped, raw-only or missing, and every wrapper
// as exercised by a test or not.

struct Inputs {
	api []ApiFn
	// hand-written files of module imgui (not gen_*), path -> source
	module_files map[string]string
	// hand-written files of module imgui.plot (plot/, not gen_*), path -> source
	plot_files map[string]string
	// tests/*.v that are not generated, path -> source
	test_files map[string]string
	// testing/*.v (module imgui.testing, the test harness), path -> source
	harness_files map[string]string
	// coverage/groups/<group>.txt and coverage/raw_only/<group>.txt, group -> source
	groups   map[string]string
	raw_only map[string]string
	pin      string // what the report was made from, for its header
	plot_pin string // the same for ImPlot
}

enum Status {
	missing
	wrapped
	raw_only
}

struct Wrapper {
	api       Api    // the module it is in: imgui or imgui.plot
	name      string // display name of the pub fn
	file      string
	line      int
	wraps     []string // public functions it calls, directly or through private helpers
	exercised bool
}

struct GroupStats {
mut:
	name            string
	file            string
	functions       int
	wrapped         int
	raw_only        int
	missing         int
	max_missing     int
	wrappers        int
	unexercised     int
	max_unexercised int
}

struct Analysis {
mut:
	api       []ApiFn
	status    map[string]Status
	wrappers  map[string][]string // public function -> wrapper names
	raw       map[string]RawOnly
	owner     map[string]string // public function -> group
	wrapper   []Wrapper
	groups    []GroupStats
	errors    []string // invalid inputs (raw-only and group files)
	failures  []string // thresholds not met
	notes     []string // thresholds that can be lowered
	pin       string
	plot_pin  string
	exercised map[string]bool // every imgui pub fn a test calls
	// every imgui.plot pub fn a test calls
	plot_exercised map[string]bool
}

fn group_path(group string) string {
	return 'coverage/groups/${group}.txt'
}

fn raw_only_path(group string) string {
	return 'coverage/raw_only/${group}.txt'
}

fn analyze(inp Inputs) Analysis {
	mut a := Analysis{
		api:      inp.api
		pin:      inp.pin
		plot_pin: inp.plot_pin
	}
	api_by_name := index_api(inp.api)

	// 1. Module functions and what each pub fn calls, through private helpers.
	mx := FnIndex.new(parse_files(inp.module_files))
	px := FnIndex.new(parse_files(inp.plot_files))
	for api in [Api.imgui, Api.plot] {
		idx := if api == .plot { px } else { mx }
		for i, f in idx.fns {
			if !f.is_pub {
				continue
			}
			mut seen := map[int]bool{}
			mut calls := map[string]bool{}
			collect_c_refs(idx, i, mut seen, mut calls)
			mut wraps := calls.keys().filter(it in api_by_name)
			if wraps.len == 0 {
				continue
			}
			wraps.sort()
			for w in wraps {
				a.wrappers[w] << f.name
			}
			a.wrapper << Wrapper{
				api:   api
				name:  f.name
				file:  f.file
				line:  f.line
				wraps: wraps
			}
		}
	}
	for _, mut names in a.wrappers {
		names.sort()
	}

	// 2. Which pub fns the tests call (directly or through imgui.testing).
	a.exercised, a.plot_exercised = exercised_fns(mx, px, inp.test_files, inp.harness_files)
	for mut w in a.wrapper {
		w = Wrapper{
			...w
			exercised: if w.api == .plot {
				w.name in a.plot_exercised
			} else {
				w.name in a.exercised
			}
		}
	}

	// 3. Groups and raw-only entries.
	mut groups := map[string]Group{}
	for dg in default_groups {
		if dg !in inp.groups && inp.api.any(it.api.default_group() == dg) {
			a.errors << '${group_path(dg)}: missing (it holds the thresholds of the ${dg} group)'
		}
	}
	for name in sorted_keys(inp.groups) {
		g := parse_group(name, group_path(name), inp.groups[name], mut a.errors)
		for fname in g.owns {
			if fname !in api_by_name {
				a.errors << '${g.file}: ${fname} is not a public function'
				continue
			}
			if prev := a.owner[fname] {
				a.errors << '${g.file}: ${fname} is already owned by group ${prev}'
				continue
			}
			a.owner[fname] = name
		}
		groups[name] = g
	}
	for f in inp.api {
		if f.name !in a.owner {
			a.owner[f.name] = f.api.default_group()
		}
	}
	for group in sorted_keys(inp.raw_only) {
		file := raw_only_path(group)
		if group !in inp.groups && group !in default_groups {
			a.errors << '${file}: there is no group `${group}` (${group_path(group)})'
			continue
		}
		for r in parse_raw_only(group, file, inp.raw_only[group], mut a.errors) {
			where := '${r.file}:${r.line}'
			f := api_by_name[r.name] or {
				a.errors << '${where}: ${r.name} is not a public function'
				continue
			}
			if prev := a.raw[r.name] {
				a.errors << '${where}: ${r.name} is already listed in ${prev.file}:${prev.line}'
				continue
			}
			if a.owner[r.name] != group {
				a.errors << '${where}: ${r.name} belongs to group ${a.owner[r.name]}: list it in ${raw_only_path(a.owner[r.name])}'
				continue
			}
			if ws := a.wrappers[r.name] {
				a.errors << '${where}: ${r.name} is raw-only but wrapped by ${ws.join(', ')}'
				continue
			}
			if msg := a.check_reason(r, f, api_by_name) {
				a.errors << '${where}: ${r.name}: ${msg}'
				continue
			}
			a.raw[r.name] = r
		}
	}

	// 4. Status and per-group numbers.
	mut stats := map[string]GroupStats{}
	for name, g in groups {
		stats[name] = GroupStats{
			name:            name
			file:            g.file
			max_missing:     g.max_missing
			max_unexercised: g.max_unexercised
		}
	}
	for f in inp.api {
		st := if f.name in a.wrappers {
			Status.wrapped
		} else if f.name in a.raw {
			Status.raw_only
		} else {
			Status.missing
		}
		a.status[f.name] = st
		mut s := stats[a.owner[f.name]] or { continue }
		s.functions++
		match st {
			.wrapped { s.wrapped++ }
			.raw_only { s.raw_only++ }
			.missing { s.missing++ }
		}
		stats[a.owner[f.name]] = s
	}
	for w in a.wrapper {
		mut owners := map[string]bool{}
		for fname in w.wraps {
			owners[a.owner[fname]] = true
		}
		for o, _ in owners {
			mut s := stats[o] or { continue }
			s.wrappers++
			if !w.exercised {
				s.unexercised++
			}
			stats[o] = s
		}
	}
	mut names := stats.keys()
	names.sort_with_compare(fn (x &string, y &string) int {
		if *x == *y {
			return 0
		}
		if *x == core_group {
			return -1
		}
		if *y == core_group {
			return 1
		}
		return if *x < *y { -1 } else { 1 }
	})
	for n in names {
		s := stats[n]
		a.groups << s
		if s.missing > s.max_missing {
			a.failures << '${s.file}: group ${n} has ${s.missing} missing functions, more than max_missing ${s.max_missing}'
		} else if s.missing < s.max_missing {
			a.notes << '${s.file}: group ${n} has ${s.missing} missing functions: lower max_missing from ${s.max_missing} to ${s.missing}'
		}
		if s.unexercised > s.max_unexercised {
			a.failures << '${s.file}: group ${n} has ${s.unexercised} wrappers that no test calls, more than max_unexercised ${s.max_unexercised}'
		} else if s.unexercised < s.max_unexercised {
			a.notes << '${s.file}: group ${n} has ${s.unexercised} untested wrappers: lower max_unexercised from ${s.max_unexercised} to ${s.unexercised}'
		}
	}
	return a
}

// check_reason checks that a raw-only reason applies to the function; none when it does.
fn (a &Analysis) check_reason(r RawOnly, f ApiFn, api_by_name map[string]ApiFn) ?string {
	match r.kind {
		'template' {
			if !f.templated {
				return 'not a template'
			}
		}
		'literal', 'owned' {
			if f.kind !in [.constructor, .destructor] {
				return '`${r.kind}` is only for constructors and destructors'
			}
		}
		'printf' {
			if !f.printf {
				return 'not variadic (`printf` is for format-string functions)'
			}
		}
		'va_list' {
			if !f.va_list {
				return 'takes no va_list'
			}
		}
		else {}
	}
	if r.kind in ['printf', 'va_list', 'overload'] {
		w := a.wrapper.filter(it.name == r.arg && it.api == f.api)
		if w.len == 0 {
			return '`${r.arg}` is not a hand-written pub fn that calls the public API'
		}
		if r.kind == 'overload' {
			if !w[0].wraps.any(it != f.name && api_by_name[it].base == f.base) {
				return '`${r.arg}` wraps no other overload of ${f.cpp}'
			}
		}
	}
	return none
}

fn parse_files(files map[string]string) []VFn {
	mut out := []VFn{}
	for path in sorted_keys(files) {
		out << parse_fns(path, files[path])
	}
	return out
}

fn index_api(api []ApiFn) map[string]ApiFn {
	mut m := map[string]ApiFn{}
	for f in api {
		m[f.name] = f
	}
	return m
}

fn sorted_keys(m map[string]string) []string {
	mut k := m.keys()
	k.sort()
	return k
}

// collect_c_refs adds the C functions that function `i` references, following
// references to private functions of the module.
fn collect_c_refs(x FnIndex, i int, mut seen map[int]bool, mut out map[string]bool) {
	if seen[i] {
		return
	}
	seen[i] = true
	for r in refs(x.fns[i].body) {
		if r.parts[0] == 'C' && r.parts.len == 2 && !r.after_dot {
			out[r.parts[1]] = true
			continue
		}
		for j in callees(x, r, false) {
			if !x.fns[j].is_pub {
				collect_c_refs(x, j, mut seen, mut out)
			}
		}
	}
}

// callees resolves a reference within one module. With `qualified_only`, plain names
// (`foo(`) are not resolved (they are local to the referencing file).
fn callees(x FnIndex, r Ref, qualified_only bool) []int {
	if r.parts[0] == 'C' {
		return []
	}
	if r.parts.len == 1 && !r.after_dot {
		return if qualified_only { []int{} } else { x.free[r.parts[0]] or { []int{} } }
	}
	if !r.called {
		return []
	}
	mut out := x.methods[r.parts.last()] or { []int{} }.clone()
	if r.parts.len >= 2 && is_type_name(r.parts[r.parts.len - 2]) {
		out << x.static['${r.parts[r.parts.len - 2]}.${r.parts.last()}'] or { []int{} }
	}
	return out
}

// module_refs resolves a reference made from outside the module (`imgui.x(`,
// `imgui.T.x(`, or `.x(` on a value of a module type) into module functions.
fn module_refs(x FnIndex, mod string, r Ref) []int {
	if r.parts[0] == mod && !r.after_dot {
		if r.parts.len == 2 {
			return x.free[r.parts[1]] or { []int{} }
		}
		if r.parts.len == 3 && is_type_name(r.parts[1]) {
			return x.static['${r.parts[1]}.${r.parts[2]}'] or { []int{} }
		}
		return []
	}
	if r.called && (r.parts.len > 1 || r.after_dot) && r.parts[0] !in ['C', 'imgui', 'plot', 'testing'] {
		return x.methods[r.parts.last()] or { []int{} }
	}
	return []
}

// exercised_fns returns the names of the imgui and the imgui.plot pub fns that the
// tests call: every function of a test file is a root, and calls into imgui.testing
// are followed.
fn exercised_fns(mx FnIndex, px FnIndex, test_files map[string]string, harness_files map[string]string) (map[string]bool, map[string]bool) {
	hx := FnIndex.new(parse_files(harness_files))
	mut out := map[string]bool{}
	mut pout := map[string]bool{}
	mut seen := map[int]bool{}
	mut todo := []int{} // harness functions still to scan
	mut roots := []string{}
	for path in sorted_keys(test_files) {
		for f in parse_fns(path, test_files[path]) {
			roots << f.body
		}
	}
	for body in roots {
		scan_test_body(mx, px, hx, body, false, mut out, mut pout, mut seen, mut todo)
	}
	for todo.len > 0 {
		j := todo.pop()
		scan_test_body(mx, px, hx, hx.fns[j].body, true, mut out, mut pout, mut seen, mut
			todo)
	}
	return out, pout
}

fn scan_test_body(mx FnIndex, px FnIndex, hx FnIndex, body string, in_harness bool, mut out map[string]bool, mut pout map[string]bool, mut seen map[int]bool, mut todo []int) {
	for r in refs(body) {
		for j in module_refs(mx, 'imgui', r) {
			if mx.fns[j].is_pub {
				out[mx.fns[j].name] = true
			}
		}
		for j in module_refs(px, 'plot', r) {
			if px.fns[j].is_pub {
				pout[px.fns[j].name] = true
			}
		}
		mut hs := module_refs(hx, 'testing', r)
		if in_harness {
			// inside imgui.testing its own functions are called by plain name
			hs << callees(hx, r, false)
		}
		for j in hs {
			if !seen[j] {
				seen[j] = true
				todo << j
			}
		}
	}
}
