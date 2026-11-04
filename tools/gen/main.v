// gen - generates the raw V bindings of Dear ImGui (module imgui) and ImPlot (module
// imgui.plot) from cimgui's and cimplot's JSON descriptions.
//
// Usage: v run tools/gen [repo_root [out_root]]
//
// Inputs, for each target (from the pinned checkouts build/cimgui and build/cimplot):
//   generator/output/definitions.json       every cimgui (cimplot) function
//   generator/output/impl_definitions.json  backend functions (cimgui only; only GLFW + OpenGL 3 are used)
//   generator/output/structs_and_enums.json structs, enums and their fields
//   generator/output/typedefs_dict.json     scalar, callback and struct typedefs
//   cimgui.h (cimplot.h)                    template instances (ImVector_*) and typedef checks
//
// Outputs (committed; the output only depends on the inputs, so regenerating is a no-op
// unless cimgui or cimplot changes):
//   imgui: gen_enums.v, gen_structs.c.v, gen_funcs.c.v, gen_bitfields.c.v
//          c/vimgui_bitfields.h, c/vimgui_narrow.h, c/vimgui_narrow.cpp, c/vimgui_layout.cpp,
//          c/vimgui_typecheck.h, c/vimgui_unconst.h
//          tests/gen_binding_test.v, tests/gen_layout_test.v, tests/gen_enum_test.v
//   plot:  the same in plot/ (V files), c/vimplot_* and tests/gen_plot_*_test.v
//          (see plot.v)
//
// The ImPlot binding uses the Dear ImGui one: its declarations name the C structs that
// module imgui declares (C.ImVec2_c) and imgui's enums (imgui.MouseButton).
module main

import json2
import os
import strings

struct Arg {
	name string
	typ  string @[json: 'type']
}

struct FuncDef {
	args          string
	args_t        []Arg @[json: 'argsT']
	cimguiname    string
	ov_cimguiname string
	ret           string
	constructor   bool
	destructor    bool
	templated     bool
	isvararg      string
	stname        string
	location      string
	signature     string
}

struct Field {
	name          string
	typ           string @[json: 'type']
	size          int
	bitfield      string
	template_type string
}

struct EnumVal {
	name       string
	value      string
	calc_value i64
}

struct StructsAndEnums {
mut:
	structs   map[string][]Field
	enums     map[string][]EnumVal
	enumtypes map[string]string
	locations map[string]string
}

// A struct field as declared on the V side.
struct VField {
mut:
	name  string // C field name
	vtyp  string // V type (`[5]bool` for arrays)
	elem  string // V element type for arrays, else the same as vtyp
	array bool
	// const_elem: T when the C (element) type is `const T*` (see const_pointee).
	const_elem string
}

struct BitField {
mut:
	strct  string // C struct name (as V uses it)
	name   string
	ctyp   string // C type used by the accessor
	vtyp   string
	narrow bool // not a bit-field but a narrow enum (see narrow_ctype)
}

struct VStruct {
mut:
	json_name string // name in cimgui's JSON / C++ (ImVec2)
	c_name    string // name in cimgui.h C mode (ImVec2_c)
	typedefd  bool
	fields    []VField
	opaque    bool
	cpp_name  string // name usable from C++ for the layout check ('' = skip)
	location  string
}

struct VFunc {
mut:
	c_name    string
	params    []string // `name type`
	ptypes    []string
	ret       string
	variadic  bool
	signature string // original C signature, for the doc comment
	location  string
	// For the scalar type check: the C type of each scalar parameter ('' when the
	// parameter is not a scalar) and of a scalar return value.
	cparams []string
	cret    string
	// narrow: uses an enum that is 1 byte in C++ but int-sized in cimgui's C mode, so
	// calls go through a generated C++ wrapper (c/vimgui_narrow.cpp).
	narrow bool
	args_t []Arg
	ret_c  string
	// unconst: T when the function returns a `const T*`; c/vimgui_unconst.h redirects
	// it through vimgui_unconst_T() (see write_unconst).
	unconst string
}

// An enum value as checked by tests/gen_enum_test.v: the V expression must have the
// value of the C enumerator.
struct EnumCheck {
	c_name string
	v_expr string
	flag   bool // compare as u32 (flag enums), else as i64
}

// Target is what differs between the two bindings (see imgui_target and plot_target).
struct Target {
	name        string // imgui, plot
	vmod        string // module of the generated V files
	import_path string // import path of that module: imgui, imgui.plot
	qual        string // the module's name in the tests (module main): imgui, plot
	src         string // the checkout under build/: cimgui, cimplot
	sub         string // its submodule: imgui, implot
	header      string // the C header: cimgui.h, cimplot.h
	dir         string // directory of the generated V module files ('' for the root)
	cprefix     string // prefix of the generated C names and files: vimgui, vimplot
	// C enum name prefixes stripped for the V enum names, longest first
	// (ImGuiWindowFlags_ -> WindowFlags, ImPlotAxisFlags_ -> AxisFlags).
	enum_prefixes []string
	// value types that the header renames in C mode (ImVec2 -> ImVec2_c)
	c_suffixed        []string
	value_coded_masks []string
	// The C++-mode template typedefs of the header start after this line.
	cpp_marker string
	// The header's line that names the C++ library version.
	version_line string
	// Headers of the C++ files (layout check, narrow-enum wrappers).
	cpp_includes []string
	// A flag enum member whose value is 1 (keeps the tests' import used).
	flag_sample string
	// Typedefs that the header declares by hand (not in typedefs_dict.json).
	extra_typedefs map[string]string
	impl           bool // read impl_definitions.json (backends) and add manual_funcs
}

const imgui_target = Target{
	name:              'imgui'
	vmod:              'imgui'
	import_path:       'imgui'
	qual:              'imgui'
	src:               'cimgui'
	sub:               'imgui'
	header:            'cimgui.h'
	dir:               ''
	cprefix:           'vimgui'
	enum_prefixes:     ['ImGui', 'Im']
	c_suffixed:        ['ImVec2', 'ImVec2i', 'ImVec4', 'ImColor', 'ImRect', 'ImTextureRef']
	value_coded_masks: ['ImGuiTableFlags_SizingMask_']
	cpp_marker:        '#ifndef CIMGUI_DEFINE_ENUMS_AND_STRUCTS\ntypedef struct ImGuiTextFilter'
	version_line:      '//based on imgui.h file version '
	cpp_includes:      ['imgui.h', 'imgui_internal.h', 'misc/freetype/imgui_freetype.h', 'cimgui.h']
	flag_sample:       'imgui.WindowFlags.no_title_bar'
	impl:              true
}

struct Gen {
mut:
	t          Target
	p          string // C prefix: vimgui
	pu         string // VIMGUI
	pc         string // Vimgui
	c_suffixed []string
	// The Dear ImGui binding, when this is the ImPlot one: the names it declares.
	ext_enum    map[string]string // C typedef of an imgui enum -> qualified V enum (imgui.MouseButton)
	ext_venums  map[string]bool   // qualified V enums of module imgui
	ext_structs map[string]bool   // C structs that module imgui declares
	// imgui's typedefs, underlying enum types and C-mode typedef names (merged in load)
	base_typedefs      map[string]string
	base_enumtypes     map[string]string
	base_typedef_lines map[string]bool
	root               string
	cimgui             string
	cimgui_rev         string
	imgui_rev          string
	imgui_version      string
	defs               map[string][]FuncDef
	impl               map[string][]FuncDef
	se                 StructsAndEnums
	typedefs           map[string]string
	header             string
	typedef_lines      map[string]bool   // names that cimgui.h typedefs in C mode
	enum_vname         map[string]string // C enum name -> V enum name
	enum_flag          map[string]bool
	typedef_enum       map[string]string  // C typedef (ImGuiWindowFlags) -> C enum (ImGuiWindowFlags_)
	structs            map[string]VStruct // keyed by C name
	struct_alias       map[string]string  // json/C++ name -> C name (ImVec2 -> ImVec2_c)
	bitfields          []BitField
	funcs              []VFunc
	errors             []string
	used_opaque        map[string]bool
	cpp_typedefs       map[string]bool // template typedef names available in C++ mode
	enum_out           strings.Builder
	composite_out      strings.Builder
	private_of         map[string]string // public flag enum -> its *FlagsPrivate_ enum
	venums             map[string]bool   // V enum type names
	const_names        map[string]string // generated constant -> C name (clash check)
	enum_checks        []EnumCheck
	found_masks        map[string]bool
	unconst            map[string]string // T -> V type of `const T*`, for vimgui_unconst_T()
	out_root           string            // where the generated files go (root unless given)
}

// Target.value_coded_masks: masks of value-coded fields in flag enums: the members
// inside such a mask are numbers k << shift, not separate bits
// (`ImGuiTableFlags_SizingStretchProp = 3 << 13`). They are typed constants, not enum
// members, so `|` cannot silently turn one value into another. Groups with a `*Shift_`
// member (ImGuiPopupFlags_MouseButton*) are found automatically; these are the others.

// A member of a flag enum, with the enum it comes from (public or *FlagsPrivate_).
struct FlagMember {
	v   EnumVal
	src string
}

const v_keywords = ['as', 'asm', 'assert', 'atomic', 'break', 'const', 'continue', 'defer', 'else',
	'enum', 'false', 'fn', 'for', 'go', 'goto', 'if', 'implements', 'import', 'in', 'interface',
	'is', 'isreftype', 'lock', 'match', 'module', 'mut', 'nil', 'none', 'or', 'pub', 'return',
	'rlock', 'select', 'shared', 'sizeof', 'spawn', 'static', 'struct', 'true', 'type', 'typeof',
	'union', 'unsafe', 'volatile', '__global', '__offsetof', 'and', 'string', 'map', 'char', 'bool',
	'int', 'i8', 'i16', 'i32', 'i64', 'u8', 'u16', 'u32', 'u64', 'f32', 'f64', 'voidptr', 'byte',
	'rune', 'uint', 'usize', 'isize', 'it', 'C', 'JS', 'thread', 'chan', 'array']

// Enum field names may be keywords in V; only the hard keywords are escaped there so
// natural names like `.none` and `.string` stay.
const v_hard_keywords = ['as', 'asm', 'assert', 'atomic', 'break', 'const', 'continue', 'defer',
	'else', 'enum', 'false', 'fn', 'for', 'go', 'goto', 'if', 'implements', 'import', 'in', 'interface',
	'is', 'isreftype', 'lock', 'match', 'module', 'mut', 'nil', 'or', 'pub', 'return', 'rlock',
	'select', 'shared', 'sizeof', 'spawn', 'static', 'struct', 'true', 'type', 'typeof', 'union',
	'unsafe', 'volatile', '__global', '__offsetof']

const primitives = {
	'int':                'i32'
	'signed int':         'i32'
	'unsigned int':       'u32'
	'short':              'i16'
	'signed short':       'i16'
	'unsigned short':     'u16'
	'char':               'char'
	'signed char':        'i8'
	'unsigned char':      'u8'
	'float':              'f32'
	'double':             'f64'
	'bool':               'bool'
	'size_t':             'uint'
	'long long':          'i64'
	'signed long long':   'i64'
	'unsigned long long': 'u64'
	'ImS8':               'i8'
	'ImU8':               'u8'
	'ImS16':              'i16'
	'ImU16':              'u16'
	'ImS32':              'i32'
	'ImU32':              'u32'
	'ImS64':              'i64'
	'ImU64':              'u64'
	'time_t':             'i64' // ImPlotTime.S; Linux (LP64) only, checked by the scalar type test
}

// Target.c_suffixed: cimgui renames these value types in C mode (ImVec2 -> ImVec2_c);
// both names exist as typedefs of the same struct, and V uses the _c one everywhere.

// Functions that cimgui.h declares by hand (not in definitions.json).
const manual_funcs = [
	VFunc{
		c_name:    'igGET_FLT_MAX'
		ret:       'f32'
		signature: 'float igGET_FLT_MAX(void)'
		location:  'cimgui'
	},
	VFunc{
		c_name:    'igGET_FLT_MIN'
		ret:       'f32'
		signature: 'float igGET_FLT_MIN(void)'
		location:  'cimgui'
	},
	VFunc{
		c_name:    'ImVector_ImWchar_create'
		ret:       '&C.ImVector_ImWchar'
		signature: 'ImVector_ImWchar* ImVector_ImWchar_create(void)'
		location:  'cimgui'
	},
	VFunc{
		c_name:    'ImVector_ImWchar_destroy'
		params:    ['self &C.ImVector_ImWchar']
		ptypes:    ['&C.ImVector_ImWchar']
		signature: 'void ImVector_ImWchar_destroy(ImVector_ImWchar* self)'
		location:  'cimgui'
	},
	VFunc{
		c_name:    'ImVector_ImWchar_Init'
		params:    ['p &C.ImVector_ImWchar']
		ptypes:    ['&C.ImVector_ImWchar']
		signature: 'void ImVector_ImWchar_Init(ImVector_ImWchar* p)'
		location:  'cimgui'
	},
	VFunc{
		c_name:    'ImVector_ImWchar_UnInit'
		params:    ['p &C.ImVector_ImWchar']
		ptypes:    ['&C.ImVector_ImWchar']
		signature: 'void ImVector_ImWchar_UnInit(ImVector_ImWchar* p)'
		location:  'cimgui'
	},
	VFunc{
		c_name:    'ImGuiPlatformIO_Set_Platform_GetWindowPos'
		params:    ['platform_io &C.ImGuiPlatformIO', 'user_callback voidptr']
		ptypes:    ['&C.ImGuiPlatformIO', 'voidptr']
		signature: 'void ImGuiPlatformIO_Set_Platform_GetWindowPos(ImGuiPlatformIO* platform_io, void(*user_callback)(ImGuiViewport* vp, ImVec2* out_pos))'
		location:  'cimgui'
	},
	VFunc{
		c_name:    'ImGuiPlatformIO_Set_Platform_GetWindowSize'
		params:    ['platform_io &C.ImGuiPlatformIO', 'user_callback voidptr']
		ptypes:    ['&C.ImGuiPlatformIO', 'voidptr']
		signature: 'void ImGuiPlatformIO_Set_Platform_GetWindowSize(ImGuiPlatformIO* platform_io, void(*user_callback)(ImGuiViewport* vp, ImVec2* out_size))'
		location:  'cimgui'
	},
	VFunc{
		c_name:    'ImGui_ImplNull_Init'
		ret:       'bool'
		signature: 'bool ImGui_ImplNull_Init(void)'
		location:  'imgui_impl_null (declared in c/vimgui.h)'
	},
	VFunc{
		c_name:    'ImGui_ImplNull_Shutdown'
		signature: 'void ImGui_ImplNull_Shutdown(void)'
		location:  'imgui_impl_null (declared in c/vimgui.h)'
	},
	VFunc{
		c_name:    'ImGui_ImplNull_NewFrame'
		signature: 'void ImGui_ImplNull_NewFrame(void)'
		location:  'imgui_impl_null (declared in c/vimgui.h)'
	},
	VFunc{
		c_name:    'ImGui_ImplNullPlatform_Init'
		ret:       'bool'
		signature: 'bool ImGui_ImplNullPlatform_Init(void)'
		location:  'imgui_impl_null (declared in c/vimgui.h)'
	},
	VFunc{
		c_name:    'ImGui_ImplNullPlatform_Shutdown'
		signature: 'void ImGui_ImplNullPlatform_Shutdown(void)'
		location:  'imgui_impl_null (declared in c/vimgui.h)'
	},
	VFunc{
		c_name:    'ImGui_ImplNullPlatform_NewFrame'
		signature: 'void ImGui_ImplNullPlatform_NewFrame(void)'
		location:  'imgui_impl_null (declared in c/vimgui.h)'
	},
	VFunc{
		c_name:    'ImGui_ImplNullRender_Init'
		ret:       'bool'
		signature: 'bool ImGui_ImplNullRender_Init(void)'
		location:  'imgui_impl_null (declared in c/vimgui.h)'
	},
	VFunc{
		c_name:    'ImGui_ImplNullRender_Shutdown'
		signature: 'void ImGui_ImplNullRender_Shutdown(void)'
		location:  'imgui_impl_null (declared in c/vimgui.h)'
	},
	VFunc{
		c_name:    'ImGui_ImplNullRender_NewFrame'
		signature: 'void ImGui_ImplNullRender_NewFrame(void)'
		location:  'imgui_impl_null (declared in c/vimgui.h)'
	},
	VFunc{
		c_name:    'ImGui_ImplNullRender_RenderDrawData'
		params:    ['draw_data &C.ImDrawData']
		ptypes:    ['&C.ImDrawData']
		signature: 'void ImGui_ImplNullRender_RenderDrawData(ImDrawData* draw_data)'
		location:  'imgui_impl_null (declared in c/vimgui.h)'
	},
]

fn main() {
	// Usage: gen [root [out]]: reads root/build/{cimgui,cimplot}, writes into out (default root).
	root := os.real_path(if os.args.len > 1 { os.args[1] } else { '.' })
	out_root := if os.args.len > 2 { os.real_path(os.args[2]) } else { root }
	mut g := new_gen(imgui_target, root, out_root)
	g.build()
	mut pg := new_gen(plot_target, root, out_root)
	pg.use_base(g)
	pg.build()
	stage := os.join_path(out_root, 'build', 'gen-stage')
	os.rmdir_all(stage) or {}
	g.write_all() or { fail(err) }
	pg.write_all() or { fail(err) }
	mut all := g.generated()
	all << pg.generated()
	sync_stage(out_root, all) or { fail(err) }
}

fn fail(err IError) {
	eprintln('gen: ${err}')
	exit(1)
}

fn new_gen(t Target, root string, out_root string) Gen {
	return Gen{
		t:             t
		p:             t.cprefix
		pu:            t.cprefix.to_upper()
		pc:            t.cprefix.capitalize()
		c_suffixed:    t.c_suffixed.clone()
		root:          root
		out_root:      out_root
		cimgui:        os.join_path(root, 'build', t.src)
		enum_out:      strings.new_builder(64 * 1024)
		composite_out: strings.new_builder(16 * 1024)
	}
}

// use_base makes the declarations of the Dear ImGui binding `b` available to this one
// (the ImPlot binding): its structs are not declared again, and its enums are named
// through their module (imgui.MouseButton).
fn (mut g Gen) use_base(b &Gen) {
	for c, en in b.typedef_enum {
		vn := '${b.t.qual}.${b.enum_vname[en]}'
		g.ext_enum[c] = vn
		g.ext_venums[vn] = true
	}
	for n, _ in b.structs {
		g.ext_structs[n] = true
	}
	for n in b.c_suffixed {
		if n !in g.c_suffixed {
			g.c_suffixed << n
		}
	}
	g.base_typedefs = b.typedefs.clone()
	g.base_enumtypes = b.se.enumtypes.clone()
	g.base_typedef_lines = b.typedef_lines.clone()
}

// build reads the inputs and builds every declaration; exits on errors.
fn (mut g Gen) build() {
	g.load() or { fail(err) }
	g.build_enums()
	g.build_structs()
	g.build_funcs()
	if g.errors.len > 0 {
		for e in g.errors {
			eprintln('gen: ${g.t.name}: error: ${e}')
		}
		exit(1)
	}
}

fn (mut g Gen) load() ! {
	out := os.join_path(g.cimgui, 'generator', 'output')
	if !os.exists(out) {
		return error('${out} does not exist; run `make fetch` first')
	}
	g.defs = json2.decode[map[string][]FuncDef](os.read_file(os.join_path(out, 'definitions.json'))!)!
	if g.t.impl {
		g.impl = json2.decode[map[string][]FuncDef](os.read_file(os.join_path(out, 'impl_definitions.json'))!)!
	}
	// cimplot writes `"enumtypes": []` when no enum has an explicit underlying type.
	se_json := os.read_file(os.join_path(out, 'structs_and_enums.json'))!.replace('"enumtypes": []',
		'"enumtypes": {}')
	g.se = json2.decode[StructsAndEnums](se_json)!
	g.typedefs = json2.decode[map[string]string](os.read_file(os.join_path(out, 'typedefs_dict.json'))!)!
	for k, v in g.t.extra_typedefs {
		g.typedefs[k] = v
	}
	g.header = os.read_file(os.join_path(g.cimgui, g.t.header))!
	g.cimgui_rev = git_rev(g.cimgui)
	g.imgui_rev = git_rev(os.join_path(g.cimgui, g.t.sub))
	for line in g.header.split_into_lines() {
		if line.starts_with(g.t.version_line) {
			// `"1.92.8" 19280 from Dear ImGui ...`, `1.1 WIP from implot ...`
			v := line.all_after('version ')
			g.imgui_version = if v.starts_with('"') {
				v.all_before(' ').trim('"')
			} else {
				v.all_before(' from ')
			}
		}
	}
	// Which names are typedefs in C mode, and which template typedefs exist in C++ mode.
	c_mode := g.header.all_after('#ifdef CIMGUI_DEFINE_ENUMS_AND_STRUCTS').all_before('#endif // CIMGUI_DEFINE_ENUMS_AND_STRUCTS')
	for line in c_mode.split_into_lines() {
		l := line.trim_space()
		if l.starts_with('typedef ') || l.starts_with('}') {
			if l.ends_with(';') && !l.contains('(') {
				name := l.trim_right(';').all_after_last(' ').all_after_last('}')
				g.typedef_lines[name] = true
			}
		}
	}
	if !g.header.contains(g.t.cpp_marker) {
		return error('${g.t.header}: no `${g.t.cpp_marker}` (the C++-mode typedefs)')
	}
	for line in g.header.all_after(g.t.cpp_marker).split_into_lines() {
		if line.starts_with('typedef ') && line.ends_with(';') {
			g.cpp_typedefs[line.trim_right(';').all_after_last(' ')] = true
		}
		if line.starts_with('#endif') {
			break
		}
	}
	if g.t.name == 'imgui' {
		g.cpp_typedefs['ImGuiTextRange'] = true
	}
	for k, v in g.base_typedefs {
		if k !in g.typedefs {
			g.typedefs[k] = v
		}
	}
	for k, v in g.base_enumtypes {
		if k !in g.se.enumtypes {
			g.se.enumtypes[k] = v
		}
	}
	for k, _ in g.base_typedef_lines {
		g.typedef_lines[k] = true
	}
}

fn git_rev(dir string) string {
	res := os.exec(['git', '-C', dir, 'rev-parse', 'HEAD'])
	if res.exit_code != 0 {
		return 'unknown'
	}
	return res.output.trim_space()
}

// ---------------------------------------------------------------------------
// names

fn snake(s string) string {
	mut b := strings.new_builder(s.len + 8)
	for i := 0; i < s.len; i++ {
		c := s[i]
		if c >= `A` && c <= `Z` {
			if i > 0 {
				prev := s[i - 1]
				next := if i + 1 < s.len { s[i + 1] } else { u8(0) }
				prev_lower := (prev >= `a` && prev <= `z`) || (prev >= `0` && prev <= `9`)
				prev_upper := prev >= `A` && prev <= `Z`
				next_lower := next >= `a` && next <= `z`
				if prev_lower || (prev_upper && next_lower) {
					b.write_u8(`_`)
				}
			}
			b.write_u8(c + 32)
		} else {
			b.write_u8(c)
		}
	}
	mut r := b.str()
	for r.contains('__') {
		r = r.replace('__', '_')
	}
	return r.trim('_')
}

fn (g &Gen) v_type_name(c_enum string) string {
	n := c_enum.trim_right('_')
	for pre in g.t.enum_prefixes {
		if n.starts_with(pre) {
			return n[pre.len..]
		}
	}
	return n
}

fn param_name(raw string, idx int, mut seen map[string]bool) string {
	mut n := snake(raw.trim_left('_'))
	if n == '' {
		n = 'arg${idx}'
	}
	if n in v_keywords {
		n += '_'
	}
	if n[0] >= `0` && n[0] <= `9` {
		n = 'a' + n
	}
	for (n in seen) {
		n += '_'
	}
	seen[n] = true
	return n
}

// ---------------------------------------------------------------------------
// enums

fn popcount(v i64) int {
	mut n := 0
	mut x := u64(v)
	for x != 0 {
		n += int(x & 1)
		x >>= 1
	}
	return n
}

fn (mut g Gen) build_enums() {
	mut names := g.se.enums.keys()
	names.sort()
	mut vnames := map[string]string{}
	for name in names {
		vn := g.v_type_name(name)
		if vn in vnames {
			g.errors << 'enum name clash: ${name} and ${vnames[vn]} both map to ${vn}'
		}
		vnames[vn] = name
		g.enum_vname[name] = vn
		g.venums[vn] = true
		base := name.trim_right('_')
		g.typedef_enum[base] = name
	}
	// A typedef named after a *Private_ enum must not shadow the public one.
	for name in names {
		if name.ends_with('FlagsPrivate_') {
			g.typedef_enum.delete(name.trim_right('_'))
			public := name.replace('FlagsPrivate_', 'Flags_')
			if public in g.se.enums {
				g.private_of[public] = name
			}
		}
	}
	for name in names {
		g.gen_enum(name)
	}
	for m in g.t.value_coded_masks {
		if m !in g.found_masks {
			g.errors << 'value-coded mask ${m} not found (update value_coded_masks)'
		}
	}
}

fn (g &Gen) enum_field_name(enum_name string, c_name string) string {
	base := enum_name.trim_right('_')
	alt := base.replace('Private', '')
	mut rest := c_name
	if c_name.starts_with(base + '_') {
		rest = c_name[base.len + 1..]
	} else if c_name.starts_with(alt + '_') {
		rest = c_name[alt.len + 1..]
	} else {
		for pre in g.t.enum_prefixes {
			if c_name.starts_with(pre) {
				rest = c_name[pre.len..]
				break
			}
		}
	}
	mut n := snake(rest)
	if n.len > 0 && n[0] >= `0` && n[0] <= `9` {
		n = snake(g.v_type_name(enum_name)) + '_' + n
	}
	if n in v_hard_keywords {
		n += '_'
	}
	return n
}

fn highest_bit(v i64) int {
	mut bit := 0
	for (v >> bit) > 1 {
		bit++
	}
	return bit
}

fn (mut g Gen) gen_enum(name string) {
	vals := g.se.enums[name]
	is_flag_name := name.ends_with('Flags_') || name.ends_with('FlagsPrivate_')
	mut flag_ok := is_flag_name
	mut max_bit := -1
	for v in vals {
		if v.calc_value < 0 {
			flag_ok = false
		}
		if v.calc_value > 0 {
			// highest set bit (composites included, so every bit they use has a member)
			max_bit = int_max(max_bit, highest_bit(v.calc_value))
		}
	}
	if max_bit > 31 {
		flag_ok = false
	}
	if flag_ok {
		g.gen_flag_enum(name)
		return
	}
	vn := g.enum_vname[name]
	loc := g.se.locations[name]
	mut o := strings.new_builder(4096)
	o.writeln('')
	o.writeln('// ${vn} is `${name}` (${loc}).')
	backing := if g.se.enumtypes[name] == 'ImU8' { 'u8' } else { 'i32' }
	mut has_dup := false
	mut values := map[i64]bool{}
	for v in vals {
		if v.calc_value in values {
			has_dup = true
		}
		values[v.calc_value] = true
	}
	if has_dup {
		o.writeln('@[_allow_multiple_values]')
	}
	o.writeln('pub enum ${vn} as ${backing} {')
	mut seen := map[string]bool{}
	for v in vals {
		mut fname := g.enum_field_name(name, v.name)
		for (fname in seen) {
			fname += '_'
		}
		seen[fname] = true
		o.writeln('\t${fname} = ${v.calc_value} // ${v.name}')
		g.enum_checks << EnumCheck{v.name, '${g.t.qual}.${vn}.${fname}', false}
	}
	o.writeln('}')
	g.enum_out.write_string(o.str())
}

// gen_flag_enum writes a `@[flag]` enum: one member per bit, with the bits that ImGui
// leaves unnamed as `reserved_bit_N` so the member positions match the C values. A
// public enum also gets the single-bit members of its *FlagsPrivate_ enum, because
// imgui_internal.h passes those through the public flag type
// (DockBuilderAddNode(id, ImGuiDockNodeFlags_DockSpace)). Multi-bit values, aliases,
// the values of value-coded fields and the private masks are typed constants.
fn (mut g Gen) gen_flag_enum(name string) {
	vn := g.enum_vname[name]
	loc := g.se.locations[name]
	private := g.private_of[name] or { '' }
	mut all := []FlagMember{}
	for v in g.se.enums[name] {
		all << FlagMember{v, name}
	}
	if private != '' {
		for v in g.se.enums[private] {
			all << FlagMember{v, private}
		}
	}
	mut max_bit := -1
	for m in all {
		if m.v.calc_value > 0 && !m.v.name.ends_with('Shift_') {
			max_bit = int_max(max_bit, highest_bit(m.v.calc_value))
		}
	}
	if max_bit > 31 {
		g.errors << '${name}: private flags beyond bit 31'
		return
	}
	// Value-coded fields: `XxxShift_` names the shift of the field `XxxMask_`.
	mut value_masks := map[string]i64{}
	for m in all {
		if m.v.name.ends_with('Shift_') {
			mask := m.v.name.trim_string_right('Shift_') + 'Mask_'
			found := all.filter(it.v.name == mask)
			if found.len == 0 {
				g.errors << '${m.v.name}: no ${mask}'
				continue
			}
			value_masks[mask] = found[0].v.calc_value
		}
		if m.v.name in g.t.value_coded_masks {
			value_masks[m.v.name] = m.v.calc_value
			g.found_masks[m.v.name] = true
		}
	}
	mut bit_name := map[int]string{}
	mut seen := map[string]bool{}
	mut value_members := map[string]bool{}
	mut mask_names := value_masks.keys()
	mask_names.sort()
	for mn in mask_names {
		mv := value_masks[mn]
		group := g.enum_field_name(name, mn).trim_right('_').trim_string_right('_mask')
		for bit in 0 .. 32 {
			if mv & (i64(1) << bit) != 0 {
				bn := '${group}_bit_${bit}'
				bit_name[bit] = bn
				seen[bn] = true
			}
		}
		for m in all {
			if m.v.calc_value > 0 && m.v.calc_value & ~mv == 0 && m.v.name != mn {
				value_members[m.v.name] = true
			}
		}
	}
	mut constants := []FlagMember{}
	mut members := []string{} // C names of the enum members, by bit
	for m in all {
		if m.v.name.ends_with('Shift_') {
			constants << m
			continue
		}
		pc := popcount(m.v.calc_value)
		if m.v.calc_value == 0 {
			continue
		}
		if pc != 1 || m.v.calc_value < 0 || m.v.name in value_members {
			constants << m
			continue
		}
		bit := highest_bit(m.v.calc_value)
		if bit in bit_name {
			// An alias of an already named bit: expose it as a constant.
			constants << m
			continue
		}
		mut fname := g.enum_field_name(m.src, m.v.name)
		for (fname in seen) {
			fname += '_'
		}
		seen[fname] = true
		bit_name[bit] = fname
		g.enum_checks << EnumCheck{m.v.name, '${g.t.qual}.${vn}.${fname}', true}
		members << m.v.name
	}
	mut o := strings.new_builder(4096)
	o.writeln('')
	o.writeln('// ${vn} is `${name}` (${loc}).')
	if private != '' {
		o.writeln('// It also has the single-bit flags of `${private}` (imgui_internal.h).')
	}
	if mask_names.len > 0 {
		o.writeln('// `<field>_bit_N` members are bits of a value-coded field (${mask_names.join(', ')}):')
		o.writeln('// use the `${snake(vn)}_<field>_<value>` constants for it, one value at a time.')
	}
	o.writeln('@[flag]')
	o.writeln('pub enum ${vn} as u32 {')
	for bit in 0 .. max_bit + 1 {
		if bit in bit_name {
			o.writeln('\t${bit_name[bit]} // 1 << ${bit}')
		} else {
			o.writeln('\treserved_bit_${bit}')
		}
	}
	o.writeln('}')
	g.enum_out.write_string(o.str())
	for m in constants {
		mut cname := snake(vn) + '_' + g.enum_field_name(m.src, m.v.name).trim_right('_')
		if prev := g.const_names[cname] {
			if prev == m.v.name {
				continue
			}
			g.errors << 'constant ${cname} would be both ${prev} and ${m.v.name}'
			continue
		}
		g.const_names[cname] = m.v.name
		g.composite_out.writeln('// ${m.v.name} = ${m.v.value}')
		if m.v.name.ends_with('Shift_') {
			g.composite_out.writeln('pub const ${cname} = ${m.v.calc_value}')
			g.enum_checks << EnumCheck{m.v.name, '${g.t.qual}.${cname}', false}
			continue
		}
		if m.v.calc_value < 0 {
			// A mask with every bit set (beyond the named ones): a plain integer.
			g.composite_out.writeln('pub const ${cname} = u32(${u32(m.v.calc_value)})')
			g.enum_checks << EnumCheck{m.v.name, '${g.t.qual}.${cname}', true}
			continue
		}
		mut parts := []string{}
		for bit in 0 .. max_bit + 1 {
			if m.v.calc_value & (i64(1) << bit) != 0 {
				bn := bit_name[bit] or { 'reserved_bit_${bit}' }
				parts << '${vn}.${bn}'
			}
		}
		g.composite_out.writeln('pub const ${cname} = ${parts.join(' | ')}')
		g.enum_checks << EnumCheck{m.v.name, '${g.t.qual}.${cname}', true}
	}
}

// ---------------------------------------------------------------------------
// types

// const_pointee returns T (with cimgui's C-mode spelling, ImVec4 -> ImVec4_c) when the
// C type `ct` is a pointer to const, `const T*` with one level of indirection; '' for
// any other type. V cannot declare const, so a V `&T` is a `T*` in C, and storing a
// `const T*` in it makes gcc warn (-Wdiscarded-qualifiers).
fn const_pointee(ct string, c_suffixed []string) string {
	t := ct.trim_space()
	if !t.starts_with('const ') || !t.ends_with('*') || t.count('*') != 1 || t.contains('(')
		|| t.contains('[') {
		return ''
	}
	mut p := t['const '.len..t.len - 1].trim_space()
	if p in c_suffixed {
		p += '_c'
	}
	return p
}

fn strip_const(t string) string {
	mut s := ' ' + t.trim_space() + ' '
	s = s.replace(' const ', ' ').replace('const*', '*').replace(' const*', '*')
	s = s.replace('*const', '*').replace('const[', '[')
	s = s.trim_space()
	if s.starts_with('struct ') {
		s = s[7..]
	}
	if s.starts_with('enum ') {
		s = s[5..]
	}
	for s.contains('  ') {
		s = s.replace('  ', ' ')
	}
	return s.replace(' *', '*')
}

// narrow_ctype returns the C type of an enum whose C++ underlying type is not int
// (`enum ImGuiSortDirection : ImU8`): cimgui's C mode declares it as a plain, int-sized
// enum, so struct fields and return values of that type do not match C++. '' for any
// other type.
fn (g &Gen) narrow_ctype(ct string) string {
	t := strip_const(ct)
	under := g.se.enumtypes[t] or { return '' }
	return if under == 'int' { '' } else { under }
}

// is_scalar reports whether V type `vt` is a by-value integer, float, bool or enum.
fn (g &Gen) is_scalar(vt string) bool {
	return vt in primitives.values() || vt in g.venums || vt in g.ext_venums
}

fn (mut g Gen) struct_ref(name string) string {
	mut n := name
	if n in g.c_suffixed {
		n += '_c'
	}
	if n !in g.structs && n !in g.se.structs && n.trim_right('_c') !in g.se.structs
		&& n !in g.ext_structs {
		g.used_opaque[n] = true
	}
	return 'C.${n}'
}

// vtype maps a C type (as written in cimgui's JSON) to the V type used in declarations.
// in_param: arrays decay to pointers.
fn (mut g Gen) vtype(ct string, in_param bool) !string {
	mut t := strip_const(ct)
	if t.contains('(*)') || t.contains('(*') {
		return 'voidptr'
	}
	if t == 'va_list' {
		return 'voidptr'
	}
	if t.ends_with(']') {
		if !in_param {
			return error('array type outside a parameter: ${ct}')
		}
		t = t.all_before('[').trim_space() + '*'
	}
	mut stars := 0
	for t.ends_with('*') {
		stars++
		t = t[..t.len - 1].trim_space()
	}
	t = strip_const(t)
	if stars >= 2 && ct.contains('const') {
		// `const char**`, `const char* const items[]`: C does not convert `char**` to a
		// pointer to const pointers, and V has no const, so these are voidptr.
		return 'voidptr'
	}
	if stars >= 1 && (t in ['ImS64', 'ImU64', 'long long', 'unsigned long long'] || g.resolves_to_64(t)) {
		// ImS64/ImU64 are (unsigned) long long; V's i64/u64 are int64_t/uint64_t (long on
		// Linux), so the pointer types differ. Pass `voidptr(&x)`.
		return 'voidptr'
	}
	return g.vtype_base(t, stars, ct)
}

fn (g &Gen) resolves_to_64(name string) bool {
	mut n := name
	for _ in 0 .. 8 {
		td := g.typedefs[n] or { return false }
		if td in ['ImS64', 'ImU64', 'long long', 'unsigned long long'] {
			return true
		}
		n = td
	}
	return false
}

fn (mut g Gen) vtype_base(base string, stars int, orig string) !string {
	amp := '&'.repeat(stars)
	if base == 'void' {
		if stars == 0 {
			return ''
		}
		return '&'.repeat(stars - 1) + 'voidptr'
	}
	if base == 'FILE' {
		return if stars == 1 { 'voidptr' } else { error('unsupported FILE type ${orig}') }
	}
	if base in primitives {
		return amp + primitives[base]
	}
	if base in g.typedef_enum {
		en := g.typedef_enum[base]
		if stars == 0 {
			return g.enum_vname[en]
		}
		// Pointers to an enum-typed value keep the C integer type.
		under := g.typedefs[base] or { g.se.enumtypes[base] or { 'int' } }
		return amp + (primitives[under] or { 'i32' })
	}
	if base in g.ext_enum {
		// An enum of module imgui (the ImPlot binding).
		if stars == 0 {
			return g.ext_enum[base]
		}
		under := g.typedefs[base] or { g.se.enumtypes[base] or { 'int' } }
		return amp + (primitives[under] or { 'i32' })
	}
	if base in g.typedefs {
		td := g.typedefs[base]
		if td.contains('(*)') {
			// Callbacks are voidptr (also pointers to callbacks: a pointer to a function
			// pointer is still an object pointer).
			return 'voidptr'
		}
		if td.starts_with('struct ') {
			return amp + g.struct_ref(td[7..])
		}
		if td.contains('<') || td.contains('::') {
			// A typedef of a template instance (ImBitArrayForNamedKeys).
			return amp + g.struct_ref(base)
		}
		if td == base {
			return error('self typedef ${base}')
		}
		mut inner := strip_const(td)
		mut s2 := stars
		for inner.ends_with('*') {
			s2++
			inner = inner[..inner.len - 1].trim_space()
		}
		return g.vtype_base(inner, s2, orig)
	}
	if base in g.se.structs || base in g.structs || base.trim_string_right('_c') in g.se.structs
		|| base.starts_with('ImVector_') || base in g.typedef_lines || base.starts_with('GLFW') {
		mut n := base
		if n.ends_with('_c') && n.trim_string_right('_c') in g.c_suffixed {
			n = n.trim_string_right('_c')
		}
		return amp + g.struct_ref(n)
	}
	return error('unknown C type `${orig}` (base `${base}`)')
}

// ---------------------------------------------------------------------------
// structs

fn (mut g Gen) build_structs() {
	mut names := g.se.structs.keys()
	names.sort()
	for name in names {
		cname := if name in g.c_suffixed { name + '_c' } else { name }
		g.struct_alias[name] = cname
	}
	for name in names {
		cname := g.struct_alias[name]
		mut fields := []VField{}
		mut seen := map[string]bool{}
		for f in g.se.structs[name] {
			if f.bitfield == '' && !f.name.contains('[') && g.narrow_ctype(f.typ) != '' {
				// 1 byte in C++, int-sized in C mode: reading the C field would include
				// padding bytes that C++ never writes. Accessed through accessors instead.
				vt := g.vtype(f.typ, false) or {
					g.errors << '${name}.${f.name}: ${err}'
					continue
				}
				g.bitfields << BitField{
					strct:  cname
					name:   f.name
					ctyp:   g.narrow_ctype(f.typ)
					vtyp:   vt
					narrow: true
				}
				continue
			}
			if f.bitfield != '' {
				ctyp := strip_const(f.typ)
				vt := g.vtype(ctyp, false) or {
					g.errors << '${name}.${f.name}: ${err}'
					continue
				}
				g.bitfields << BitField{
					strct: cname
					name:  f.name
					ctyp:  ctyp
					vtyp:  vt
				}
				continue
			}
			if f.typ.starts_with('union') {
				for m in parse_members(f.typ.all_after('{').all_before_last('}')) {
					fields << g.make_field(name, m.name, m.typ, m.size) or {
						g.errors << err.msg()
						continue
					}
				}
				continue
			}
			if f.name.contains('[') && f.size <= 0 {
				// Array sized by a template parameter; not reachable from V.
				continue
			}
			fname := f.name.all_before('[')
			if fname in seen {
				continue
			}
			seen[fname] = true
			fields << g.make_field(name, fname, f.typ, if f.name.contains('[') { f.size } else { 0 }) or {
				g.errors << err.msg()
				continue
			}
		}
		cpp := name
		g.structs[cname] = VStruct{
			json_name: name
			c_name:    cname
			typedefd:  true
			fields:    fields
			cpp_name:  cpp
			location:  g.se.locations[name]
		}
	}
	g.template_instances()
	// Everything referenced but not defined is declared as an opaque struct.
	mut opaque := g.used_opaque.keys()
	opaque.sort()
	for n in opaque {
		if n in g.structs {
			continue
		}
		if n.starts_with('ImVector_') || n.starts_with('ImPool_') {
			g.errors << 'template instance ${n} referenced but not found in ${g.t.header}'
			continue
		}
		g.structs[n] = VStruct{
			json_name: n
			c_name:    n
			typedefd:  n in g.typedef_lines || n.starts_with('GLFW')
			opaque:    true
		}
	}
}

struct Member {
mut:
	name string
	typ  string
	size int
}

// parse_members parses `int a; float b[2]; void* c;` (union bodies and the one-line
// template structs in cimgui.h and cimplot.h).
fn parse_members(body string) []Member {
	mut out := []Member{}
	for decl0 in body.split(';') {
		decl := decl0.trim_space()
		if decl == '' {
			continue
		}
		mut name := decl.all_after_last(' ').all_after_last('*')
		mut typ := decl[..decl.len - name.len].trim_space()
		mut size := 0
		if name.contains('[') {
			sz := name.all_after('[').all_before(']')
			size = sz.int()
			if size <= 0 || sz.int().str() != sz {
				size = -1
			}
			name = name.all_before('[')
		}
		out << Member{
			name: name
			typ:  typ
			size: size
		}
	}
	return out
}

fn (mut g Gen) make_field(sname string, fname string, ctyp string, size int) !VField {
	if fname in v_keywords {
		return error('${sname}.${fname}: field name is a V keyword')
	}
	if size < 0 {
		return error('${sname}.${fname}: array size is not a number')
	}
	vt := g.vtype(ctyp, false) or { return error('${sname}.${fname}: ${err}') }
	if vt == '' {
		return error('${sname}.${fname}: void field')
	}
	if size > 0 {
		return VField{
			name:       fname
			vtyp:       '[${size}]${vt}'
			elem:       vt
			array:      true
			const_elem: const_pointee(ctyp, g.c_suffixed)
		}
	}
	return VField{
		name:       fname
		vtyp:       vt
		elem:       vt
		const_elem: const_pointee(ctyp, g.c_suffixed)
	}
}

// template_instances reads the one-line template structs of cimgui.h's C mode, e.g.
// `typedef struct ImVector_ImWchar {int Size;int Capacity;ImWchar* Data;} ImVector_ImWchar;`
fn (mut g Gen) template_instances() {
	c_mode := g.header.all_after('#ifdef CIMGUI_DEFINE_ENUMS_AND_STRUCTS').all_before('#endif // CIMGUI_DEFINE_ENUMS_AND_STRUCTS')
	mut found := []string{}
	for line in c_mode.split_into_lines() {
		if !line.starts_with('typedef struct ') || !line.contains('{') || !line.ends_with(';') {
			continue
		}
		name := line.all_after_last('}').trim(' ;')
		if name in g.structs || name in g.ext_structs {
			continue
		}
		body := line.all_after('{').all_before_last('}')
		mut fields := []VField{}
		for m in parse_members(body) {
			if m.size < 0 {
				continue
			}
			fields << g.make_field(name, m.name, m.typ, m.size) or {
				g.errors << err.msg()
				continue
			}
		}
		g.structs[name] = VStruct{
			json_name: name
			c_name:    name
			typedefd:  true
			fields:    fields
			cpp_name:  if name in g.cpp_typedefs { name } else { '' }
			location:  '${g.t.header} template instance'
		}
		found << name
	}
	if found.len == 0 {
		g.errors << 'no template instances found in ${g.t.header}'
	}
}

// ---------------------------------------------------------------------------
// functions

fn (mut g Gen) build_funcs() {
	g.add_funcs(g.defs, fn (d FuncDef) bool {
		return !d.templated
	})
	if g.t.impl {
		g.add_funcs(g.impl, fn (d FuncDef) bool {
			return d.location.starts_with('imgui_impl_glfw')
				|| d.location.starts_with('imgui_impl_opengl3')
		})
		for f in manual_funcs {
			g.funcs << f
		}
	}
	g.add_unconst_funcs()
	g.funcs.sort(a.c_name < b.c_name)
	for i := 1; i < g.funcs.len; i++ {
		if g.funcs[i].c_name == g.funcs[i - 1].c_name {
			g.errors << 'duplicate function ${g.funcs[i].c_name}'
		}
	}
	// Opaque structs referenced only by functions.
	mut opaque := g.used_opaque.keys()
	opaque.sort()
	for n in opaque {
		if n !in g.structs {
			g.structs[n] = VStruct{
				json_name: n
				c_name:    n
				typedefd:  n in g.typedef_lines || n.starts_with('GLFW')
				opaque:    true
			}
		}
	}
}

// add_unconst_funcs declares vimgui_unconst_T(const T* p) T* (c/vimgui_unconst.h) for
// every T that a function returns or a struct field holds as `const T*`.
fn (mut g Gen) add_unconst_funcs() {
	mut uses := []string{} // `T V-type what`
	for f in g.funcs {
		if f.unconst != '' {
			if f.narrow {
				g.errors << '${f.c_name}: returns a const pointer and uses a narrow enum'
			}
			uses << '${f.unconst}\t${f.ret}\t${f.c_name} return value'
		}
	}
	mut names := g.structs.keys()
	names.sort()
	for n in names {
		for fl in g.structs[n].fields {
			if fl.const_elem != '' {
				uses << '${fl.const_elem}\t${fl.elem}\t${n}.${fl.name}'
			}
		}
	}
	for u in uses {
		parts := u.split('\t')
		t, vt, what := parts[0], parts[1], parts[2]
		if !vt.starts_with('&') && vt != 'voidptr' {
			g.errors << '${what}: const pointer declared as `${vt}` in V'
			continue
		}
		if prev := g.unconst[t] {
			if prev != vt {
				g.errors << '${what}: `const ${t}*` is `${vt}` in V, elsewhere `${prev}`'
			}
			continue
		}
		g.unconst[t] = vt
		g.funcs << VFunc{
			c_name:    '${g.p}_unconst_${t}'
			params:    ['p ${vt}']
			ptypes:    [vt]
			cparams:   ['']
			ret:       vt
			signature: '${t}* ${g.p}_unconst_${t}(const ${t}* p)'
			location:  'generated, c/${g.p}_unconst.h'
		}
	}
}

// scalar_ctype is the C type the C compiler sees for a scalar parameter or return
// value of V type `vt` ('' when it is not a scalar). Narrow enums are called through
// wrappers that use their underlying type.
fn (g &Gen) scalar_ctype(ct string, vt string) string {
	if !g.is_scalar(vt) {
		return ''
	}
	narrow := g.narrow_ctype(ct)
	return if narrow != '' { narrow } else { strip_const(ct) }
}

fn (mut g Gen) add_funcs(defs map[string][]FuncDef, keep fn (FuncDef) bool) {
	mut keys := defs.keys()
	keys.sort()
	for k in keys {
		for d in defs[k] {
			if !keep(d) {
				continue
			}
			mut f := VFunc{
				c_name:    d.ov_cimguiname
				location:  d.location
				signature: '${d.ov_cimguiname}${d.args}'
			}
			mut seen := map[string]bool{}
			for i, a in d.args_t {
				if a.typ.trim_space() == '...' {
					f.variadic = true
					continue
				}
				vt := g.vtype(a.typ, true) or {
					g.errors << '${d.ov_cimguiname} param ${a.name}: ${err}'
					continue
				}
				pn := param_name(a.name, i, mut seen)
				f.params << '${pn} ${vt}'
				f.ptypes << vt
				f.cparams << g.scalar_ctype(a.typ, vt)
				if g.narrow_ctype(a.typ) != '' {
					f.narrow = true
				}
			}
			f.args_t = d.args_t
			if d.constructor {
				f.ret = '&' + g.struct_ref(d.stname)
				f.signature = '${d.stname}* ' + f.signature
			} else {
				rt := if d.ret == '' { 'void' } else { d.ret }
				f.ret = g.vtype(rt, false) or {
					g.errors << '${d.ov_cimguiname} return: ${err}'
					''
				}
				f.ret_c = rt
				f.cret = g.scalar_ctype(rt, f.ret)
				f.unconst = const_pointee(rt, g.c_suffixed)
				if g.narrow_ctype(rt) != '' {
					f.narrow = true
				}
				f.signature = '${rt} ' + f.signature
			}
			g.funcs << f
		}
	}
}

// ---------------------------------------------------------------------------
// output

fn (g &Gen) header_comment(what string) string {
	from := if g.t.name == 'imgui' {
		'cimgui ${g.cimgui_rev}\n// (Dear ImGui ${g.imgui_version}, docking, ${g.imgui_rev})'
	} else {
		'cimplot ${g.cimgui_rev}\n// (ImPlot ${g.imgui_version}, ${g.imgui_rev})'
	}
	return '// Code generated by tools/gen from ${from}. DO NOT EDIT.\n' + '// ${what}\n' +
		'// Regenerate with `make gen`.\n'
}

// vfile is the path of a generated file of the V module.
fn (g &Gen) vfile(name string) string {
	return if g.t.dir == '' { name } else { '${g.t.dir}/${name}' }
}

// test_file is the path of a generated test: tests/gen_<kind>_test.v (imgui),
// tests/gen_plot_<kind>_test.v (plot).
fn (g &Gen) test_file(kind string) string {
	return if g.t.name == 'imgui' {
		'tests/gen_${kind}_test.v'
	} else {
		'tests/gen_${g.t.name}_${kind}_test.v'
	}
}

// v_files lists the generated V files (formatted with v fmt).
fn (g &Gen) v_files() []string {
	return [g.vfile('gen_enums.v'), g.vfile('gen_structs.c.v'), g.vfile('gen_funcs.c.v'),
		g.vfile('gen_bitfields.c.v'), g.test_file('binding'), g.test_file('layout'),
		g.test_file('enum')]
}

// generated lists every file the generator writes for this target, relative to the
// output root.
fn (g &Gen) generated() []string {
	mut out := g.v_files()
	for f in ['bitfields.h', 'narrow.h', 'narrow.cpp', 'unconst.h', 'typecheck.h', 'layout.cpp'] {
		out << 'c/${g.p}_${f}'
	}
	return out
}

// imports is the import block of a generated file of module main (the tests) or of
// the ImPlot module: imgui only where `body` uses it.
fn (g &Gen) imports(body string, in_module bool) string {
	mut out := ''
	if g.t.name != 'imgui' && body.contains('imgui.') {
		out += 'import imgui\n'
	}
	if !in_module {
		out += 'import ${g.t.import_path}\n'
	}
	return if out == '' { '' } else { '\n' + out }
}

fn (mut g Gen) write_all() ! {
	g.write_enums()!
	g.write_structs()!
	g.write_funcs()!
	g.write_bitfields()!
	g.write_narrow()!
	g.write_unconst()!
	g.write_typecheck()!
	g.write_layout_cpp()!
	g.write_binding_test()!
	g.write_layout_test()!
	g.write_enum_test()!
	// Leave the V files vfmt-clean (vfmt aligns struct fields and comments).
	vfiles := g.v_files().map(os.join_path(g.stage_dir(), it))
	res := os.exec([@VEXE, 'fmt', '-w', ...vfiles])
	if res.exit_code != 0 {
		return error('v fmt failed: ${res.output}')
	}
	what := if g.t.name == 'imgui' { '' } else { '${g.t.name}: ' }
	println('gen: ${what}${g.funcs.len} functions (${g.funcs.filter(it.narrow).len} through narrow-enum wrappers), ${g.structs.len} structs, ${g.se.enums.len} enums, ${g.bitfields.len} field accessors, ${g.typecheck_entries().len} scalar type checks, ${g.enum_checks.len} enum value checks')
}

// The files are written to a staging directory first (and formatted there), then
// copied over only when their content changed, so that an unchanged file keeps its
// modification time and make does not rebuild what depends on it.
fn (g &Gen) stage_dir() string {
	return os.join_path(g.out_root, 'build', 'gen-stage')
}

fn (g &Gen) write(rel string, content string) ! {
	if rel !in g.generated() {
		return error('${rel} is missing from the `generated` list')
	}
	path := os.join_path(g.stage_dir(), rel)
	os.mkdir_all(os.dir(path))!
	os.write_file(path, content)!
}

// sync_stage copies the staged files that changed over the ones in out_root.
fn sync_stage(out_root string, generated []string) ! {
	stage := os.join_path(out_root, 'build', 'gen-stage')
	mut written := []string{}
	for rel in generated {
		staged := os.join_path(stage, rel)
		content := os.read_file(staged) or { return error('${rel} was not generated') }
		dest := os.join_path(out_root, rel)
		if os.exists(dest) && os.read_file(dest)! == content {
			continue
		}
		os.mkdir_all(os.dir(dest))!
		os.write_file(dest, content)!
		written << rel
	}
	os.rmdir_all(stage)!
	for rel in written {
		println('gen: wrote ${rel}')
	}
	println('gen: ${written.len} of ${generated.len} files changed')
}

// module_file assembles a generated file of the V module: header comment, module
// clause, imports and body.
fn (g &Gen) module_file(comment string, body string) string {
	return g.header_comment(comment) + 'module ${g.t.vmod}\n' + g.imports(body, true) + body
}

fn (mut g Gen) write_enums() ! {
	mut o := strings.new_builder(128 * 1024)
	o.write_string(g.enum_out.str())
	o.writeln('')
	o.writeln('// Multi-bit values and aliases of the flag enums.')
	o.write_string(g.composite_out.str())
	lib := if g.t.name == 'imgui' { 'Dear ImGui' } else { 'ImPlot' }
	g.write(g.vfile('gen_enums.v'), g.module_file('${lib} enums. Flag enums are `@[flag]` V enums (combine with `|`);\n// unnamed bits are `reserved_bit_N`, and multi-bit values are constants below.',
		o.str()))!
}

fn (g &Gen) struct_decl_name(s VStruct) string {
	return 'C.${s.c_name}'
}

fn (mut g Gen) write_structs() ! {
	mut o := strings.new_builder(256 * 1024)
	mut names := g.structs.keys()
	names.sort()
	for n in names {
		s := g.structs[n]
		o.writeln('')
		if s.location != '' {
			o.writeln('// ${s.c_name} (${s.location})')
		}
		if s.typedefd {
			o.writeln('@[typedef]')
		}
		if s.fields.len == 0 {
			o.writeln('pub struct C.${s.c_name} {}')
			continue
		}
		o.writeln('pub struct C.${s.c_name} {')
		o.writeln('pub mut:')
		for f in s.fields {
			o.writeln('\t${f.name} ${f.vtyp}')
		}
		o.writeln('}')
	}
	comment := if g.t.name == 'imgui' {
		"C declarations of every Dear ImGui struct (cimgui.h, C mode). V uses the C\n// definitions, so the layout is always the C compiler's. Bit-fields are left out;\n// use the accessors in gen_bitfields.c.v."
	} else {
		"C declarations of every ImPlot struct (cimplot.h, C mode). V uses the C\n// definitions, so the layout is always the C compiler's. The Dear ImGui structs they\n// use (C.ImVec2_c, ...) are declared by module imgui. Bit-fields are left out;\n// use the accessors in gen_bitfields.c.v."
	}
	g.write(g.vfile('gen_structs.c.v'), g.module_file(comment, o.str()))!
}

fn (mut g Gen) write_funcs() ! {
	mut o := strings.new_builder(512 * 1024)
	for f in g.funcs {
		o.writeln('')
		o.writeln('// ${f.signature} [${f.location}]')
		mut params := f.params.join(', ')
		if f.variadic {
			params = if params == '' { '...' } else { params + ', ...' }
		}
		ret := if f.ret == '' { '' } else { ' ' + f.ret }
		o.writeln('fn C.${f.c_name}(${params})${ret}')
	}
	comment := if g.t.name == 'imgui' {
		'C declarations of every cimgui function (all overloads, by their cimgui\n// name) and of the GLFW and OpenGL 3 backends. Call them as `C.igButton(...)`.\n// Format-string functions (igText, ...) are variadic: never pass a V string as the format.'
	} else {
		'C declarations of every cimplot function (all overloads, by their cimplot\n// name, including the per-type instances of the templates: ImPlot_PlotLine_FloatPtrInt,\n// ...). Call them as `C.ImPlot_BeginPlot(...)`. Format-string functions\n// (ImPlot_Annotation_Str, ...) are variadic: never pass a V string as the format.'
	}
	g.write(g.vfile('gen_funcs.c.v'), g.module_file(comment, o.str()))!
}

fn (mut g Gen) write_bitfields() ! {
	mut h := strings.new_builder(32 * 1024)
	h.write_string(g.header_comment("Accessors for the struct fields that V cannot declare: C bit-fields, and fields\n// of a narrow enum type (1 byte in C++, int-sized in cimgui's C mode), which are\n// read and written as their underlying type."))
	h.writeln('#ifndef ${g.pu}_BITFIELDS_H')
	h.writeln('#define ${g.pu}_BITFIELDS_H')
	h.writeln('')
	h.writeln('#include <stddef.h>')
	h.writeln('')
	mut o := strings.new_builder(32 * 1024)
	for b in g.bitfields {
		if b.narrow {
			h.writeln('static inline ${b.ctyp} ${g.p}_${b.strct}_get_${b.name}(const ${b.strct}* self) { return *(const ${b.ctyp}*)&self->${b.name}; }')
			h.writeln('static inline void ${g.p}_${b.strct}_set_${b.name}(${b.strct}* self, ${b.ctyp} v) { *(${b.ctyp}*)&self->${b.name} = v; }')
			h.writeln('#define ${g.p}_offsetof_${b.strct}_${b.name} offsetof(${b.strct}, ${b.name})')
		} else {
			h.writeln('static inline ${b.ctyp} ${g.p}_${b.strct}_get_${b.name}(const ${b.strct}* self) { return self->${b.name}; }')
			h.writeln('static inline void ${g.p}_${b.strct}_set_${b.name}(${b.strct}* self, ${b.ctyp} v) { self->${b.name} = v; }')
		}
		what := if b.narrow { 'narrow enum field' } else { 'bit-field' }
		o.writeln('')
		o.writeln('fn C.${g.p}_${b.strct}_get_${b.name}(self &C.${b.strct}) ${b.vtyp}')
		o.writeln('fn C.${g.p}_${b.strct}_set_${b.name}(self &C.${b.strct}, v ${b.vtyp})')
		o.writeln('')
		o.writeln('// get_${snake(b.name)} reads the ${what} `${b.strct}.${b.name}`.')
		o.writeln('pub fn (self &C.${b.strct}) get_${snake(b.name)}() ${b.vtyp} {')
		o.writeln('\treturn C.${g.p}_${b.strct}_get_${b.name}(self)')
		o.writeln('}')
		o.writeln('')
		o.writeln('// set_${snake(b.name)} writes the ${what} `${b.strct}.${b.name}`.')
		o.writeln('pub fn (mut self C.${b.strct}) set_${snake(b.name)}(v ${b.vtyp}) {')
		o.writeln('\tC.${g.p}_${b.strct}_set_${b.name}(self, v)')
		o.writeln('}')
	}
	h.writeln('')
	h.writeln('#endif // ${g.pu}_BITFIELDS_H')
	g.write('c/${g.p}_bitfields.h', h.str())!
	g.write(g.vfile('gen_bitfields.c.v'), g.module_file('Field accessors: `C.${g.p}_<Struct>_get_<Field>(p)` / `_set_<Field>(p, v)`,\n// also as methods `p.get_<field>()` / `p.set_<field>(v)`, for C bit-fields and for\n// fields of a narrow enum type (ImGuiTableColumnSortSpecs.SortDirection).',
		o.str()))!
}

// write_narrow writes C++ wrappers for the functions that take or return a narrow
// enum, and a C header that redirects the cimgui names to them. In C++ such an enum
// is returned in one byte (the rest of the register is garbage), while cimgui's C mode
// declares an int-sized enum; the wrappers use the underlying type on both sides.
fn (mut g Gen) write_narrow() ! {
	mut h := strings.new_builder(4096)
	h.write_string(g.header_comment("Redirects the ${g.t.src} functions that use a narrow enum (1 byte in C++,\n// int-sized in cimgui's C mode) to the wrappers in ${g.p}_narrow.cpp."))
	h.writeln('#ifndef ${g.pu}_NARROW_H')
	h.writeln('#define ${g.pu}_NARROW_H')
	h.writeln('')
	mut c := strings.new_builder(4096)
	c.write_string(g.header_comment("C++ wrappers for the ${g.t.src} functions that use a narrow enum, with the\n// enum's underlying type in the signature (see ${g.p}_narrow.h)."))
	for inc in g.t.cpp_includes {
		if !inc.starts_with('misc/') {
			c.writeln('#include "${inc}"')
		}
	}
	c.writeln('')
	c.writeln('extern "C" {')
	for f in g.funcs {
		if !f.narrow {
			continue
		}
		mut params := []string{}
		mut args := []string{}
		for a in f.args_t {
			t := a.typ.trim_space()
			if t.contains('[') || t.contains('(') || t == '...' || strip_const(t).trim_right('*') in g.c_suffixed {
				g.errors << '${f.c_name}: narrow-enum wrapper cannot pass `${t}`'
				continue
			}
			narrow := g.narrow_ctype(t)
			if narrow != '' {
				params << '${narrow} ${a.name}'
				args << '(${strip_const(t)})${a.name}'
			} else {
				params << '${t} ${a.name}'
				args << a.name
			}
		}
		ret_narrow := g.narrow_ctype(f.ret_c)
		ret := if ret_narrow != '' { ret_narrow } else { f.ret_c }
		if strip_const(ret).trim_right('*') in g.c_suffixed {
			g.errors << '${f.c_name}: narrow-enum wrapper cannot return `${ret}`'
		}
		plist := if params.len == 0 { 'void' } else { params.join(', ') }
		call := '${f.c_name}(${args.join(', ')})'
		body := if ret == 'void' {
			'${call};'
		} else if ret_narrow != '' {
			'return (${ret})${call};'
		} else {
			'return ${call};'
		}
		c.writeln('${ret} ${g.p}_${f.c_name}(${plist}) { ${body} }')
		h.writeln('CIMGUI_API ${ret} ${g.p}_${f.c_name}(${plist});')
		h.writeln('#define ${f.c_name} ${g.p}_${f.c_name}')
	}
	c.writeln('}')
	h.writeln('')
	h.writeln('#endif // ${g.pu}_NARROW_H')
	g.write('c/${g.p}_narrow.h', h.str())!
	g.write('c/${g.p}_narrow.cpp', c.str())!
}

// write_unconst writes c/${g.p}_unconst.h: V cannot declare a const return type, so
// for `fn C.igGetClipboardText() &char` V stores the `const char*` result in a
// `char*` and gcc warns (-Wdiscarded-qualifiers). The header redirects every function
// that returns a `const T*` through ${g.p}_unconst_T(const T* p), which returns a `T*`.
// The C compiler still checks the pointee type: passing a pointer to anything other
// than T is an incompatible-pointer-types error. Struct fields cannot be redirected;
// read them with `C.${g.p}_unconst_T(p.Field)` where the warning matters.
fn (mut g Gen) write_unconst() ! {
	mut h := strings.new_builder(8192)
	h.write_string(g.header_comment('Redirects the ${g.t.src} functions that return a `const T*` through\n// ${g.p}_unconst_T(), so V can store the result in its `&T` (a `T*` in C) without a\n// -Wdiscarded-qualifiers warning; the pointee type is still checked by the C compiler.\n// Included at the end of ${g.p}.h (C only).'))
	h.writeln('#ifndef ${g.pu}_UNCONST_H')
	h.writeln('#define ${g.pu}_UNCONST_H')
	h.writeln('#ifndef __cplusplus')
	h.writeln('')
	mut types := g.unconst.keys()
	types.sort()
	for t in types {
		h.writeln('static inline ${t}* ${g.p}_unconst_${t}(const ${t}* p) { return (${t}*)p; }')
	}
	h.writeln('')
	for f in g.funcs {
		if f.unconst == '' {
			continue
		}
		if f.unconst !in g.unconst {
			g.errors << '${f.c_name}: no ${g.p}_unconst_${f.unconst}'
			continue
		}
		h.writeln('#define ${f.c_name}(...) ${g.p}_unconst_${f.unconst}(${f.c_name}(__VA_ARGS__))')
	}
	h.writeln('')
	h.writeln('#endif // __cplusplus')
	h.writeln('#endif // ${g.pu}_UNCONST_H')
	if g.errors.len > 0 {
		return error(g.errors.join('; '))
	}
	g.write('c/${g.p}_unconst.h', h.str())!
}

// A scalar whose C type (as the C compiler sees the called prototype, or the field)
// must have the size, float-ness and signedness of the V type that declares it.
struct TypeCheck {
	what string
	ctyp string // C type expression
	vtyp string // V type, qualified for use outside the module
}

fn (g &Gen) qualified(vt string) string {
	if vt.starts_with('[') {
		return vt.all_before(']') + ']' + g.qualified(vt.all_after(']'))
	}
	if vt in g.venums {
		return '${g.t.qual}.' + vt
	}
	return vt
}

// test_source assembles a generated test (module main) from its header comment and body.
fn (g &Gen) test_source(head string, body string) string {
	return head + 'module main\n' + g.imports(body, false) + body
}

fn (g &Gen) typecheck_entries() []TypeCheck {
	mut out := []TypeCheck{}
	for f in g.funcs {
		for i, t in f.ptypes {
			if i < f.cparams.len && f.cparams[i] != '' {
				out << TypeCheck{'${f.c_name} parameter ${i + 1}', f.cparams[i], g.qualified(t)}
			}
		}
		if f.cret != '' {
			out << TypeCheck{'${f.c_name} return value', f.cret, g.qualified(f.ret)}
		}
	}
	mut names := g.structs.keys()
	names.sort()
	for n in names {
		s := g.structs[n]
		for f in s.fields {
			if !g.is_scalar(f.elem) {
				continue
			}
			idx := if f.array { '[0]' } else { '' }
			out << TypeCheck{'${s.c_name}.${f.name}', '__typeof__(((${s.c_name}*)0)->${f.name}${idx})', g.qualified(f.elem)}
		}
	}
	for b in g.bitfields {
		out << TypeCheck{'${g.p}_${b.strct}_get_${b.name} return value', b.ctyp, g.qualified(b.vtyp)}
	}
	return out
}

fn (mut g Gen) write_typecheck() ! {
	mut h := strings.new_builder(128 * 1024)
	h.write_string(g.header_comment('For tests/gen_binding_test.v only: size, float-ness and signedness of the C type\n// of every scalar parameter, return value and struct field that V declares.'))
	h.writeln('#ifndef ${g.pu}_TYPECHECK_H')
	h.writeln('#define ${g.pu}_TYPECHECK_H')
	h.writeln('')
	h.writeln('#define ${g.pu}_TC(T) { (long long)sizeof(T), (T)1.5 > 1, (T)-1 < (T)1 }')
	h.writeln('')
	h.writeln('#pragma GCC diagnostic push')
	h.writeln('#pragma GCC diagnostic ignored "-Wtype-limits"')
	// clang (macOS) has no -Wbool-compare, and warns about an unknown one
	h.writeln('#ifndef __clang__')
	h.writeln('#pragma GCC diagnostic ignored "-Wbool-compare"')
	h.writeln('#endif')
	h.writeln('static const long long ${g.p}_typecheck_table[][3] = {')
	for e in g.typecheck_entries() {
		h.writeln('\t${g.pu}_TC(${e.ctyp}), // ${e.what}')
	}
	h.writeln('};')
	h.writeln('#pragma GCC diagnostic pop')
	h.writeln('')
	h.writeln('// k: 0 sizeof, 1 is a floating type, 2 is signed.')
	h.writeln('static inline long long ${g.p}_typecheck(int i, int k) { return ${g.p}_typecheck_table[i][k]; }')
	h.writeln('static inline int ${g.p}_typecheck_count(void) { return (int)(sizeof(${g.p}_typecheck_table) / sizeof(${g.p}_typecheck_table[0])); }')
	h.writeln('')
	h.writeln('#endif // ${g.pu}_TYPECHECK_H')
	g.write('c/${g.p}_typecheck.h', h.str())!
}

// A layout entry: "Struct" (sizeof), "Struct.Field" (offsetof) or "Struct.Field:size"
// (sizeof the field), with the C++ expression and the V expression (C mode for the
// offsets, the V-declared field type for the sizes).
struct LayoutEntry {
	name string
	cpp  string
	v    string
}

fn (g &Gen) layout_entries() []LayoutEntry {
	// Only structs that exist under the same name in C++ (C++ mode of cimgui.h provides
	// the template typedefs).
	mut out := []LayoutEntry{}
	mut names := g.structs.keys()
	names.sort()
	for n in names {
		s := g.structs[n]
		if s.opaque || s.cpp_name == '' {
			continue
		}
		cn := s.c_name
		out << LayoutEntry{cn, 'sizeof(${s.cpp_name})', 'sizeof(C.${cn})'}
		for f in s.fields {
			if f.name == '_' + f.vtyp.trim_string_left('C.') {
				// cimgui's C stand-in for a C++ base class (ImGuiViewportP : ImGuiViewport).
				base := f.vtyp.trim_string_left('C.')
				out << LayoutEntry{'${cn}.${f.name}', '0', '__offsetof(C.${cn}, ${f.name})'}
				out << LayoutEntry{'${cn}.${f.name}:size', 'sizeof(${base})', 'sizeof(${f.vtyp})'}
				continue
			}
			out << LayoutEntry{'${cn}.${f.name}', 'offsetof(${s.cpp_name}, ${f.name})', '__offsetof(C.${cn}, ${f.name})'}
			out << LayoutEntry{'${cn}.${f.name}:size', 'sizeof(((${s.cpp_name}*)0)->${f.name})', 'sizeof(${g.qualified(f.vtyp)})'}
		}
		for b in g.bitfields {
			if b.narrow && b.strct == cn {
				out << LayoutEntry{'${cn}.${b.name}', 'offsetof(${s.cpp_name}, ${b.name})', 'C.${g.p}_offsetof_${cn}_${b.name}'}
				out << LayoutEntry{'${cn}.${b.name}:size', 'sizeof(((${s.cpp_name}*)0)->${b.name})', 'sizeof(${g.qualified(b.vtyp)})'}
			}
		}
	}
	return out
}

fn (mut g Gen) write_layout_cpp() ! {
	mut o := strings.new_builder(128 * 1024)
	o.write_string(g.header_comment('The C++ side of the layout check: sizeof/offsetof of every struct and field\n// as the C++ compiler sees them (${g.test_file('layout')} compares with the C side).'))
	o.writeln('#include <stddef.h>')
	o.writeln('#include <string.h>')
	for inc in g.t.cpp_includes {
		o.writeln('#include "${inc}"')
	}
	o.writeln('')
	o.writeln('#pragma GCC diagnostic ignored "-Winvalid-offsetof"')
	o.writeln('')
	o.writeln('struct ${g.pc}LayoutEntry { const char* name; long long value; };')
	o.writeln('')
	o.writeln('static const ${g.pc}LayoutEntry ${g.p}_layout_table[] = {')
	for e in g.layout_entries() {
		o.writeln('\t{"${e.name}", (long long)${e.cpp}},')
	}
	o.writeln('};')
	o.writeln('')
	o.writeln('// ${g.p}_cpp_layout returns the value of "Struct", "Struct.Field" or "Struct.Field:size",')
	o.writeln('// or -1.')
	o.writeln('extern "C" long long ${g.p}_cpp_layout(const char* name) {')
	o.writeln('\tfor (size_t i = 0; i < sizeof(${g.p}_layout_table) / sizeof(${g.p}_layout_table[0]); i++)')
	o.writeln('\t\tif (strcmp(${g.p}_layout_table[i].name, name) == 0)')
	o.writeln('\t\t\treturn ${g.p}_layout_table[i].value;')
	o.writeln('\treturn -1;')
	o.writeln('}')
	o.writeln('')
	o.writeln('extern "C" int ${g.p}_cpp_layout_count(void) {')
	o.writeln('\treturn (int)(sizeof(${g.p}_layout_table) / sizeof(${g.p}_layout_table[0]));')
	o.writeln('}')
	g.write('c/${g.p}_layout.cpp', o.str())!
}

fn zero_var_name(vt string) string {
	mut b := strings.new_builder(32)
	b.write_string('z_')
	for c in vt {
		if c == `&` {
			b.write_string('p')
		} else if (c >= `a` && c <= `z`) || (c >= `0` && c <= `9`) {
			b.write_u8(c)
		} else if c >= `A` && c <= `Z` {
			b.write_u8(c + 32)
		} else {
			b.write_u8(`_`)
		}
	}
	return b.str()
}

fn (g &Gen) zero_value(vt string) string {
	if vt.starts_with('&') {
		return 'unsafe { ${vt}(nil) }'
	}
	if vt == 'voidptr' {
		return 'voidptr(unsafe { nil })'
	}
	if vt == 'bool' {
		return 'false'
	}
	if vt in ['i8', 'i16', 'i32', 'i64', 'u8', 'u16', 'u32', 'u64', 'f32', 'f64', 'char', 'uint'] {
		return '${vt}(0)'
	}
	if vt.starts_with('C.') {
		return '${vt}{}'
	}
	// V enums
	return 'unsafe { ${vt}(0) }'
}

const signed_v_types = ['i8', 'i16', 'i32', 'i64', 'f32', 'f64', 'char']

fn (mut g Gen) write_binding_test() ! {
	head := g.header_comment('Strict binding check: calls every generated C function with typed arguments and\n// reads every struct field into a typed variable, so the C compiler checks each V\n// declaration against ${g.t.header} (pointer and struct types; the calls never run).\n// C converts scalars silently, so test_scalar_types_match_c compares the size,\n// float-ness and signedness of every scalar parameter, return value and field with\n// its C type (c/${g.p}_typecheck.h). Compile with:\n//   v -cc gcc -gc none -cstrict -cflags "-Werror=incompatible-pointer-types -Werror=int-conversion" test ${g.test_file('binding')}')
	mut o := strings.new_builder(512 * 1024)
	o.writeln('')
	o.writeln('#include "${g.p}_typecheck.h"')
	o.writeln('')
	o.writeln('fn C.${g.p}_typecheck(i i32, k i32) i64')
	o.writeln('fn C.${g.p}_typecheck_count() i32')
	o.writeln('')
	o.writeln('// Keeps the import used: the functions below only use C declarations.')
	o.writeln('const flag_type_check = ${g.t.flag_sample}')
	o.writeln('')
	// zero variables
	mut types := map[string]bool{}
	for f in g.funcs {
		for t in f.ptypes {
			types[t] = true
		}
	}
	mut tlist := types.keys()
	tlist.sort()
	o.writeln('fn call_every_function(really bool) int {')
	o.writeln('\tif !really {')
	o.writeln('\t\treturn ${g.funcs.len}')
	o.writeln('\t}')
	for t in tlist {
		o.writeln('\t${zero_var_name(t)} := ${g.zero_value(g.qualified(t))}')
	}
	for i, f in g.funcs {
		mut args := []string{}
		for t in f.ptypes {
			args << zero_var_name(t)
		}
		call := 'C.${f.c_name}(${args.join(', ')})'
		if f.ret == '' {
			o.writeln('\t${call}')
		} else {
			o.writeln('\tr${i} := ${call}')
			o.writeln('\t_ = r${i}')
		}
	}
	o.writeln('\treturn ${g.funcs.len}')
	o.writeln('}')
	o.writeln('')
	o.writeln('fn call_every_bitfield_accessor(really bool) int {')
	o.writeln('\tif !really {')
	o.writeln('\t\treturn ${g.bitfields.len}')
	o.writeln('\t}')
	for i, b in g.bitfields {
		o.writeln('\tb${i} := C.${g.p}_${b.strct}_get_${b.name}(unsafe { &C.${b.strct}(nil) })')
		o.writeln('\tC.${g.p}_${b.strct}_set_${b.name}(unsafe { &C.${b.strct}(nil) }, b${i})')
	}
	o.writeln('\treturn ${g.bitfields.len}')
	o.writeln('}')
	mut names := g.structs.keys()
	names.sort()
	mut nfields := 0
	mut field_fns := []string{}
	for n in names {
		s := g.structs[n]
		if s.fields.len == 0 {
			continue
		}
		fname := 'read_fields_${snake(s.c_name)}'
		field_fns << fname
		o.writeln('')
		o.writeln('fn ${fname}(p &C.${s.c_name}) int {')
		for i, f in s.fields {
			idx := if f.array { '[0]' } else { '' }
			// The variable gets the V-declared type; C checks the assignment from the real
			// field (a `const T*` field through ${g.p}_unconst_T, which checks T).
			if f.const_elem != '' {
				o.writeln('\tfld_${i} := C.${g.p}_unconst_${f.const_elem}(p.${f.name}${idx})')
			} else {
				o.writeln('\tfld_${i} := p.${f.name}${idx}')
			}
			o.writeln('\t_ = fld_${i}')
			nfields++
		}
		o.writeln('\treturn ${s.fields.len}')
		o.writeln('}')
	}
	o.writeln('')
	o.writeln('fn read_every_field(really bool) int {')
	o.writeln('\tif !really {')
	o.writeln('\t\treturn ${nfields}')
	o.writeln('\t}')
	o.writeln('\tmut n := 0')
	for fname in field_fns {
		o.writeln('\tn += ${fname}(unsafe { nil })')
	}
	o.writeln('\treturn n')
	o.writeln('}')
	o.writeln('')
	o.writeln('struct TypeCheck {')
	o.writeln('\twhat   string')
	o.writeln('\tsize   i64')
	o.writeln('\tfloat  bool')
	o.writeln('\tsigned int // -1: not compared (V flag enums are u32, C flag typedefs int)')
	o.writeln('}')
	o.writeln('')
	o.writeln('fn v_scalar_types() []TypeCheck {')
	o.writeln('\treturn [')
	tcs := g.typecheck_entries()
	for e in tcs {
		float := e.vtyp in ['f32', 'f64']
		signed := if e.vtyp.contains('.') {
			-1
		} else if e.vtyp in signed_v_types {
			1
		} else {
			0
		}
		o.writeln("\t\tTypeCheck{'${e.what}', i64(sizeof(${e.vtyp})), ${float}, ${signed}},")
	}
	o.writeln('\t]')
	o.writeln('}')
	o.writeln('')
	o.writeln('fn test_every_function_is_declared() {')
	o.writeln('\tassert call_every_function(false) == ${g.funcs.len}')
	o.writeln('}')
	o.writeln('')
	o.writeln('fn test_every_bitfield_accessor_is_declared() {')
	o.writeln('\tassert call_every_bitfield_accessor(false) == ${g.bitfields.len}')
	o.writeln('}')
	o.writeln('')
	o.writeln('fn test_every_field_is_declared() {')
	o.writeln('\tassert read_every_field(false) == ${nfields}')
	o.writeln('\tassert int(flag_type_check) == 1')
	o.writeln('}')
	o.writeln('')
	o.writeln('fn test_scalar_types_match_c() {')
	o.writeln('\tchecks := v_scalar_types()')
	o.writeln('\tassert checks.len == ${tcs.len}')
	o.writeln('\tassert int(C.${g.p}_typecheck_count()) == checks.len')
	o.writeln('\tmut bad := []string{}')
	o.writeln('\tfor i, t in checks {')
	o.writeln('\t\tsize := C.${g.p}_typecheck(i32(i), 0)')
	o.writeln('\t\tfloat := C.${g.p}_typecheck(i32(i), 1) != 0')
	o.writeln('\t\tsigned := int(C.${g.p}_typecheck(i32(i), 2))')
	o.writeln('\t\tif size != t.size || float != t.float || (t.signed >= 0 && signed != t.signed) {')
	o.writeln("\t\t\tbad << '\${t.what}: C size \${size} float \${float} signed \${signed}, V size \${t.size} float \${t.float} signed \${t.signed}'")
	o.writeln('\t\t}')
	o.writeln('\t}')
	o.writeln("\tassert bad.len == 0, bad.join('\\n')")
	o.writeln('}')
	g.write(g.test_file('binding'), g.test_source(head, o.str()))!
}

fn (mut g Gen) write_layout_test() ! {
	lib := if g.t.name == 'imgui' { 'Dear ImGui' } else { 'ImPlot' }
	head := g.header_comment("Layout check: sizeof/offsetof of every struct and field as V's C compiler sees\n// them (${g.t.header}, C mode), and the size of every V-declared field type, must equal\n// what the C++ compiler that built ${lib} sees.")
	mut o := strings.new_builder(256 * 1024)
	o.writeln('')
	o.writeln('fn C.${g.p}_cpp_layout(name &char) i64')
	o.writeln('fn C.${g.p}_cpp_layout_count() i32')
	o.writeln('')
	o.writeln('struct Entry {')
	o.writeln('\tname  string')
	o.writeln('\tvalue i64')
	o.writeln('}')
	o.writeln('')
	o.writeln('fn c_side() []Entry {')
	o.writeln('\treturn [')
	entries := g.layout_entries()
	for e in entries {
		o.writeln("\t\tEntry{'${e.name}', i64(${e.v})},")
	}
	o.writeln('\t]')
	o.writeln('}')
	o.writeln('')
	o.writeln('fn test_layout_matches_cpp() {')
	o.writeln('\t_ = ${g.t.flag_sample}')
	o.writeln('\tentries := c_side()')
	o.writeln('\tassert entries.len == ${entries.len}')
	o.writeln('\tassert int(C.${g.p}_cpp_layout_count()) == entries.len')
	o.writeln('\tmut bad := []string{}')
	o.writeln('\tfor e in entries {')
	o.writeln('\t\tcpp := C.${g.p}_cpp_layout(&char(e.name.str))')
	o.writeln('\t\tif cpp != e.value {')
	o.writeln("\t\t\tbad << '\${e.name}: C \${e.value}, C++ \${cpp}'")
	o.writeln('\t\t}')
	o.writeln('\t}')
	o.writeln("\tassert bad.len == 0, bad.join('\\n')")
	o.writeln('}')
	g.write(g.test_file('layout'), g.test_source(head, o.str()))!
}

fn (mut g Gen) write_enum_test() ! {
	head := g.header_comment('Enum check: every V enum member and constant generated for a C enumerator has\n// its value (flag enums compared as u32).')
	mut o := strings.new_builder(128 * 1024)
	o.writeln('')
	o.writeln('struct EnumValue {')
	o.writeln('\tname string')
	o.writeln('\tv    i64')
	o.writeln('\tc    i64')
	o.writeln('}')
	o.writeln('')
	o.writeln('fn enum_values() []EnumValue {')
	o.writeln('\treturn [')
	for e in g.enum_checks {
		if e.flag {
			o.writeln("\t\tEnumValue{'${e.c_name}', i64(u32(${e.v_expr})), i64(u32(C.${e.c_name}))},")
		} else {
			o.writeln("\t\tEnumValue{'${e.c_name}', i64(${e.v_expr}), i64(C.${e.c_name})},")
		}
	}
	o.writeln('\t]')
	o.writeln('}')
	o.writeln('')
	o.writeln('fn test_enum_values_match_c() {')
	o.writeln('\tvalues := enum_values()')
	o.writeln('\tassert values.len == ${g.enum_checks.len}')
	o.writeln('\tmut bad := []string{}')
	o.writeln('\tfor e in values {')
	o.writeln('\t\tif e.v != e.c {')
	o.writeln("\t\t\tbad << '\${e.name}: V \${e.v}, C \${e.c}'")
	o.writeln('\t\t}')
	o.writeln('\t}')
	o.writeln("\tassert bad.len == 0, bad.join('\\n')")
	o.writeln('}')
	g.write(g.test_file('enum'), g.test_source(head, o.str()))!
}
