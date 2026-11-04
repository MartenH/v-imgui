module main

import json2
import os

// The public API, as cimgui describes it in generator/output/definitions.json: every
// overload whose location is imgui.h (`ImGui::` functions and the methods,
// constructors and destructors of public structs) or imgui_freetype.h; and ImPlot's,
// as cimplot describes it: every overload whose location is implot.h (not
// implot_internal.h), including the per-type instances of its templates.

struct Arg {
	name string
	typ  string @[json: 'type']
}

struct FuncDef {
	cimguiname    string
	ov_cimguiname string
	funcname      string
	stname        string
	namespace     string
	location      string
	signature     string
	constructor   bool
	destructor    bool
	templated     bool
	isvararg      string
	args_t        []Arg @[json: 'argsT']
	defaults      map[string]string // parameter -> its C++ default, as written in the header
}

// public_headers maps cimgui's location prefix to the header it stands for.
const public_headers = {
	'imgui':          'imgui.h'
	'imgui_freetype': 'imgui_freetype.h'
	'implot':         'implot.h'
}

// Api names one of the two APIs and the V module that wraps it.
enum Api {
	imgui // Dear ImGui (cimgui), module imgui
	plot  // ImPlot (cimplot), module imgui.plot
}

// mod is the name the tests use for the module that wraps the API (`imgui.x(`, `plot.x(`).
fn (api Api) mod() string {
	return match api {
		.imgui { 'imgui' }
		.plot { 'plot' }
	}
}

// default_group owns every function of the API that no group lists.
fn (api Api) default_group() string {
	return match api {
		.imgui { core_group }
		.plot { plot_group }
	}
}

enum ApiKind {
	function
	method
	constructor
	destructor
}

struct ApiFn {
	api       Api
	name      string // cimgui's overload name: igPushID_Str, ImDrawList_AddLine
	base      string // cimgui's name before overload suffixes: igPushID
	cpp       string // ImGui::PushID, ImDrawList::AddLine, ImVec2::~ImVec2
	section   string // ImGui, ImGuiFreeType, ImPlot or the struct name
	header    string // imgui.h, imgui_freetype.h, implot.h
	line      int
	kind      ApiKind
	signature string
	templated bool
	printf    bool // variadic with a format string
	va_list   bool // takes a va_list
	// the C parameters (with `self` first for methods) and the C++ defaults of those
	// that have one: parameter name -> default as written in the header
	args     []Arg
	defaults map[string]string
}

// load_api reads the public API from cimgui's (cimplot's) definitions.json.
fn load_api(path string, api Api) ![]ApiFn {
	defs := json2.decode[map[string][]FuncDef](os.read_file(path)!)!
	mut out := []ApiFn{}
	for _, ovs in defs {
		for d in ovs {
			if f := api_fn(d, api) {
				out << f
			}
		}
	}
	sort_api(mut out)
	return out
}

// api_fn converts one definition; none when it is not in a public header.
fn api_fn(d FuncDef, api Api) ?ApiFn {
	prefix := d.location.all_before(':')
	header := public_headers[prefix] or { return none }
	section := if d.stname != '' { d.stname } else { d.namespace }
	kind := if d.constructor {
		ApiKind.constructor
	} else if d.destructor {
		ApiKind.destructor
	} else if d.stname != '' {
		ApiKind.method
	} else {
		ApiKind.function
	}
	fname := if d.destructor { '~' + d.stname } else { d.funcname }
	return ApiFn{
		api:       api
		name:      d.ov_cimguiname
		base:      d.cimguiname
		cpp:       '${section}::${fname}'
		section:   section
		header:    header
		line:      d.location.all_after(':').int()
		kind:      kind
		signature: d.signature
		templated: d.templated
		printf:    d.isvararg != ''
		va_list:   d.args_t.any(it.typ == 'va_list')
		args:      d.args_t
		defaults:  d.defaults
	}
}

// section_rank orders sections: Dear ImGui's before ImPlot's; in each, ImGui:: (ImPlot::)
// first, then structs by name, then other namespaces (ImGuiFreeType::).
fn section_rank(f ApiFn) int {
	r := match true {
		f.section in ['ImGui', 'ImPlot'] { 0 }
		f.kind == .function { 2 }
		else { 1 }
	}
	return int(f.api) * 10 + r
}

fn sort_api(mut fns []ApiFn) {
	fns.sort_with_compare(fn (a &ApiFn, b &ApiFn) int {
		ra, rb := section_rank(a), section_rank(b)
		if ra != rb {
			return ra - rb
		}
		if a.section != b.section {
			return if a.section < b.section { -1 } else { 1 }
		}
		if a.line != b.line {
			return a.line - b.line
		}
		return if a.name < b.name {
			-1
		} else if a.name > b.name {
			1
		} else {
			0
		}
	})
}
