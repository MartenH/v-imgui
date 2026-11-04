module main

import json2
import os

// The public API, as cimgui describes it in generator/output/definitions.json: every
// overload whose location is imgui.h (`ImGui::` functions and the methods,
// constructors and destructors of public structs) or imgui_freetype.h.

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
}

// public_headers maps cimgui's location prefix to the header it stands for.
const public_headers = {
	'imgui':          'imgui.h'
	'imgui_freetype': 'imgui_freetype.h'
}

enum ApiKind {
	function
	method
	constructor
	destructor
}

struct ApiFn {
	name      string // cimgui's overload name: igPushID_Str, ImDrawList_AddLine
	base      string // cimgui's name before overload suffixes: igPushID
	cpp       string // ImGui::PushID, ImDrawList::AddLine, ImVec2::~ImVec2
	section   string // ImGui, ImGuiFreeType or the struct name
	header    string // imgui.h, imgui_freetype.h
	line      int
	kind      ApiKind
	signature string
	templated bool
	printf    bool // variadic with a format string
	va_list   bool // takes a va_list
}

// load_api reads the public API from cimgui's definitions.json.
fn load_api(path string) ![]ApiFn {
	defs := json2.decode[map[string][]FuncDef](os.read_file(path)!)!
	mut out := []ApiFn{}
	for _, ovs in defs {
		for d in ovs {
			if f := api_fn(d) {
				out << f
			}
		}
	}
	sort_api(mut out)
	return out
}

// api_fn converts one definition; none when it is not in a public header.
fn api_fn(d FuncDef) ?ApiFn {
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
	}
}

// section_rank orders sections: ImGui:: first, then structs by name, then other
// namespaces (ImGuiFreeType::).
fn section_rank(f ApiFn) int {
	return match true {
		f.section == 'ImGui' { 0 }
		f.kind == .function { 2 }
		else { 1 }
	}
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
