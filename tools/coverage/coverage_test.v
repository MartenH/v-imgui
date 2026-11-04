// Unit tests of the coverage tool on small hand-made inputs.
module main

fn api_fixture() []ApiFn {
	return [
		ApiFn{
			name:    'igFoo'
			base:    'igFoo'
			cpp:     'ImGui::Foo'
			section: 'ImGui'
			header:  'imgui.h'
			line:    1
		},
		ApiFn{
			name:    'igBar'
			base:    'igBar'
			cpp:     'ImGui::Bar'
			section: 'ImGui'
			header:  'imgui.h'
			line:    2
		},
		ApiFn{
			name:    'igText'
			base:    'igText'
			cpp:     'ImGui::Text'
			section: 'ImGui'
			header:  'imgui.h'
			line:    3
			printf:  true
		},
		ApiFn{
			name:    'igPushID_Str'
			base:    'igPushID'
			cpp:     'ImGui::PushID'
			section: 'ImGui'
			header:  'imgui.h'
			line:    4
		},
		ApiFn{
			name:    'igPushID_StrStr'
			base:    'igPushID'
			cpp:     'ImGui::PushID'
			section: 'ImGui'
			header:  'imgui.h'
			line:    5
		},
		ApiFn{
			name:    'ImThing_Step'
			base:    'ImThing_Step'
			cpp:     'ImThing::Step'
			section: 'ImThing'
			line:    10
			kind:    .method
		},
		ApiFn{
			name:      'ImVector_size'
			base:      'ImVector_size'
			cpp:       'ImVector::size'
			section:   'ImVector'
			line:      20
			kind:      .method
			templated: true
		},
		ApiFn{
			name:    'ImVec2_ImVec2_Nil'
			base:    'ImVec2_ImVec2'
			cpp:     'ImVec2::ImVec2'
			section: 'ImVec2'
			line:    30
			kind:    .constructor
		},
	]
}

const module_src = "module imgui

// foo calls C.igBar() in a comment only, so it does not wrap igBar.
pub fn foo() {
	helper()
}

fn helper() {
	deeper(C.igFoo)
}

fn deeper(f voidptr) {}

pub fn text(s string) {
	println('C.igNothing() // not a comment')
	C.igPushID_StrStr(s.str, s.str)
}

pub fn calls_pub() {
	foo()
}

fn C.strlen(s &char) usize

pub struct Thing {
	ptr voidptr
}

pub fn Thing.new() Thing {
	return Thing{}
}

pub fn (t Thing) step() bool {
	return t.priv_step()
}

fn (t Thing) priv_step() bool {
	return C.ImThing_Step(t.ptr)
}

pub fn (a Thing) + (b Thing) Thing {
	return a
}
"

fn inputs(raw string, groups map[string]string, tests string, harness string) Inputs {
	mut g := groups.clone()
	if 'core' !in g {
		g['core'] = 'max_missing 100\nmax_unexercised 100\n'
	}
	return Inputs{
		api:           api_fixture()
		module_files:  {
			'a.v': module_src
		}
		test_files:    {
			'tests/a_test.v': tests
		}
		harness_files: {
			'testing/h.v': harness
		}
		groups:        g
		raw_only:      {
			'core': raw
		}
		pin:           'test'
	}
}

fn simple(raw string) Analysis {
	return analyze(inputs(raw, map[string]string{}, '', ''))
}

fn test_strip_comments_keeps_strings() {
	src := "a := 'x // y' // gone\nb /* gone /* nested */ gone */ c"
	assert strip_comments(src) == "a := 'x // y' \nb  c"
}

fn test_parse_fns() {
	fns := parse_fns('a.v', module_src)
	names := fns.map('${it.name}:${it.kind}:${it.is_pub}')
	assert names == ['foo:free:true', 'helper:free:false', 'deeper:free:false', 'text:free:true',
		'calls_pub:free:true', 'Thing.new:static:true', 'Thing.step:method:true',
		'Thing.priv_step:method:false', 'Thing.+:method:true']
	assert fns[0].line == 4
}

fn test_refs_skip_strings_but_not_interpolations() {
	r := refs("x := 'C.igNo(\${C.igYes()})' + a.b.c(1) + `'`\nf().g(C.igToo)\nT{...base()}")
	assert r.map(it.parts.join('.')) == ['x', 'C.igYes', 'a.b.c', 'f', 'g', 'C.igToo', 'T', 'base']
	assert !r[7].after_dot
	assert r[1].called
	assert !r[0].called
	assert r[4].after_dot && r[4].called
}

fn test_wrapped_through_private_helpers() {
	a := simple('')
	// foo -> helper -> deeper(C.igFoo): referenced as a value, through two helpers.
	assert a.wrappers['igFoo'] == ['foo']
	// a pub fn that calls another pub fn does not wrap what that one calls
	assert a.wrapper.all(it.name != 'calls_pub')
	// a private method called as `.priv_step(`
	assert a.wrappers['ImThing_Step'] == ['Thing.step']
	assert a.wrappers['igPushID_StrStr'] == ['text']
	// mentioned in a comment and in a string only
	assert 'igBar' !in a.wrappers
	assert a.status['igBar'] == .missing
	assert a.status['igFoo'] == .wrapped
}

fn test_exercised_directly_and_through_the_harness() {
	tests := 'fn test_x() {
	imgui.foo()
	mut h := testing.Harness.new()
	h.run()
}
'
	harness := 'module testing

pub struct Harness {}

pub fn Harness.new() &Harness {
	return &Harness{}
}

pub fn (h &Harness) run() {
	go_on()
}

fn go_on() {
	t := imgui.Thing.new()
	t.step()
}

pub fn unused() {
	imgui.text("x")
}
'
	a := analyze(inputs('', map[string]string{}, tests, harness))
	assert a.exercised['foo']
	assert a.exercised['Thing.new']
	assert a.exercised['Thing.step']
	// only reachable harness code counts
	assert !a.exercised['text']
	ex := a.wrapper.filter(it.exercised).map(it.name)
	assert ex == ['foo', 'Thing.step']
}

fn test_raw_only_entries() {
	a := simple('# comment
igText  printf:text
ImVector_size template
ImVec2_ImVec2_Nil   literal
igPushID_Str overload:text
igBar other:not useful in V
')
	assert a.errors == []
	assert a.raw['igText'].reason() == 'printf:text'
	assert a.raw['igBar'].reason() == 'other:not useful in V'
	assert a.status['ImVector_size'] == .raw_only
	md := a.markdown()
	assert md.contains('| `igText` | `ImGui::Text` | imgui.h:3 | core | raw-only: printf:text |')
}

fn errors_of(raw string) []string {
	return simple(raw).errors.map(it.all_after(': '))
}

fn test_raw_only_rejects_bad_entries() {
	assert errors_of('igNope template') == ['igNope is not a public function']
	assert errors_of('igFoo other:x') == ['igFoo is raw-only but wrapped by foo']
	assert errors_of('igBar') == ['igBar has no reason (one of: printf, va_list, overload, template, owned, literal, backend, deprecated, other)']
	assert errors_of('igBar because') == ['igBar: unknown reason `because` (one of: printf, va_list, overload, template, owned, literal, backend, deprecated, other)']
	// the allocator hooks are wrapped (set_allocator_functions,
	// set_freetype_allocator_functions): there is no raw-only reason for them
	assert errors_of('igBar allocator') == ['igBar: unknown reason `allocator` (one of: printf, va_list, overload, template, owned, literal, backend, deprecated, other)']
	assert errors_of('igBar printf:text') == ['igBar: not variadic (`printf` is for format-string functions)']
	assert errors_of('igText printf:nothing') == ['igText: `nothing` is not a hand-written pub fn that calls the public API']
	assert errors_of('igText printf:calls_pub') == ['igText: `calls_pub` is not a hand-written pub fn that calls the public API']
	assert errors_of('igBar template') == ['igBar: not a template']
	assert errors_of('igBar literal') == ['igBar: `literal` is only for constructors and destructors']
	assert errors_of('igBar owned') == ['igBar: `owned` is only for constructors and destructors']
	assert errors_of('igBar overload:foo') == ['igBar: `foo` wraps no other overload of ImGui::Bar']
	assert errors_of('igBar other:') == ['igBar: `other` needs an argument: other:<text>  anything else, explained in <text>']
	assert errors_of('igBar deprecated:x') == ['igBar: `deprecated` takes no argument']
	assert errors_of('igBar deprecated\nigBar deprecated') == [
		'igBar is already listed in coverage/raw_only/core.txt:1',
	]
}

fn test_groups_own_functions_and_raw_only_goes_to_the_owner() {
	groups := {
		'values': '# the values group\nmax_missing 1\nmax_unexercised 0\nigBar\nigText\n'
	}
	mut inp := inputs('igText printf:text', groups, '', '')
	a := analyze(inp)
	assert a.owner['igBar'] == 'values'
	assert a.owner['igFoo'] == 'core'
	assert a.errors == [
		'coverage/raw_only/core.txt:1: igText belongs to group values: list it in coverage/raw_only/values.txt',
	]
	inp = Inputs{
		...inp
		raw_only: {
			'values': 'igText printf:text'
			'nope':   ''
		}
	}
	b := analyze(inp)
	assert b.errors == ['coverage/raw_only/nope.txt: there is no group `nope` (coverage/groups/nope.txt)']
	v := b.groups.filter(it.name == 'values')[0]
	assert v.functions == 2 && v.raw_only == 1 && v.missing == 1
	assert b.failures == []
}

fn test_group_file_errors() {
	groups := {
		'a':    'max_missing 0\nmax_unexercised 0\nigBar\nigNope\n'
		'b':    'max_missing x\nigBar\nigFoo extra\n'
		'core': 'max_missing 0\nmax_unexercised 0\nigFoo\n'
	}
	a := analyze(inputs('', groups, '', ''))
	assert a.errors == [
		'coverage/groups/a.txt: igNope is not a public function',
		'coverage/groups/b.txt:1: expected `max_missing <count>`',
		'coverage/groups/b.txt:3: expected one cimgui function name per line, got `igFoo extra`',
		'coverage/groups/b.txt: no `max_missing <count>` line',
		'coverage/groups/b.txt: no `max_unexercised <count>` line',
		'coverage/groups/b.txt: igBar is already owned by group a',
		'coverage/groups/core.txt:3: core owns every function no other group lists; do not list igFoo',
	]
	assert analyze(Inputs{
		...inputs('', groups, '', '')
		groups: map[string]string{}
	}).errors == ['coverage/groups/core.txt: missing (it holds the thresholds of the core group)']
}

fn test_thresholds() {
	groups := {
		'core': 'max_missing 3\nmax_unexercised 5\n'
	}
	a := analyze(inputs('', groups, '', ''))
	core := a.groups[0]
	assert core.missing == 5 // igBar, igText, igPushID_Str, ImVector_size, ImVec2_ImVec2_Nil
	assert core.unexercised == 3 // foo, text, Thing.step
	assert a.failures == [
		'coverage/groups/core.txt: group core has 5 missing functions, more than max_missing 3',
	]
	assert a.notes == [
		'coverage/groups/core.txt: group core has 3 untested wrappers: lower max_unexercised from 5 to 3',
	]
	assert a.report().contains('group core functions 8 wrapped 3 raw_only 0 missing 5 max_missing 3 wrappers 3 unexercised 3 max_unexercised 5\n')
}

fn test_markdown_is_deterministic() {
	assert simple('igText printf:text').markdown() == simple('igText printf:text').markdown()
}

// ImPlot: functions of the plot API belong to the plot group by default, are wrapped by
// pub fns of module imgui.plot (plot/) and tested through `plot.name(`.
fn plot_inputs(plot_src string, tests string, plot_group string) Inputs {
	mut api := api_fixture()
	api << ApiFn{
		api:     .plot
		name:    'ImPlot_BeginPlot'
		base:    'ImPlot_BeginPlot'
		cpp:     'ImPlot::BeginPlot'
		section: 'ImPlot'
		header:  'implot.h'
		line:    1
	}
	api << ApiFn{
		api:     .plot
		name:    'ImPlot_PlotLine_FloatPtrInt'
		base:    'ImPlot_PlotLine'
		cpp:     'ImPlot::PlotLine'
		section: 'ImPlot'
		header:  'implot.h'
		line:    2
	}
	api << ApiFn{
		api:     .plot
		name:    'ImPlot_TagX_Str'
		base:    'ImPlot_TagX'
		cpp:     'ImPlot::TagX'
		section: 'ImPlot'
		header:  'implot.h'
		line:    3
		printf:  true
	}
	mut groups := {
		'core': 'max_missing 100\nmax_unexercised 100\n'
	}
	if plot_group != '' {
		groups['plot'] = plot_group
	}
	return Inputs{
		api:          api
		module_files: {
			'a.v': module_src
		}
		plot_files:   {
			'plot/a.v': plot_src
		}
		test_files:   {
			'tests/a_test.v': tests
		}
		groups:       groups
		raw_only:     {
			'plot': 'ImPlot_TagX_Str printf:begin\nigFoo other:wrong group'
		}
		pin:          'test'
		plot_pin:     'plot test'
	}
}

const plot_src = 'module plot

pub fn begin(title string) bool {
	return C.ImPlot_BeginPlot(title.str)
}

pub fn line(label string, ys []f32) {
	C.ImPlot_PlotLine_FloatPtrInt(label.str, ys.data, ys.len)
}

// foo has the name of an imgui wrapper: tests call imgui.foo(), not this one.
pub fn foo() {
	C.ImPlot_BeginPlot(c"x")
}
'

fn test_plot_api_has_its_own_group_wrappers_and_report() {
	tests := 'fn test_p() {
	imgui.foo()
	if plot.begin("p") {
		plot.line("l", [f32(1)])
	}
}
'
	a := analyze(plot_inputs(plot_src, tests, 'max_missing 0\nmax_unexercised 0\n'))
	assert a.owner['ImPlot_BeginPlot'] == 'plot'
	assert a.owner['igFoo'] == 'core'
	assert a.wrappers['ImPlot_BeginPlot'] == ['begin', 'foo']
	assert a.status['ImPlot_PlotLine_FloatPtrInt'] == .wrapped
	assert a.status['ImPlot_TagX_Str'] == .raw_only
	// igFoo is a core function: plot.txt may not list it
	assert a.errors == ['coverage/raw_only/plot.txt:2: igFoo belongs to group core: list it in coverage/raw_only/core.txt']
	pw := a.wrappers_of(.plot)
	assert pw.map('${it.name}:${it.exercised}') == ['begin:true', 'line:true', 'foo:false']
	assert a.exercised['foo'] // imgui.foo
	assert !a.plot_exercised['foo']
	p := a.groups.filter(it.name == 'plot')[0]
	assert p.functions == 3 && p.wrapped == 2 && p.raw_only == 1 && p.missing == 0
	assert p.wrappers == 3 && p.unexercised == 1
	assert a.failures == [
		'coverage/groups/plot.txt: group plot has 1 wrappers that no test calls, more than max_unexercised 0',
	]
	rep := a.report()
	assert rep.contains('\nplot_total 3 wrapped 2 raw_only 1 missing 0\n')
	assert rep.contains('\nplot_wrappers 3 exercised 2\n')
	// the Dear ImGui numbers do not include ImPlot
	assert rep.starts_with('total 8 wrapped 3 raw_only 0 missing 5\nwrappers 3 exercised 1\n')
	md := a.markdown()
	assert md.contains('## ImPlot\n')
	assert md.contains('| `ImPlot_TagX_Str` | `ImPlot::TagX` | implot.h:3 | plot | raw-only: printf:begin |')
	assert md.contains('| **all** | 3 | 2 | 1 | 0 | 100.0% |')
	assert md.all_before('## ImPlot').contains('| **all** | 8 | 3 | 0 | 5 | 37.5% |')
}

fn test_plot_group_file_is_required_and_holds_only_thresholds() {
	a := analyze(plot_inputs(plot_src, '', ''))
	assert a.errors[0] == 'coverage/groups/plot.txt: missing (it holds the thresholds of the plot group)'
	b := analyze(plot_inputs(plot_src, '', 'max_missing 0\nmax_unexercised 9\nImPlot_BeginPlot\n'))
	assert b.errors[0] == 'coverage/groups/plot.txt:3: plot owns every function no other group lists; do not list ImPlot_BeginPlot'
}

// Two types with a method `clear`, as Dear ImGui's TextFilter and DrawListSplitter have.
const typed_src = 'module imgui

pub struct Filter {
	ptr voidptr
}

pub struct Splitter {
	ptr voidptr
}

pub fn make_splitter() Splitter {
	return Splitter{}
}

pub fn splitters() []Splitter {
	return []
}

pub fn (mut f Filter) clear() {
	C.igFoo()
}

pub fn (mut s Splitter) clear() {
	C.igBar()
}

pub fn (f &Filter) only_here() {
	C.ImThing_Step(f.ptr)
}

pub fn (f &Filter) str() string {
	C.igText(c"x")
	return ""
}
'

// typed_exercised returns the wrappers of typed_src that the test function `body`
// calls.
fn typed_exercised(body string) []string {
	tests := 'struct Probe {
mut:
	list []int
	f    imgui.Filter
	fs   map[string]imgui.Filter
}

fn test_x() {
${body}
}
'
	a := analyze(Inputs{
		api:           api_fixture()
		module_files:  {
			'a.v': typed_src
		}
		struct_files:  {
			'gen_funcs.c.v': 'fn C.igMakeSplitter() Splitter\n'
		}
		test_files:    {
			'tests/a_test.v': tests
		}
		harness_files: {}
		groups:        {
			'core': 'max_missing 100\nmax_unexercised 100\n'
		}
		pin:           'test'
	})
	return a.wrapper.filter(it.exercised).map(it.name)
}

// test_method_calls_are_resolved_by_the_receiver_type: a call `.clear(` counts for the
// `clear` of the receiver's type only, and for none when the type is not known and
// the name is not unique (the review's case: V's array clear() made TextFilter.clear
// count as tested).
fn test_method_calls_are_resolved_by_the_receiver_type() {
	// a V array's clear()
	assert typed_exercised('\tmut p := &Probe{}\n\tp.list.clear()') == []
	// a struct field of a module type
	assert typed_exercised('\tmut p := &Probe{}\n\tp.f.clear()') == ['Filter.clear']
	// a map of them
	assert typed_exercised("\tmut p := &Probe{}\n\tp.fs['a'].clear()") == ['Filter.clear']
	// the return type of a module function, also in a chain
	assert typed_exercised('\tmut s := imgui.make_splitter()\n\ts.clear()') == ['Splitter.clear']
	assert typed_exercised('\timgui.make_splitter().clear()') == ['Splitter.clear']
	// the element type of an array
	assert typed_exercised('\tfor mut g in imgui.splitters() {\n\t\tg.clear()\n\t}') == [
		'Splitter.clear',
	]
	// a parameter of a closure
	assert typed_exercised('\tf := fn (mut x imgui.Filter) {\n\t\tx.clear()\n\t}\n\t_ = f') == [
		'Filter.clear',
	]
	// a function of the raw binding
	assert typed_exercised('\tmut s := C.igMakeSplitter()\n\ts.clear()') == ['Splitter.clear']
	// a later declaration of the same name does not change an earlier call
	assert typed_exercised('\tmut x := imgui.make_splitter()\n\tx.clear()\n\tmut x2 := &Probe{}\n\tx2.f.clear()') == [
		'Filter.clear',
		'Splitter.clear',
	]
	// unknown receivers: only a unique name counts, and not one of V's builtin methods
	assert typed_exercised('\tmut x := unknown()\n\tx.clear()') == []
	assert typed_exercised('\tmut x := unknown()\n\tx.only_here()') == ['Filter.only_here']
	assert typed_exercised('\tmut x := unknown()\n\t_ = x.str()') == []
	assert typed_exercised('\tmut p := &Probe{}\n\t_ = p.f.str()') == ['Filter.str']
}
