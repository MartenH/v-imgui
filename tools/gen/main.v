// gen - generates the raw V binding of Dear ImGui from cimgui's JSON description.
//
// Usage: v run tools/gen [repo_root]
//
// Inputs (all from the pinned checkout in build/cimgui):
//   generator/output/definitions.json       every cimgui function
//   generator/output/impl_definitions.json  backend functions (only GLFW + OpenGL 3 are used)
//   generator/output/structs_and_enums.json structs, enums and their fields
//   generator/output/typedefs_dict.json     scalar, callback and struct typedefs
//   cimgui.h                                template instances (ImVector_*) and typedef checks
//
// Outputs (committed; the output only depends on the inputs, so regenerating is a no-op
// unless cimgui changes):
//   gen_enums.v, gen_structs.c.v, gen_funcs.c.v, gen_bitfields.c.v
//   c/vimgui_bitfields.h, c/vimgui_layout.cpp
//   tests/gen_binding_test.v, tests/gen_layout_test.v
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
}

struct BitField {
mut:
	strct string // C struct name (as V uses it)
	name  string
	ctyp  string // C type used by the accessor
	vtyp  string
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
}

struct Gen {
mut:
	root          string
	cimgui        string
	cimgui_rev    string
	imgui_rev     string
	imgui_version string
	defs          map[string][]FuncDef
	impl          map[string][]FuncDef
	se            StructsAndEnums
	typedefs      map[string]string
	header        string
	typedef_lines map[string]bool   // names that cimgui.h typedefs in C mode
	enum_vname    map[string]string // C enum name -> V enum name
	enum_flag     map[string]bool
	typedef_enum  map[string]string  // C typedef (ImGuiWindowFlags) -> C enum (ImGuiWindowFlags_)
	structs       map[string]VStruct // keyed by C name
	struct_alias  map[string]string  // json/C++ name -> C name (ImVec2 -> ImVec2_c)
	bitfields     []BitField
	funcs         []VFunc
	errors        []string
	used_opaque   map[string]bool
	cpp_typedefs  map[string]bool // template typedef names available in C++ mode
	enum_out      strings.Builder
	composite_out strings.Builder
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
}

// cimgui renames these value types in C mode (ImVec2 -> ImVec2_c); both names exist
// as typedefs of the same struct, and V uses the _c one everywhere.
const c_suffixed = ['ImVec2', 'ImVec2i', 'ImVec4', 'ImColor', 'ImRect', 'ImTextureRef']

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
	root := os.real_path(if os.args.len > 1 { os.args[1] } else { '.' })
	mut g := Gen{
		root:          root
		cimgui:        os.join_path(root, 'build', 'cimgui')
		enum_out:      strings.new_builder(64 * 1024)
		composite_out: strings.new_builder(16 * 1024)
	}
	g.load() or {
		eprintln('gen: ${err}')
		exit(1)
	}
	g.build_enums()
	g.build_structs()
	g.build_funcs()
	if g.errors.len > 0 {
		for e in g.errors {
			eprintln('gen: error: ${e}')
		}
		exit(1)
	}
	g.write_all() or {
		eprintln('gen: ${err}')
		exit(1)
	}
}

fn (mut g Gen) load() ! {
	out := os.join_path(g.cimgui, 'generator', 'output')
	if !os.exists(out) {
		return error('${out} does not exist; run `make fetch` first')
	}
	g.defs = json2.decode[map[string][]FuncDef](os.read_file(os.join_path(out, 'definitions.json'))!)!
	g.impl = json2.decode[map[string][]FuncDef](os.read_file(os.join_path(out, 'impl_definitions.json'))!)!
	g.se = json2.decode[StructsAndEnums](os.read_file(os.join_path(out, 'structs_and_enums.json'))!)!
	g.typedefs = json2.decode[map[string]string](os.read_file(os.join_path(out, 'typedefs_dict.json'))!)!
	g.header = os.read_file(os.join_path(g.cimgui, 'cimgui.h'))!
	g.cimgui_rev = git_rev(g.cimgui)
	g.imgui_rev = git_rev(os.join_path(g.cimgui, 'imgui'))
	for line in g.header.split_into_lines() {
		if line.starts_with('//based on imgui.h file version ') {
			g.imgui_version = line.all_after('version ').all_before(' ').trim('"')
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
	for line in g.header.all_after('#ifndef CIMGUI_DEFINE_ENUMS_AND_STRUCTS\ntypedef struct ImGuiTextFilter').split_into_lines() {
		if line.starts_with('typedef ') && line.ends_with(';') {
			g.cpp_typedefs[line.trim_right(';').all_after_last(' ')] = true
		}
		if line.starts_with('#endif') {
			break
		}
	}
	g.cpp_typedefs['ImGuiTextRange'] = true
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

fn v_type_name(c_enum string) string {
	mut n := c_enum.trim_right('_')
	if n.starts_with('ImGui') {
		n = n[5..]
	} else if n.starts_with('Im') {
		n = n[2..]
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
		vn := v_type_name(name)
		if vn in vnames {
			g.errors << 'enum name clash: ${name} and ${vnames[vn]} both map to ${vn}'
		}
		vnames[vn] = name
		g.enum_vname[name] = vn
		base := name.trim_right('_')
		g.typedef_enum[base] = name
	}
	// A typedef named after a *Private_ enum must not shadow the public one.
	for name in names {
		if name.ends_with('FlagsPrivate_') {
			g.typedef_enum.delete(name.trim_right('_'))
		}
	}
	for name in names {
		g.gen_enum(name)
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
	} else if c_name.starts_with('ImGui') {
		rest = c_name[5..]
	} else if c_name.starts_with('Im') {
		rest = c_name[2..]
	}
	mut n := snake(rest)
	if n.len > 0 && n[0] >= `0` && n[0] <= `9` {
		n = snake(v_type_name(enum_name)) + '_' + n
	}
	if n in v_hard_keywords {
		n += '_'
	}
	return n
}

fn (mut g Gen) gen_enum(name string) {
	vals := g.se.enums[name]
	vn := g.enum_vname[name]
	loc := g.se.locations[name]
	is_flag_name := name.ends_with('Flags_') || name.ends_with('FlagsPrivate_')
	mut flag_ok := is_flag_name
	mut max_bit := -1
	for v in vals {
		if v.calc_value < 0 {
			flag_ok = false
		}
		if v.calc_value > 0 {
			// highest set bit (composites included, so every bit they use has a member)
			mut bit := 0
			for (v.calc_value >> bit) > 1 {
				bit++
			}
			if bit > max_bit {
				max_bit = bit
			}
		}
	}
	if max_bit > 31 {
		flag_ok = false
	}
	mut o := strings.new_builder(4096)
	o.writeln('')
	o.writeln('// ${vn} is `${name}` (${loc}).')
	if flag_ok {
		g.enum_flag[name] = true
		// One member per bit; bits that ImGui leaves unnamed are `reserved_bit_N` so the
		// member positions match the C values.
		mut bit_name := map[int]string{}
		mut seen := map[string]bool{}
		mut composites := []EnumVal{}
		for v in vals {
			pc := popcount(v.calc_value)
			if pc == 0 {
				continue
			}
			if pc > 1 {
				composites << v
				continue
			}
			mut bit := 0
			for (i64(1) << bit) != v.calc_value {
				bit++
			}
			if bit in bit_name {
				// An alias of an already named bit: expose it as a constant.
				composites << v
				continue
			}
			mut fname := g.enum_field_name(name, v.name)
			for (fname in seen) {
				fname += '_'
			}
			seen[fname] = true
			bit_name[bit] = fname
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
		for v in composites {
			cname := snake(vn) + '_' + g.enum_field_name(name, v.name).trim_right('_')
			mut parts := []string{}
			for bit in 0 .. max_bit + 1 {
				if v.calc_value & (i64(1) << bit) != 0 {
					bn := bit_name[bit] or { 'reserved_bit_${bit}' }
					parts << '${vn}.${bn}'
				}
			}
			g.composite_out.writeln('// ${v.name} = ${v.value}')
			g.composite_out.writeln('pub const ${cname} = ${parts.join(' | ')}')
		}
	} else {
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
		}
		o.writeln('}')
	}
	g.enum_out.write_string(o.str())
}

// ---------------------------------------------------------------------------
// types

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

fn (mut g Gen) struct_ref(name string) string {
	mut n := name
	if n in c_suffixed {
		n += '_c'
	}
	if n !in g.structs && n !in g.se.structs && n.trim_right('_c') !in g.se.structs {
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
		if n.ends_with('_c') && n.trim_string_right('_c') in c_suffixed {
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
		cname := if name in c_suffixed { name + '_c' } else { name }
		g.struct_alias[name] = cname
	}
	for name in names {
		cname := g.struct_alias[name]
		mut fields := []VField{}
		mut seen := map[string]bool{}
		for f in g.se.structs[name] {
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
			g.errors << 'template instance ${n} referenced but not found in cimgui.h'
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
// template structs in cimgui.h).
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
			name:  fname
			vtyp:  '[${size}]${vt}'
			elem:  vt
			array: true
		}
	}
	return VField{
		name: fname
		vtyp: vt
		elem: vt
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
		if name in g.structs {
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
			location:  'cimgui.h template instance'
		}
		found << name
	}
	if found.len == 0 {
		g.errors << 'no template instances found in cimgui.h'
	}
}

// ---------------------------------------------------------------------------
// functions

fn (mut g Gen) build_funcs() {
	g.add_funcs(g.defs, fn (d FuncDef) bool {
		return !d.templated
	})
	g.add_funcs(g.impl, fn (d FuncDef) bool {
		return d.location.starts_with('imgui_impl_glfw') || d.location.starts_with('imgui_impl_opengl3')
	})
	for f in manual_funcs {
		g.funcs << f
	}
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
			}
			if d.constructor {
				f.ret = '&' + g.struct_ref(d.stname)
				f.signature = '${d.stname}* ' + f.signature
			} else {
				rt := if d.ret == '' { 'void' } else { d.ret }
				f.ret = g.vtype(rt, false) or {
					g.errors << '${d.ov_cimguiname} return: ${err}'
					''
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
	return '// Code generated by tools/gen from cimgui ${g.cimgui_rev}\n' +
		'// (Dear ImGui ${g.imgui_version}, docking, ${g.imgui_rev}). DO NOT EDIT.\n' +
		'// ${what}\n' + '// Regenerate with `make gen`.\n'
}

fn (mut g Gen) write_all() ! {
	g.write_enums()!
	g.write_structs()!
	g.write_funcs()!
	g.write_bitfields()!
	g.write_layout_cpp()!
	g.write_binding_test()!
	g.write_layout_test()!
	// Leave the V files vfmt-clean (vfmt aligns struct fields and comments).
	vfiles := ['gen_enums.v', 'gen_structs.c.v', 'gen_funcs.c.v', 'gen_bitfields.c.v',
		'tests/gen_binding_test.v', 'tests/gen_layout_test.v'].map(os.join_path(g.root, it))
	res := os.exec([@VEXE, 'fmt', '-w', ...vfiles])
	if res.exit_code != 0 {
		return error('v fmt failed: ${res.output}')
	}
	println('gen: ${g.funcs.len} functions, ${g.structs.len} structs, ${g.se.enums.len} enums, ${g.bitfields.len} bit-field accessors')
}

fn (g &Gen) write(rel string, content string) ! {
	path := os.join_path(g.root, rel)
	os.mkdir_all(os.dir(path))!
	os.write_file(path, content)!
}

fn (mut g Gen) write_enums() ! {
	mut o := strings.new_builder(128 * 1024)
	o.write_string(g.header_comment('Dear ImGui enums. Flag enums are `@[flag]` V enums (combine with `|`);\n// unnamed bits are `reserved_bit_N`, and multi-bit values are constants below.'))
	o.writeln('module imgui')
	o.write_string(g.enum_out.str())
	o.writeln('')
	o.writeln('// Multi-bit values and aliases of the flag enums.')
	o.write_string(g.composite_out.str())
	g.write('gen_enums.v', o.str())!
}

fn (g &Gen) struct_decl_name(s VStruct) string {
	return 'C.${s.c_name}'
}

fn (mut g Gen) write_structs() ! {
	mut o := strings.new_builder(256 * 1024)
	o.write_string(g.header_comment("C declarations of every Dear ImGui struct (cimgui.h, C mode). V uses the C\n// definitions, so the layout is always the C compiler's. Bit-fields are left out;\n// use the accessors in gen_bitfields.c.v."))
	o.writeln('module imgui')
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
	g.write('gen_structs.c.v', o.str())!
}

fn (mut g Gen) write_funcs() ! {
	mut o := strings.new_builder(512 * 1024)
	o.write_string(g.header_comment('C declarations of every cimgui function (all overloads, by their cimgui\n// name) and of the GLFW and OpenGL 3 backends. Call them as `C.igButton(...)`.\n// Format-string functions (igText, ...) are variadic: never pass a V string as the format.'))
	o.writeln('module imgui')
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
	g.write('gen_funcs.c.v', o.str())!
}

fn (mut g Gen) write_bitfields() ! {
	mut h := strings.new_builder(32 * 1024)
	h.write_string(g.header_comment('Accessors for the bit-fields of Dear ImGui structs (V cannot declare C bit-fields).'))
	h.writeln('#ifndef VIMGUI_BITFIELDS_H')
	h.writeln('#define VIMGUI_BITFIELDS_H')
	mut o := strings.new_builder(32 * 1024)
	o.write_string(g.header_comment('Bit-field accessors: `C.vimgui_<Struct>_get_<Field>(p)` / `_set_<Field>(p, v)`,\n// also as methods `p.get_<field>()` / `p.set_<field>(v)`.'))
	o.writeln('module imgui')
	for b in g.bitfields {
		h.writeln('static inline ${b.ctyp} vimgui_${b.strct}_get_${b.name}(const ${b.strct}* self) { return self->${b.name}; }')
		h.writeln('static inline void vimgui_${b.strct}_set_${b.name}(${b.strct}* self, ${b.ctyp} v) { self->${b.name} = v; }')
		o.writeln('')
		o.writeln('fn C.vimgui_${b.strct}_get_${b.name}(self &C.${b.strct}) ${b.vtyp}')
		o.writeln('fn C.vimgui_${b.strct}_set_${b.name}(self &C.${b.strct}, v ${b.vtyp})')
		o.writeln('')
		o.writeln('// get_${snake(b.name)} reads the bit-field `${b.strct}.${b.name}`.')
		o.writeln('pub fn (self &C.${b.strct}) get_${snake(b.name)}() ${b.vtyp} {')
		o.writeln('\treturn C.vimgui_${b.strct}_get_${b.name}(self)')
		o.writeln('}')
		o.writeln('')
		o.writeln('// set_${snake(b.name)} writes the bit-field `${b.strct}.${b.name}`.')
		o.writeln('pub fn (mut self C.${b.strct}) set_${snake(b.name)}(v ${b.vtyp}) {')
		o.writeln('\tC.vimgui_${b.strct}_set_${b.name}(self, v)')
		o.writeln('}')
	}
	h.writeln('#endif // VIMGUI_BITFIELDS_H')
	g.write('c/vimgui_bitfields.h', h.str())!
	g.write('gen_bitfields.c.v', o.str())!
}

fn (g &Gen) layout_entries() []string {
	// "Name" -> sizeof, "Name.Field" -> offsetof, for structs that exist under the same
	// name in C++ (C++ mode of cimgui.h provides the template typedefs).
	mut out := []string{}
	mut names := g.structs.keys()
	names.sort()
	for n in names {
		s := g.structs[n]
		if s.opaque || s.cpp_name == '' {
			continue
		}
		out << s.c_name
		for f in s.fields {
			out << '${s.c_name}.${f.name}'
		}
	}
	return out
}

fn (mut g Gen) write_layout_cpp() ! {
	mut o := strings.new_builder(128 * 1024)
	o.write_string(g.header_comment('The C++ side of the layout check: sizeof/offsetof of every struct and field\n// as the C++ compiler sees them (tests/gen_layout_test.v compares with the C side).'))
	o.writeln('#include <stddef.h>')
	o.writeln('#include <string.h>')
	o.writeln('#include "imgui.h"')
	o.writeln('#include "imgui_internal.h"')
	o.writeln('#include "misc/freetype/imgui_freetype.h"')
	o.writeln('#include "cimgui.h"')
	o.writeln('')
	o.writeln('#pragma GCC diagnostic ignored "-Winvalid-offsetof"')
	o.writeln('')
	o.writeln('struct VimguiLayoutEntry { const char* name; long long value; };')
	o.writeln('')
	o.writeln('static const VimguiLayoutEntry vimgui_layout_table[] = {')
	mut names := g.structs.keys()
	names.sort()
	for n in names {
		s := g.structs[n]
		if s.opaque || s.cpp_name == '' {
			continue
		}
		o.writeln('\t{"${s.c_name}", (long long)sizeof(${s.cpp_name})},')
		for f in s.fields {
			if f.name == '_' + f.vtyp.trim_string_left('C.') {
				// cimgui's C stand-in for a C++ base class (ImGuiViewportP : ImGuiViewport).
				o.writeln('\t{"${s.c_name}.${f.name}", 0},')
				continue
			}
			o.writeln('\t{"${s.c_name}.${f.name}", (long long)offsetof(${s.cpp_name}, ${f.name})},')
		}
	}
	o.writeln('};')
	o.writeln('')
	o.writeln('// vimgui_cpp_layout returns sizeof/offsetof for "Struct" / "Struct.Field", or -1.')
	o.writeln('extern "C" long long vimgui_cpp_layout(const char* name) {')
	o.writeln('\tfor (size_t i = 0; i < sizeof(vimgui_layout_table) / sizeof(vimgui_layout_table[0]); i++)')
	o.writeln('\t\tif (strcmp(vimgui_layout_table[i].name, name) == 0)')
	o.writeln('\t\t\treturn vimgui_layout_table[i].value;')
	o.writeln('\treturn -1;')
	o.writeln('}')
	o.writeln('')
	o.writeln('extern "C" int vimgui_cpp_layout_count(void) {')
	o.writeln('\treturn (int)(sizeof(vimgui_layout_table) / sizeof(vimgui_layout_table[0]));')
	o.writeln('}')
	g.write('c/vimgui_layout.cpp', o.str())!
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

fn (mut g Gen) write_binding_test() ! {
	mut o := strings.new_builder(512 * 1024)
	o.write_string(g.header_comment('Strict binding check: calls every generated C function with typed arguments and\n// reads every struct field into a typed variable, so the C compiler checks each V\n// declaration against cimgui.h. The calls never run. Compile with:\n//   v -cc gcc -gc none -cstrict -cflags "-Werror=incompatible-pointer-types -Werror=int-conversion" test tests/gen_binding_test.v'))
	o.writeln('module main')
	o.writeln('')
	o.writeln('import imgui')
	o.writeln('')
	o.writeln('// Keeps the import used: the functions below only use C declarations.')
	o.writeln('const flag_type_check = imgui.WindowFlags.no_title_bar')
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
		mut vt := t
		if !vt.starts_with('&') && vt !in ['voidptr', 'bool'] && !vt.starts_with('C.') && vt !in primitives.values() {
			vt = 'imgui.' + vt
		}
		o.writeln('\t${zero_var_name(t)} := ${g.zero_value(vt)}')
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
		o.writeln('\tb${i} := C.vimgui_${b.strct}_get_${b.name}(unsafe { &C.${b.strct}(nil) })')
		o.writeln('\tC.vimgui_${b.strct}_set_${b.name}(unsafe { &C.${b.strct}(nil) }, b${i})')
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
			mut vt := f.elem
			if !vt.starts_with('&') && vt !in ['voidptr', 'bool'] && !vt.starts_with('C.') && vt !in primitives.values() {
				vt = 'imgui.' + vt
			}
			idx := if f.array { '[0]' } else { '' }
			// The variable gets the V-declared type; C checks the assignment from the real field.
			o.writeln('\tfld_${i} := p.${f.name}${idx}')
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
	for i, fname in field_fns {
		_ = i
		o.writeln('\tn += ${fname}(unsafe { nil })')
	}
	o.writeln('\treturn n')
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
	g.write('tests/gen_binding_test.v', o.str())!
}

fn (mut g Gen) write_layout_test() ! {
	mut o := strings.new_builder(256 * 1024)
	o.write_string(g.header_comment("Layout check: sizeof/offsetof of every struct and field as V's C compiler sees\n// them (cimgui.h, C mode) must equal what the C++ compiler that built Dear ImGui sees."))
	o.writeln('module main')
	o.writeln('')
	o.writeln('import imgui')
	o.writeln('')
	o.writeln('fn C.vimgui_cpp_layout(name &char) i64')
	o.writeln('fn C.vimgui_cpp_layout_count() i32')
	o.writeln('')
	o.writeln('struct Entry {')
	o.writeln('\tname  string')
	o.writeln('\tvalue i64')
	o.writeln('}')
	o.writeln('')
	o.writeln('fn c_side() []Entry {')
	o.writeln('\treturn [')
	mut names := g.structs.keys()
	names.sort()
	mut count := 0
	for n in names {
		s := g.structs[n]
		if s.opaque || s.cpp_name == '' {
			continue
		}
		o.writeln("\t\tEntry{'${s.c_name}', i64(sizeof(C.${s.c_name}))},")
		count++
		for f in s.fields {
			o.writeln("\t\tEntry{'${s.c_name}.${f.name}', i64(__offsetof(C.${s.c_name}, ${f.name}))},")
			count++
		}
	}
	o.writeln('\t]')
	o.writeln('}')
	o.writeln('')
	o.writeln('fn test_layout_matches_cpp() {')
	o.writeln('\t_ = imgui.WindowFlags.no_title_bar')
	o.writeln('\tentries := c_side()')
	o.writeln('\tassert entries.len == ${count}')
	o.writeln('\tassert int(C.vimgui_cpp_layout_count()) == entries.len')
	o.writeln('\tmut bad := []string{}')
	o.writeln('\tfor e in entries {')
	o.writeln('\t\tcpp := C.vimgui_cpp_layout(&char(e.name.str))')
	o.writeln('\t\tif cpp != e.value {')
	o.writeln("\t\t\tbad << '\${e.name}: C \${e.value}, C++ \${cpp}'")
	o.writeln('\t\t}')
	o.writeln('\t}')
	o.writeln("\tassert bad.len == 0, bad.join('\\n')")
	o.writeln('}')
	g.write('tests/gen_layout_test.v', o.str())!
}
