module main

import math

// The C++-defaults check (CONTRIBUTING.md, Parameters): every C++ parameter with a
// default (cimgui's and cimplot's definitions.json record them) must be an option of
// the V wrapper with the same default. For every call `C.<public fn>(...)` in a
// hand-written file of module imgui or imgui.plot, the argument passed for each
// defaulted parameter is classified:
//
//   option      a field of an @[params] struct parameter (`cfg.flags`, also converted:
//               `cstr(cfg.format)`, `cfg.size.c()`, `i32(cfg.count)`,
//               `opt_ptr(cfg.min, mut lo)`, the helpers of conv_helpers), whose V
//               default equals the C++ default; or a method of a struct that the option
//               struct embeds (`cfg.item_spec(n, u32(cfg.flags))`, Spec) for a
//               default-constructed C++ struct (`ImPlotSpec()`), whose `flags` argument
//               is itself an option with default 0
//   rule        accepted by a documented rule: `cend(s)` for a `*_end` string end
//               (V strings carry their length), `&x` for an `out_*` pointer whose value
//               the wrapper returns
//   positional  a parameter of the pub fn: a violation
//   constant    a literal or a constant: a violation
//   computed    anything else: a violation
//   wrong default  an option whose V default is not the C++ default: a violation
//
// A parameter of a private helper is traced to what its callers pass, up to the pub
// fns; so is a local variable to its declaration. Violations are allowed only by
// coverage/defaults_allow.txt, one per line: `cimgui_name param pub_fn reason`.

enum UseKind {
	option
	rule
	wrong_default
	positional
	constant
	computed
}

// label is the kind as COVERAGE.md and the report write it.
fn (k UseKind) label() string {
	return match k {
		.option { 'option' }
		.rule { 'rule' }
		.wrong_default { 'wrong default' }
		.positional { 'positional' }
		.constant { 'constant' }
		.computed { 'computed' }
	}
}

// is_violation reports whether the kind breaks the rule (before the allow-list).
fn (k UseKind) is_violation() bool {
	return k !in [.option, .rule]
}

// DefaultUse is what one call passes for one defaulted parameter, for one pub fn.
struct DefaultUse {
	api         Api
	cfn         string // cimgui name: igBegin
	param       string // C parameter: p_open
	cpp_default string // as written in the header: NULL
	wrapper     string // the pub fn (display name) the call is made for
	file        string // where the C call is
	line        int
	kind        UseKind
	detail      string // what is passed (the traced expression) and why it is accepted or not
	via         string // the private helpers the argument was traced through
mut:
	allow string // the reason of the allow-list entry that accepts it
}

// is_violation reports whether the use breaks the rule and no allow-list entry accepts it.
fn (u DefaultUse) is_violation() bool {
	return u.kind.is_violation() && u.allow == ''
}

// DefaultAllow is a line of coverage/defaults_allow.txt.
struct DefaultAllow {
	cfn     string
	param   string
	wrapper string
	reason  string
	line    int
mut:
	used bool
}

const defaults_allow_path = 'coverage/defaults_allow.txt'

// parse_defaults_allow reads coverage/defaults_allow.txt.
fn parse_defaults_allow(src string, mut errors []string) []DefaultAllow {
	mut out := []DefaultAllow{}
	for n, raw in src.split_into_lines() {
		line := raw.trim_space()
		if line == '' || line.starts_with('#') {
			continue
		}
		f := line.fields()
		where := '${defaults_allow_path}:${n + 1}'
		if f.len < 4 {
			errors << '${where}: expected `cimgui_name param pub_fn reason`, got `${line}`'
			continue
		}
		reason := f[3..].join(' ')
		if reason.fields().len < 3 {
			errors << '${where}: the reason must say why (a few words), got `${reason}`'
			continue
		}
		out << DefaultAllow{
			cfn:     f[0]
			param:   f[1]
			wrapper: f[2]
			reason:  reason
			line:    n + 1
		}
	}
	return out
}

// ---- values

enum ValKind {
	unknown
	num
	boolean
	str
	null
	zero // a default-constructed struct, or a struct of zeros
	vec  // ImVec2(a, b), ImVec4, ImPlotPoint, Vec2{a, b}, ...
}

// Val is a default value, in a form that compares a C++ default with a V one.
struct Val {
	kind ValKind
	num  f64
	nums []f64
	s    string // .str: the string; .unknown: why
}

// unknown_val is a value that cannot be read, with the reason.
fn unknown_val(why string) Val {
	return Val{
		kind: .unknown
		s:    why
	}
}

// num_val is the number `x`.
fn num_val(x f64) Val {
	return Val{
		kind: .num
		num:  x
	}
}

// fmt_num writes a number, with the names of the float limits.
fn fmt_num(x f64) string {
	if x == flt_max_value {
		return 'FLT_MAX'
	}
	if x == -flt_max_value {
		return '-FLT_MAX'
	}
	if close_to(x, flt_min_value) {
		return 'FLT_MIN'
	}
	if close_to(x, -flt_min_value) {
		return '-FLT_MIN'
	}
	if x == math.floor(x) && math.abs(x) < 1e15 {
		return i64(x).str()
	}
	return x.str()
}

// text writes the value for the report.
fn (v Val) text() string {
	return match v.kind {
		.unknown { '?' }
		.num { fmt_num(v.num) }
		.boolean {
			if v.num != 0 { 'true' } else { 'false' }
		}
		.str { '"${v.s}"' }
		.null { 'NULL' }
		.zero { 'zero' }
		.vec { '(' + v.nums.map(fmt_num(it)).join(', ') + ')' }
	}
}

// is_zero reports whether the value is a zero struct or vector.
fn (v Val) is_zero() bool {
	return v.kind == .zero || (v.kind == .vec && v.nums.all(it == 0))
}

const flt_min_value = f64(1.17549435082228750796873653722224568e-38)
const flt_max_value = f64(math.max_f32)

// close_to compares two numbers that may come from f32 and f64 literals.
fn close_to(x f64, y f64) bool {
	if x == y {
		return true
	}
	return math.abs(x - y) <= 1e-6 * math.max(math.abs(x), math.abs(y))
}

// is_integral reports whether `x` is an integer that an f64 holds exactly.
fn is_integral(x f64) bool {
	return x == math.floor(x) && math.abs(x) <= 9007199254740992.0
}

// num_eq compares a V number with a C++ one: exactly when both are integers (an ImU32
// colour such as IM_COL32_WHITE must not match a value next to it), else with close_to
// (f32 and f64 literals of the same value, the float limits).
fn num_eq(x f64, y f64) bool {
	if is_integral(x) && is_integral(y) {
		return x == y
	}
	return close_to(x, y)
}

// same reports whether a V default and a C++ default are the same value.
fn same(a Val, b Val) bool {
	if a.kind == .unknown || b.kind == .unknown {
		return false
	}
	if a.kind == .zero || b.kind == .zero {
		return a.is_zero() && b.is_zero()
	}
	if a.kind != b.kind {
		return false
	}
	return match a.kind {
		.num, .boolean { num_eq(a.num, b.num) }
		.str { a.s == b.s }
		.null { true }
		.vec {
			same_nums(a.nums, b.nums)
		}
		else { false }
	}
}

// same_nums compares the components of two vectors.
fn same_nums(a []f64, b []f64) bool {
	if a.len != b.len || a.len == 0 {
		return false
	}
	for i, x in a {
		if !num_eq(x, b[i]) {
			return false
		}
	}
	return true
}

// parse_num reads a C or V number literal: 0, -1, 1.0f, +360.0f, 0.67, 1e-3, 0xFF, 1_000.
fn parse_num(t string) ?f64 {
	mut s := t.trim_space().replace('_', '')
	mut sign := 1.0
	if s.starts_with('-') {
		sign = -1
		s = s[1..].trim_space()
	} else if s.starts_with('+') {
		s = s[1..].trim_space()
	}
	if s == '' {
		return none
	}
	if s.starts_with('0x') || s.starts_with('0X') {
		h := s[2..]
		if h == '' || !h.bytes().all(it.is_hex_digit()) {
			return none
		}
		return sign * f64(h.parse_uint(16, 64) or { return none })
	}
	if s.ends_with('f') || s.ends_with('F') {
		s = s[..s.len - 1]
	}
	if s.ends_with('u') || s.ends_with('U') {
		s = s[..s.len - 1]
	}
	if s == '' || !s[0].is_digit() && s[0] != `.` {
		return none
	}
	for c in s {
		if !(c.is_digit() || c in [`.`, `e`, `E`, `+`, `-`]) {
			return none
		}
	}
	return sign * s.f64()
}

// cpp_value reads a C++ default of definitions.json. `enums` maps C enum constants
// (ImPlotCond_Once) to their values.
fn cpp_value(t string, enums map[string]i64) Val {
	s := t.trim_space()
	match s {
		'NULL', 'nullptr' {
			return Val{
				kind: .null
			}
		}
		'true' {
			return Val{
				kind: .boolean
				num:  1
			}
		}
		'false' {
			return Val{
				kind: .boolean
			}
		}
		'IMPLOT_AUTO_COL' {
			return Val{
				kind: .vec
				nums: [0.0, 0, 0, -1]
			}
		}
		else {}
	}
	if s.len >= 2 && s.starts_with('"') && s.ends_with('"') {
		return Val{
			kind: .str
			s:    s[1..s.len - 1]
		}
	}
	if s.ends_with(')') && s.contains('(') {
		name := s.all_before('(').trim_space()
		inner := s[name.len + 1..s.len - 1].trim_space()
		if name == 'sizeof' {
			return match inner {
				'float', 'int', 'unsigned int', 'ImU32', 'ImS32' { num_val(4) }
				'double', 'ImS64', 'ImU64' { num_val(8) }
				else { unknown_val('sizeof(${inner})') }
			}
		}
		if inner == '' {
			return Val{
				kind: .zero
			}
		}
		mut nums := []f64{}
		for c in inner.split(',') {
			v := cpp_value(c, enums)
			if v.kind != .num {
				return unknown_val(s)
			}
			nums << v.num
		}
		return Val{
			kind: .vec
			nums: nums
		}
	}
	mut sign := 1.0
	mut name := s
	if name.starts_with('-') || name.starts_with('+') {
		sign = if name[0] == `-` { -1.0 } else { 1.0 }
		name = name[1..].trim_space()
	}
	match name {
		'FLT_MAX' { return num_val(sign * flt_max_value) }
		'FLT_MIN' { return num_val(sign * flt_min_value) }
		'IMPLOT_AUTO' { return num_val(sign * -1) }
		else {}
	}
	if x := enums[name] {
		return num_val(sign * f64(x))
	}
	if x := parse_num(s) {
		return num_val(x)
	}
	return unknown_val(s)
}

// ---- the V side

// VEnum is a generated V enum: its values, and whether it is a set of flags.
struct VEnum {
	flag   bool
	first  i64
	values map[string]i64
}

// VStruct is a hand-written struct: its fields' types and defaults, and the structs it
// embeds.
struct VStruct {
	name      string // imgui.WindowCfg
	mod       string
	is_params bool
mut:
	embeds   []string          // type keys
	types    map[string]string // field -> type, as written
	defaults map[string]string // field -> default expression ('' for none)
}

// parse_enums reads the generated enums of module `mod` (gen_enums.v): `mod.Name` ->
// VEnum, and the C name of each value of a plain enum (`// ImPlotCond_Once`) -> its value.
fn parse_enums(src string, mod string, mut out map[string]VEnum, mut cnames map[string]i64) {
	lines := src.split_into_lines()
	mut i := 0
	for i < lines.len {
		line := lines[i]
		i++
		if !line.starts_with('pub enum ') {
			continue
		}
		name := line['pub enum '.len..].all_before(' ')
		flag := i >= 2 && lines[i - 2].trim_space() == '@[flag]'
		mut values := map[string]i64{}
		mut next := i64(0)
		mut first := i64(0)
		mut k := 0
		for i < lines.len && lines[i] != '}' {
			f := lines[i].all_before('//').trim_space()
			comment := lines[i].all_after('//').trim_space()
			i++
			if f == '' {
				continue
			}
			vname := f.fields()[0]
			mut v := next
			if f.contains('=') {
				v = i64(parse_num(f.all_after('=')) or { 0 })
			}
			if flag {
				v = i64(1) << k
			}
			values[vname] = v
			if k == 0 {
				first = v
			}
			if !flag && comment != '' && !comment.contains(' ') {
				cnames[comment] = v
			}
			next = v + 1
			k++
		}
		out['${mod}.${name}'] = VEnum{
			flag:   flag
			first:  if flag { 0 } else { first }
			values: values
		}
	}
}

// parse_structs reads the struct declarations of a formatted V file of module `mod`.
fn parse_structs(src string, mod string, mut out map[string]VStruct) {
	lines := strip_comments(src).split('\n')
	mut i := 0
	for i < lines.len {
		line := lines[i]
		mut name := ''
		for p in ['pub struct ', 'struct '] {
			if line.starts_with(p) && line.ends_with('{') {
				name = line[p.len..].all_before(' ').all_before('[')
			}
		}
		is_params := i > 0 && lines[i - 1].starts_with('@[') && lines[i - 1].contains('params')
		i++
		if name == '' || name.starts_with('C.') {
			continue
		}
		mut s := VStruct{
			name:      '${mod}.${name}'
			mod:       mod
			is_params: is_params
		}
		for i < lines.len && lines[i] != '}' {
			f := lines[i].trim_space()
			i++
			if f == '' || f.ends_with(':') || f.starts_with('@[') {
				continue
			}
			decl := f.all_before(' = ')
			parts := decl.fields()
			if parts.len == 1 {
				s.embeds << typ_key(parts[0], mod)
				continue
			}
			s.types[parts[0]] = parts[1..].join(' ').all_before('@[').trim_space()
			s.defaults[parts[0]] = if f.contains(' = ') {
				f.all_after(' = ').trim_space()
			} else {
				''
			}
		}
		out[s.name] = s
	}
}

// parse_decls reads the module constants (`mod.name` -> [expression, module]) and the
// type aliases (`mod.Name` -> [type, module]) of a file.
fn parse_decls(src string, mod string, mut consts map[string][]string, mut aliases map[string][]string) {
	for line in strip_comments(src).split_into_lines() {
		l := line.trim_string_left('pub ')
		if l.starts_with('const ') && l.contains(' = ') {
			name := l['const '.len..].all_before(' = ').trim_space()
			consts['${mod}.${name}'] = [l.all_after(' = ').trim_space(), mod]
		} else if l.starts_with('type ') && l.contains(' = ') {
			name := l['type '.len..].all_before(' = ').trim_space()
			aliases['${mod}.${name}'] = [l.all_after(' = ').trim_space(), mod]
		}
	}
}

// DefCtx is what the check knows about the modules.
struct DefCtx {
mut:
	enums   map[string]VEnum
	cenums  map[string]i64 // C enum constant -> value (from the generated V enums)
	structs map[string]VStruct
	consts  map[string][]string
	aliases map[string][]string           // type aliases: `mod.Name` -> [type, module]
	idx     map[string]FnIndex            // module -> functions
	callers map[string]map[int][]CallSite // module -> function -> where it is called
	roots   map[string][]string           // 'mod:index' -> the pub fns that reach the function
	ctypes  map[string]bool               // the C types: `C.ImVec2_c`
}

// A call of a module function: the caller, the receiver expression (methods) and the
// arguments as written.
struct CallSite {
	caller int
	recv   string
	args   []string
	pos    int
}

// known_values are the V names whose value cannot be read from their declaration.
const known_values = {
	'max_f32':            '3.40282346638528859811704183484516925440e+38'
	'math.max_f32':       '3.40282346638528859811704183484516925440e+38'
	'plot.axis_auto':     '-1' // auto_axis(): Axis(-1), IMPLOT_AUTO
	'plot.colormap_auto': '-1' // auto_colormap(): Colormap(-1), IMPLOT_AUTO
}

const numeric_types = ['int', 'i8', 'i16', 'i32', 'i64', 'u8', 'u16', 'u32', 'u64', 'f32', 'f64',
	'isize', 'usize', 'rune', 'byte', 'uint']

// zero_of is the value a V field of type `typ` (module `mod`) has without a default.
fn (c &DefCtx) zero_of(typ string, mod string) Val {
	t := typ.trim_space().trim_string_left('mut ')
	if t.starts_with('?') || t.starts_with('&') || t == 'voidptr' || t.starts_with('fn ')
		|| t.starts_with('fn(') || t == 'charptr' {
		return Val{
			kind: .null
		}
	}
	if t in numeric_types {
		return num_val(0)
	}
	if t == 'bool' {
		return Val{
			kind: .boolean
		}
	}
	if t == 'string' {
		return Val{
			kind: .str
		}
	}
	if t.starts_with('[]') {
		return Val{
			kind: .zero // empty
		}
	}
	key := typ_key(t, mod)
	if e := c.enums[key] {
		return num_val(f64(e.first))
	}
	if a := c.aliases[key] {
		return c.zero_of(a[0], a[1])
	}
	// the structs of the modules (Vec2, Vec4, Point, Range, Rect, Spec, ...) and the C
	// structs
	if key in c.structs || key.starts_with('C.') {
		return Val{
			kind: .zero
		}
	}
	return unknown_val('no default for type ${t}')
}

// v_value evaluates the default expression `e` of a field of type `typ` in module `mod`.
fn (c &DefCtx) v_value(expr string, typ string, mod string, depth int) Val {
	e := expr.trim_space()
	if depth > 10 {
		return unknown_val(e)
	}
	if e == '' {
		return c.zero_of(typ, mod)
	}
	if e in ['none', 'nil', 'unsafe { nil }'] {
		return Val{
			kind: .null
		}
	}
	if e == 'true' || e == 'false' {
		return Val{
			kind: .boolean
			num:  if e == 'true' { 1 } else { 0 }
		}
	}
	if e.len >= 2 && (e[0] == `'` || e[0] == `"`) && e[e.len - 1] == e[0] {
		return Val{
			kind: .str
			s:    e[1..e.len - 1]
		}
	}
	if x := parse_num(e) {
		return num_val(x)
	}
	if e.starts_with('-') {
		v := c.v_value(e[1..], typ, mod, depth + 1)
		return match v.kind {
			.num { num_val(-v.num) }
			else { unknown_val(e) }
		}
	}
	// enum values: .once, .a | .b, Cond.once, imgui.Cond.once
	parts := split_top_on(e, `|`)
	if parts.len > 1 {
		mut bits := i64(0)
		for p in parts {
			v := c.v_value(p, typ, mod, depth + 1)
			if v.kind != .num {
				return unknown_val(e)
			}
			bits |= i64(v.num)
		}
		return num_val(f64(bits))
	}
	if e.starts_with('.') && is_plain_name(e[1..]) {
		en := c.enums[typ_key(typ, mod)] or { return unknown_val(e) }
		v := en.values[e[1..]] or { return unknown_val(e) }
		return num_val(f64(v))
	}
	// struct literals: Vec2{1, 1}, imgui.Vec4{x: 1, y: 1, z: 1, w: 1}, Range{}
	if e.ends_with('}') && e.contains('{') && is_dotted_name(e.all_before('{')) {
		inner := e.all_after('{')
		inner2 := inner[..inner.len - 1].trim_space()
		if inner2 == '' {
			return Val{
				kind: .zero
			}
		}
		fields := split_top(inner2).map(it.trim_space())
		if fields.any(is_field_init(it)) {
			return c.named_literal(e, fields, mod, depth)
		}
		mut nums := []f64{}
		for f in fields {
			v := c.v_value(f, 'f64', mod, depth + 1)
			if v.kind != .num {
				return unknown_val(e)
			}
			nums << v.num
		}
		return Val{
			kind: .vec
			nums: nums
		}
	}
	// arrays: [] and []T{} are empty
	if e == '[]' || (e.starts_with('[]') && e.ends_with('{}')) {
		return Val{
			kind: .zero
		}
	}
	// casts: f32(1), i32(-1), u32(0xFFFFFFFF)
	if e.ends_with(')') && e.contains('(') {
		name := e.all_before('(')
		if name in numeric_types {
			return c.v_value(e[name.len + 1..e.len - 1], name, mod, depth + 1)
		}
		return unknown_val(e)
	}
	if is_dotted_name(e) {
		dots := e.count('.')
		// Enum.value, mod.Enum.value
		if dots >= 1 {
			ename := e.all_before_last('.')
			if en := c.enums[typ_key(ename, mod)] {
				if v := en.values[e.all_after_last('.')] {
					return num_val(f64(v))
				}
			}
		}
		key := if dots == 0 { '${mod}.${e}' } else { qualified(e) }
		if k := known_values[e] {
			return num_val(parse_num(k) or { 0 })
		}
		if k := known_values[key] {
			return num_val(parse_num(k) or { 0 })
		}
		if cst := c.consts[key] {
			return c.v_value(cst[0], typ, cst[1], depth + 1)
		}
	}
	return unknown_val(e)
}

// is_field_init reports whether `f` is a named field of a struct literal (`y: 1`).
fn is_field_init(f string) bool {
	return f.contains(':') && is_plain_name(f.all_before(':').trim_space())
}

// named_literal evaluates a struct literal with named fields (`Vec2{y: 1, x: 0}`,
// `Vec2{x: -flt_min}`) in the order the struct declares its fields: a field that is not
// named has its own default.
fn (c &DefCtx) named_literal(e string, fields []string, mod string, depth int) Val {
	s := c.structs[typ_key(e.all_before('{'), mod)] or {
		return unknown_val('${e}: unknown struct')
	}
	mut given := map[string]string{}
	for f in fields {
		if !is_field_init(f) {
			return unknown_val('${e}: named and unnamed fields')
		}
		name := f.all_before(':').trim_space()
		if name !in s.types || name in given {
			return unknown_val('${e}: field ${name}')
		}
		given[name] = f.all_after(':').trim_space()
	}
	mut nums := []f64{}
	for name, typ in s.types {
		v := if x := given[name] {
			c.v_value(x, typ, s.mod, depth + 1)
		} else {
			c.v_value(s.defaults[name], typ, s.mod, depth + 1)
		}
		if v.kind != .num {
			return unknown_val(e)
		}
		nums << v.num
	}
	return Val{
		kind: .vec
		nums: nums
	}
}

// is_plain_name reports whether `s` is an identifier.
fn is_plain_name(s string) bool {
	return s.len > 0 && is_ident_start(s[0]) && s.bytes().all(is_ident(it))
}

// is_dotted_name reports whether `s` is identifiers joined by dots (`cfg.size`).
fn is_dotted_name(s string) bool {
	return s.len > 0 && s.split('.').all(is_plain_name(it))
}

// split_top_on splits `s` at the separator `sep` outside brackets and strings.
fn split_top_on(s string, sep u8) []string {
	mut out := []string{}
	mut depth := 0
	mut start := 0
	mut quote := u8(0)
	mut i := 0
	for i < s.len {
		c := s[i]
		if quote != 0 {
			if c == `\\` {
				i += 2
				continue
			}
			if c == quote {
				quote = 0
			}
		} else if c == `'` || c == `"` || c == `\`` {
			quote = c
		} else if c in [`(`, `[`, `{`] {
			depth++
		} else if c in [`)`, `]`, `}`] {
			depth--
		} else if c == sep && depth == 0 {
			out << s[start..i].trim_space()
			start = i + 1
		}
		i++
	}
	out << s[start..].trim_space()
	return out
}

// ---- reading the arguments

// call_args returns the arguments of the call that reference `r` starts in `body`.
fn call_args(body string, r Ref) ?[]string {
	mut j := r.pos + r.parts.join('.').len
	if j < body.len && body[j] == `[` {
		k := matching(body, j)
		if k < 0 {
			return none
		}
		j = k + 1
	}
	if j >= body.len || body[j] != `(` {
		return none
	}
	end := matching(body, j)
	if end < 0 {
		return none
	}
	inner := body[j + 1..end].trim_space()
	if inner == '' {
		return []string{}
	}
	return split_top_on(inner, `,`).map(it.fields().join(' '))
}

// Conversions between the V value of an option and the C argument.
enum Conv {
	cast      // i32(x), voidptr(x), x.c(): the same value
	cstr      // cstr(s), s.str: '' is ""
	opt_cstr  // opt_cstr(s): '' is NULL
	opt_ptr   // opt_ptr(x, mut tmp), c_window_class(x): none is NULL
	addr      // &x: never NULL
	slice_ptr // tick_labels(x, n): [] is NULL
	modulo    // plot_offset(x, n): x modulo the count, so 0 is 0
	or_flag   // x | .callback_resize: the option x, with a flag the wrapper needs
}

// The module's own helpers that convert an option for C: helper -> conversion. Each
// takes the option as its first argument; the defaults check compares the option's
// default through the conversion.
const conv_helpers = {
	'cstr':           Conv.cstr
	'opt_cstr':       Conv.opt_cstr
	'opt_ptr':        Conv.opt_ptr
	'c_window_class': Conv.opt_ptr // (docking.v) none: NULL
	'tick_labels':    Conv.slice_ptr // (plot/setup.v) []: NULL, else a C array
	'plot_offset':    Conv.modulo // (widgets_value.v) the offset modulo the value count
}

// The flags a wrapper adds to an option's flags: the TextBuffer of input_text* grows
// through the resize callback.
const or_flags = ['.callback_resize']

// strip_conversions removes the conversions around an argument: `cstr(cfg.format)` ->
// `cfg.format` [cstr]. `ctypes` are the known C types (`C.ImVec2_c`): `C.Name(x)` is a
// cast only for those, any other `C.Name(x)` is a call of a C function.
fn strip_conversions(arg string, ctypes map[string]bool) (string, []Conv) {
	mut e := arg.trim_space()
	mut convs := []Conv{}
	for {
		if e.starts_with('unsafe {') && e.ends_with('}') {
			e = e['unsafe {'.len..e.len - 1].trim_space()
			continue
		}
		parts := split_top_on(e, `|`)
		if parts.len == 2 && parts[1] in or_flags {
			convs << .or_flag
			e = parts[0]
			continue
		}
		if e.starts_with('&') && !e.starts_with('&&') {
			// &T(x) is a pointer cast, &x an address
			rest := e[1..].trim_space()
			head := rest.all_before('(')
			if rest.ends_with(')') && head != rest && is_type_like(head, ctypes)
				&& matching(rest, head.len) == rest.len - 1 {
				e = rest[head.len + 1..rest.len - 1].trim_space()
				convs << .cast
				continue
			}
			e = rest
			convs << .addr
			continue
		}
		if e.ends_with('.c()') {
			e = e[..e.len - 4]
			convs << .cast
			continue
		}
		if e.ends_with('.str') && !e.ends_with(').str') {
			e = e[..e.len - 4]
			convs << .cstr
			continue
		}
		if e.ends_with(')') && e.contains('(') {
			head := e.all_before('(')
			if matching(e, head.len) != e.len - 1 {
				break
			}
			inner := e[head.len + 1..e.len - 1].trim_space()
			if conv := conv_helpers[head] {
				convs << conv
				e = split_top_on(inner, `,`)[0]
				continue
			}
			if is_type_like(head, ctypes) && split_top_on(inner, `,`).len == 1 {
				convs << .cast
				e = inner
				continue
			}
		}
		break
	}
	return e, convs
}

// is_type_like reports whether `s` names a type, so that `s(x)` is a cast: a numeric
// type, voidptr, charptr, a capitalised V name (`Axis`, `imgui.Cond`), or a C type of
// `ctypes` (`C.ImVec2_c`; `C.ImPlot_GetColormapSize` is a function).
fn is_type_like(s string, ctypes map[string]bool) bool {
	if s in numeric_types || s in ['voidptr', 'charptr', 'bool', '&char', '&u8'] {
		return true
	}
	if s.starts_with('&') {
		return is_type_like(s[1..], ctypes)
	}
	if !is_dotted_name(s) {
		return false
	}
	if s.starts_with('C.') {
		return s in ctypes
	}
	return is_type_name(s.all_after_last('.'))
}

// c_types returns the C types that the generated and hand-written files declare
// (`struct C.ImVec2_c`, `pub struct C.ImGuiIO`), as `C.Name`.
fn c_types(files []map[string]string) map[string]bool {
	mut out := map[string]bool{}
	for m in files {
		for _, src in m {
			for line in src.split_into_lines() {
				l := line.trim_space().trim_string_left('pub ')
				if l.starts_with('struct C.') || l.starts_with('type C.') {
					name := l.all_after(' ').all_before(' ').all_before('{').trim_space()
					if is_dotted_name(name) {
						out[name] = true
					}
				}
			}
		}
	}
	return out
}

// apply converts the V value of an option as the conversions do.
fn apply(v Val, convs []Conv) Val {
	mut x := v
	for i := convs.len - 1; i >= 0; i-- {
		match convs[i] {
			.cast {}
			.cstr {}
			.opt_cstr {
				if x.kind == .str && x.s == '' {
					x = Val{
						kind: .null
					}
				}
			}
			.opt_ptr {
				if x.kind != .null {
					x = unknown_val('a pointer to ${x.text()}')
				}
			}
			.addr {
				x = unknown_val('an address')
			}
			.slice_ptr {
				x = if x.kind == .zero {
					Val{
						kind: .null
					}
				} else {
					unknown_val('a C array of ${x.text()}')
				}
			}
			.modulo {
				if !(x.kind == .num && x.num == 0) {
					x = unknown_val('${x.text()} modulo the count')
				}
			}
			.or_flag {}
		}
	}
	return x
}

// is_constant reports whether `e` is a literal or a constant.
fn (c &DefCtx) is_constant(e string, mod string) bool {
	if e in ['nil', 'none', 'true', 'false'] || e.starts_with("'") || e.starts_with('"')
		|| e.starts_with("c'") || e.starts_with('c"') {
		return true
	}
	if _ := parse_num(e) {
		return true
	}
	if e.starts_with('.') && is_plain_name(e[1..]) {
		return true
	}
	if e.ends_with('}') && e.contains('{') && is_dotted_name(e.all_before('{')) {
		return true
	}
	if split_top_on(e, `|`).len > 1 {
		return split_top_on(e, `|`).all(c.is_constant(it, mod))
	}
	if is_dotted_name(e) {
		if e.count('.') >= 1 && is_type_name(e.all_before_last('.').all_after_last('.')) {
			return true // Enum.value
		}
		key := if e.contains('.') { qualified(e) } else { '${mod}.${e}' }
		return key in c.consts || e in known_values || key in known_values
	}
	return false
}

// ---- classification

// FnParam is a parameter of a function: its name and its type key.
struct FnParam {
	name string
	typ  string // as written
}

// fn_params returns the parameters of `f`, without its receiver.
fn fn_params(f VFn) []FnParam {
	mut out := []FnParam{}
	for p in split_top(f.params) {
		mut q := p.trim_space()
		if q.starts_with('mut ') {
			q = q[4..]
		}
		name := q.all_before(' ')
		if name == '' || name == q {
			continue
		}
		out << FnParam{name, q.all_after(' ').trim_space()}
	}
	return out
}

// Found is one classification of an argument, for the pub fns `roots`.
struct Found {
	kind   UseKind
	detail string
	roots  []string
	via    []string
}

// Classifier classifies the arguments for one defaulted parameter of one C function.
struct Classifier {
	ctx &DefCtx
	mod string
	idx FnIndex
	// the parameter and its C++ default
	param   string
	cpp     Val
	cpp_txt string
}

// classify classifies `arg`, passed in function `fi` at `pos` of its body.
fn (cl &Classifier) classify(fi int, arg string, pos int, depth int, via []string) []Found {
	f := cl.idx.fns[fi]
	core, convs := strip_conversions(arg, cl.ctx.ctypes)
	if depth > 12 {
		return [cl.found(fi, .computed, '`${arg}` (traced too deep)', via)]
	}
	// documented rules
	if core.starts_with('cend(') && cl.param.ends_with('_end') && cl.cpp.kind == .null {
		return [cl.found(fi, .rule, '`${arg}`: the end of a V string (V strings carry their length)', via)]
	}
	if convs.len > 0 && convs.last() == .addr && (cl.param == 'out' || cl.param.starts_with('out_')) && cl.cpp.kind == .null
		&& is_plain_name(core) && cl.is_local(f, core, pos) {
		return [cl.found(fi, .rule, '`${arg}`: an output the wrapper returns', via)]
	}
	if cl.ctx.is_constant(core, cl.mod) {
		return [cl.found(fi, .constant, '`${arg}`${cl.equals_note(core, convs)}', via)]
	}
	// a method of an option struct's embedded struct: cfg.item_spec(n, flags)
	if core.ends_with(')') && core.contains('(') {
		head := core.all_before('(')
		if head.count('.') == 1 && matching(core, head.len) == core.len - 1 {
			pname := head.all_before('.')
			mname := head.all_after('.')
			params := fn_params(f)
			for p in params {
				if p.name != pname {
					continue
				}
				if s := cl.ctx.structs[typ_key(p.typ, cl.mod)] {
					if s.is_params && cl.cpp.kind == .zero && s.embeds.any(cl.has_method(it, mname)) {
						// its flags argument goes into the struct's flags, which are 0 in
						// the default-constructed struct: it must be an option whose
						// default is 0 (the enum's zero value)
						bad := cl.method_flags(fi, s, mname, core[head.len + 1..core.len - 1],
							arg, pos, depth, via)
						if bad.len > 0 {
							return bad
						}
						if f.is_pub {
							return [
								cl.found(fi, .option, '`${arg}`: a method of the struct ${s.name} embeds, whose zero value is `${cl.cpp_txt}`', via),
							]
						}
						return cl.trace(fi, pname, '.' + core[pname.len + 1..], arg, depth,
							via)
					}
				}
			}
		}
		return [cl.found(fi, .computed, '`${arg}`', via)]
	}
	if !is_dotted_name(core) {
		return [cl.found(fi, .computed, '`${arg}`', via)]
	}
	head := core.all_before('.')
	rest := if core.contains('.') { core[head.len..] } else { '' }
	// a parameter
	for p in fn_params(f) {
		if p.name != head {
			continue
		}
		if !f.is_pub {
			return cl.trace(fi, head, rest, arg, depth, via)
		}
		s := cl.ctx.structs[typ_key(p.typ, cl.mod)] or { VStruct{} }
		if s.is_params && rest.count('.') == 1 {
			return [cl.option(fi, s, rest[1..], arg, convs, via)]
		}
		return [cl.found(fi, .positional, '`${arg}`: parameter `${head}` of the pub fn', via)]
	}
	// the receiver of a method
	if f.recv != '' && f.recv.trim_string_left('mut ').all_before(' ') == head {
		if !f.is_pub {
			return cl.trace(fi, '', rest, arg, depth, via)
		}
		return [cl.found(fi, .computed, '`${arg}`: from the receiver', via)]
	}
	// a local variable: what it is declared as
	if decl := local_decl(f.body, head, pos) {
		if decl.modified {
			return [cl.found(fi, .computed, '`${arg}`: `${head}` is changed after `${head} := ${decl.expr}`', via)]
		}
		// re-apply the conversions around the declared expression
		mut e := decl.expr + rest
		if rest != '' && !is_dotted_name(decl.expr) {
			return [cl.found(fi, .computed, '`${arg}`: `${head} := ${decl.expr}`', via)]
		}
		e = rewrap(arg, core, e)
		return cl.classify(fi, e, decl.pos, depth + 1, via)
	}
	return [cl.found(fi, .computed, '`${arg}`', via)]
}

// rewrap replaces `core` in `arg` by `e` (once, the last occurrence: the conversions
// are around it).
fn rewrap(arg string, core string, e string) string {
	i := arg.last_index(core) or { return e }
	return arg[..i] + e + arg[i + core.len..]
}

// method_flags classifies the argument for the parameter `flags` of method `mname` of a
// struct that option struct `s` embeds (`cfg.item_spec(n, u32(cfg.flags))`), against
// the flags of the default-constructed C++ struct (0). `inner` is the call's arguments.
// It returns the classifications that break the rule (none when it is an option with
// default 0).
fn (cl &Classifier) method_flags(fi int, s VStruct, mname string, inner string, arg string, pos int, depth int, via []string) []Found {
	mut m := VFn{}
	for emb in s.embeds {
		if mf := cl.method_of(emb, mname) {
			m = mf
			break
		}
	}
	margs := if inner.trim_space() == '' { []string{} } else { split_top_on(inner, `,`) }
	for k, mp in fn_params(m) {
		if mp.name != 'flags' {
			continue
		}
		if k >= margs.len {
			return [cl.found(fi, .computed, '`${arg}`: cannot read its flags argument', via)]
		}
		sub := Classifier{
			ctx:     cl.ctx
			mod:     cl.mod
			idx:     cl.idx
			param:   cl.param
			cpp:     num_val(0)
			cpp_txt: '${cl.cpp_txt}.Flags = 0'
		}
		return sub.classify(fi, margs[k], pos, depth + 1, via).filter(!(it.kind in [
			.option,
			.rule,
		])).map(Found{
			...it
			detail: 'the flags argument of `${arg}`: ${it.detail}'
		})
	}
	return []Found{}
}

// method_of returns method `name` of type `typ` (a type key).
fn (cl &Classifier) method_of(typ string, name string) ?VFn {
	short := typ.all_after_last('.')
	for i in cl.idx.methods[name] or { []int{} } {
		if cl.idx.fns[i].typ.trim_left('&') == short {
			return cl.idx.fns[i]
		}
	}
	return none
}

// has_method reports whether type `typ` (a type key) has a method `name`.
fn (cl &Classifier) has_method(typ string, name string) bool {
	short := typ.all_after_last('.')
	for i in cl.idx.methods[name] or { []int{} } {
		if cl.idx.fns[i].typ.trim_left('&') == short {
			return true
		}
	}
	return false
}

// is_local reports whether `name` is declared as a local variable of `f` before `pos`
// (`name := `, `mut a, mut name := `).
fn (cl &Classifier) is_local(f VFn, name string, pos int) bool {
	for line in f.body[..pos].split_into_lines() {
		t := line.trim_space()
		if !t.contains(' := ') {
			continue
		}
		for v in t.all_before(' := ').split(',') {
			if v.trim_space().trim_string_left('mut ').trim_space() == name {
				return true
			}
		}
	}
	return false
}

// equals_note says whether constant `core` is the C++ default.
fn (cl &Classifier) equals_note(core string, convs []Conv) string {
	v := apply(cl.ctx.v_value(core, '', cl.mod, 0), convs)
	if same(v, cl.cpp) {
		return ' (the C++ default)'
	}
	return ''
}

// option checks the default of field `field` of option struct `s`.
fn (cl &Classifier) option(fi int, s VStruct, field string, arg string, convs []Conv, via []string) Found {
	mut st := s
	mut found := false
	for _ in 0 .. 5 {
		if field in st.types {
			found = true
			break
		}
		mut next := ''
		for emb in st.embeds {
			if es := cl.ctx.structs[emb] {
				if field in es.types {
					next = emb
				}
			}
		}
		if next == '' {
			break
		}
		st = cl.ctx.structs[next] or { break }
	}
	if !found {
		return cl.found(fi, .computed, '`${arg}`: ${s.name} has no field `${field}`', via)
	}
	dv := st.defaults[field]
	v := apply(cl.ctx.v_value(dv, st.types[field], st.mod, 0), convs)
	shown := if dv == '' { '(no default: ${v.text()})' } else { '= ${dv}' }
	what := '`${arg}`, ${st.name.all_after('.')}.${field} ${shown}'
	if same(v, cl.cpp) {
		return cl.found(fi, .option, what, via)
	}
	if v.kind == .unknown {
		return cl.found(fi, .wrong_default, '${what}: cannot compare it with `${cl.cpp_txt}` (${v.s})',
			via)
	}
	return cl.found(fi, .wrong_default, '${what}: is ${v.text()}, the C++ default is `${cl.cpp_txt}`',
		via)
}

// found is a classification made in function `fi`, for the pub fns that reach it.
fn (cl &Classifier) found(fi int, kind UseKind, detail string, via []string) Found {
	return Found{
		kind:   kind
		detail: detail
		roots:  cl.ctx.roots['${cl.mod}:${fi}'] or { [cl.idx.fns[fi].name] }
		via:    via
	}
}

// trace follows parameter `pname` (or the receiver, when '') of private function `fi`
// to what its callers pass, followed by `rest` (`.field`, `.method(...)`).
fn (cl &Classifier) trace(fi int, pname string, rest string, arg string, depth int, via []string) []Found {
	f := cl.idx.fns[fi]
	mut k := -1
	if pname != '' {
		for i, p in fn_params(f) {
			if p.name == pname {
				k = i
			}
		}
	}
	sites := cl.ctx.callers[cl.mod][fi] or { []CallSite{} }
	mut v := via.clone()
	v << f.name
	if sites.len == 0 {
		return [cl.found(fi, .computed, '`${arg}`: ${f.name} is never called', v)]
	}
	mut out := []Found{}
	for s in sites {
		mut e := ''
		if pname == '' {
			e = s.recv
		} else if k >= 0 && k < s.args.len {
			e = s.args[k]
		}
		if e == '' {
			out << cl.found(s.caller, .computed, '`${arg}`: cannot read the argument of ${f.name}',
				v)
			continue
		}
		// the conversions of the argument stay around the caller's expression
		core, _ := strip_conversions(arg, cl.ctx.ctypes)
		full := if rest == '' { e } else { '${e}${rest}' }
		out << cl.classify(s.caller, rewrap(arg, core, full), s.pos, depth + 1, v)
	}
	return out
}

// LocalDecl is the declaration of a local variable.
struct LocalDecl {
	expr     string
	pos      int
	modified bool // assigned to (or a field of it) after the declaration
}

// local_decl finds the last declaration `[mut] name := expr` before `pos` in `body`.
fn local_decl(body string, name string, pos int) ?LocalDecl {
	mut found := LocalDecl{}
	mut ok := false
	mut is_mut := false
	mut line_start := 0
	for line_start < body.len && line_start <= pos {
		mut line_end := body.index_after('\n', line_start) or { body.len }
		if line_end < 0 {
			line_end = body.len
		}
		line := body[line_start..line_end]
		t := line.trim_left('\t ')
		for prefix in ['mut ${name} := ', '${name} := '] {
			if t.starts_with(prefix) {
				start := line_start + (line.len - t.len) + prefix.len
				found = LocalDecl{
					expr: expr_at(body, start)
					pos:  start
				}
				ok = true
				is_mut = prefix.starts_with('mut ')
			}
		}
		line_start = line_end + 1
	}
	if !ok {
		return none
	}
	if is_mut && assigns_to(body[expr_end(body, found.pos)..], name) {
		// changed after its declaration (a method of it called with a mutable receiver
		// is not seen)
		return LocalDecl{
			...found
			modified: true
		}
	}
	return found
}

const assign_ops = ['=', '|=', '&=', '^=', '+=', '-=', '*=', '/=', '%=', '<<=', '>>=', '<<', '++',
	'--']

// assigns_to reports whether `src` changes variable `name` anywhere outside strings and
// comments, also inside a one-line `if` or match arm: `name = x`, `name.f |= x`,
// `name[i] << x`, `name++`, or passes it as `mut name`.
fn assigns_to(src string, name string) bool {
	mut i := 0
	mut quote := u8(0)
	for i < src.len {
		c := src[i]
		if quote != 0 {
			if c == `\\` {
				i += 2
				continue
			}
			if c == quote {
				quote = 0
			}
			i++
			continue
		}
		if c == `'` || c == `"` || c == `\`` {
			quote = c
			i++
			continue
		}
		if c == `/` && i + 1 < src.len && src[i + 1] == `/` {
			i = src.index_after('\n', i) or { src.len }
			if i < 0 {
				i = src.len
			}
			continue
		}
		if !is_ident_start(c) {
			i++
			continue
		}
		mut j := i
		for j < src.len && is_ident(src[j]) {
			j++
		}
		word := src[i..j]
		after_dot := i > 0 && src[i - 1] == `.`
		start := i
		i = j
		if word != name || after_dot {
			continue
		}
		before := src[..start].trim_right(' \t')
		if before.ends_with('mut') && (before.len == 3 || !is_ident(before[before.len - 4])) {
			return true // `mut name`: passed to a mutable parameter
		}
		// the part of it that is changed: name.f.g, name[i]
		for j < src.len {
			if src[j] == `.` && j + 1 < src.len && is_ident_start(src[j + 1]) {
				j++
				for j < src.len && is_ident(src[j]) {
					j++
				}
			} else if src[j] == `[` {
				k := matching(src, j)
				if k < 0 {
					break
				}
				j = k + 1
			} else {
				break
			}
		}
		for j < src.len && src[j] in [` `, `\t`] {
			j++
		}
		rest := src[j..]
		for op in assign_ops {
			if rest.starts_with(op) && !(op == '=' && rest.starts_with('==')) {
				return true
			}
		}
	}
	return false
}

// expr_at returns the expression that starts at `i` and ends at the end of its line
// (or at the end of the brackets that are open there).
fn expr_at(s string, i int) string {
	return s[i..expr_end(s, i)].fields().join(' ')
}

// expr_end is where the expression that starts at `i` ends (see expr_at).
fn expr_end(s string, i int) int {
	mut depth := 0
	mut j := i
	mut quote := u8(0)
	for j < s.len {
		c := s[j]
		if quote != 0 {
			if c == `\\` {
				j += 2
				continue
			}
			if c == quote {
				quote = 0
			}
		} else if c == `'` || c == `"` || c == `\`` {
			quote = c
		} else if c in [`(`, `[`, `{`] {
			depth++
		} else if c in [`)`, `]`, `}`] {
			depth--
		} else if c == `\n` && depth == 0 {
			break
		}
		j++
	}
	return j
}

// ---- the check

// build_def_ctx indexes the modules for the check.
fn build_def_ctx(inp Inputs, mx FnIndex, px FnIndex) DefCtx {
	mut c := DefCtx{}
	for path in sorted_keys(inp.enum_files) {
		mod := if path.starts_with('plot/') { 'plot' } else { 'imgui' }
		parse_enums(inp.enum_files[path], mod, mut c.enums, mut c.cenums)
	}
	for mod, files in {
		'imgui': inp.module_files
		'plot':  inp.plot_files
	} {
		for path in sorted_keys(files) {
			parse_structs(files[path], mod, mut c.structs)
			parse_decls(files[path], mod, mut c.consts, mut c.aliases)
		}
	}
	c.ctypes = c_types([inp.struct_files, inp.module_files, inp.plot_files])
	c.idx['imgui'] = mx
	c.idx['plot'] = px
	for mod in ['imgui', 'plot'] {
		x := c.idx[mod]
		mut sites := map[int][]CallSite{}
		for i, f in x.fns {
			for r in refs(f.body) {
				if !r.called || r.parts[0] == 'C' {
					continue
				}
				for j in callees(x, r, false) {
					if x.fns[j].is_pub {
						continue
					}
					args := call_args(f.body, r) or { continue }
					recv := if r.after_dot {
						receiver_text(f.body, r.pos - 1)
					} else if r.parts.len > 1 {
						r.parts[..r.parts.len - 1].join('.')
					} else {
						''
					}
					sites[j] << CallSite{
						caller: i
						recv:   recv
						args:   args
						pos:    r.pos
					}
				}
			}
		}
		c.callers[mod] = sites.clone()
		// the pub fns that reach each function
		for i, _ in x.fns {
			mut seen := map[int]bool{}
			mut roots := map[string]bool{}
			reach_roots(x, sites, i, mut seen, mut roots)
			mut rs := roots.keys()
			rs.sort()
			c.roots['${mod}:${i}'] = rs
		}
	}
	return c
}

// reach_roots adds the pub fns that call function `i`, directly or through private
// functions, to `out`.
fn reach_roots(x FnIndex, sites map[int][]CallSite, i int, mut seen map[int]bool, mut out map[string]bool) {
	if seen[i] {
		return
	}
	seen[i] = true
	if x.fns[i].is_pub {
		out[x.fns[i].name] = true
		return
	}
	for s in sites[i] or { []CallSite{} } {
		reach_roots(x, sites, s.caller, mut seen, mut out)
	}
}

// check_defaults classifies every defaulted argument of every call of the public API
// in the hand-written files and applies the allow-list. It returns the uses (sorted)
// and adds invalid or stale allow-list lines to `errors`.
fn check_defaults(inp Inputs, mx FnIndex, px FnIndex, api_by_name map[string]ApiFn, mut errors []string) []DefaultUse {
	ctx := build_def_ctx(inp, mx, px)
	mut uses := []DefaultUse{}
	mut seen := map[string]bool{}
	for mod in ['imgui', 'plot'] {
		x := ctx.idx[mod]
		api := if mod == 'plot' { Api.plot } else { Api.imgui }
		for fi, f in x.fns {
			for r in refs(f.body) {
				if r.parts[0] != 'C' || r.parts.len != 2 || r.after_dot || !r.called {
					continue
				}
				af := api_by_name[r.parts[1]] or { continue }
				if af.defaults.len == 0 {
					continue
				}
				args := call_args(f.body, r) or { continue }
				line := f.line + 1 + f.body[..r.pos].count('\n')
				for k, a in af.args {
					d := af.defaults[a.name] or { continue }
					if k >= args.len {
						continue
					}
					cl := Classifier{
						ctx:     &ctx
						mod:     mod
						idx:     x
						param:   a.name
						cpp:     cpp_value(d, ctx.cenums)
						cpp_txt: d
					}
					if cl.cpp.kind == .unknown {
						errors << '${f.file}:${line}: ${af.name}: cannot read the C++ default `${d}` of ${a.name}'
						continue
					}
					for fd in cl.classify(fi, args[k], r.pos, 0, []string{}) {
						for root in fd.roots {
							u := DefaultUse{
								api:         api
								cfn:         af.name
								param:       a.name
								cpp_default: d
								wrapper:     root
								file:        f.file
								line:        line
								kind:        fd.kind
								detail:      fd.detail
								via:         fd.via.join(', ')
							}
							key := '${u.cfn}|${u.param}|${u.wrapper}|${u.file}|${u.line}|${u.kind}|${u.detail}'
							if key in seen {
								continue
							}
							seen[key] = true
							uses << u
						}
					}
				}
			}
		}
	}
	uses.sort_with_compare(compare_uses)
	apply_defaults_allow(mut uses, inp.defaults_allow, api_by_name, mut errors)
	return uses
}

// compare_uses orders the uses by API, function, parameter, pub fn and place.
fn compare_uses(a &DefaultUse, b &DefaultUse) int {
	if a.api != b.api {
		return int(a.api) - int(b.api)
	}
	for x in [[a.cfn, b.cfn], [a.param, b.param], [a.wrapper, b.wrapper], [a.file, b.file]] {
		if x[0] != x[1] {
			return if x[0] < x[1] { -1 } else { 1 }
		}
	}
	if a.line != b.line {
		return a.line - b.line
	}
	return if a.detail < b.detail {
		-1
	} else if a.detail > b.detail {
		1
	} else {
		0
	}
}

// apply_defaults_allow marks the violations that coverage/defaults_allow.txt allows, and
// adds its invalid and stale lines to `errors`.
fn apply_defaults_allow(mut uses []DefaultUse, src string, api_by_name map[string]ApiFn, mut errors []string) {
	mut allow := []DefaultAllow{}
	mut lines := map[string]int{}
	for al in parse_defaults_allow(src, mut errors) {
		where := '${defaults_allow_path}:${al.line}'
		key := '${al.cfn} ${al.param} ${al.wrapper}'
		if prev := lines[key] {
			errors << '${where}: `${key}` is already listed on line ${prev}'
			continue
		}
		lines[key] = al.line
		fns := api_by_name.keys().filter(it.match_glob(al.cfn))
		if fns.len == 0 {
			errors << '${where}: ${al.cfn} is not a public function'
			continue
		}
		if !fns.any(al.param in api_by_name[it].defaults) {
			errors << '${where}: ${al.param} is not a parameter of ${al.cfn} with a C++ default'
			continue
		}
		allow << al
	}
	for mut u in uses {
		if !u.kind.is_violation() {
			continue
		}
		for i, al in allow {
			if al.param == u.param && u.cfn.match_glob(al.cfn) && u.wrapper.match_glob(al.wrapper) {
				u.allow = al.reason
				allow[i].used = true
				break
			}
		}
	}
	for al in allow {
		if !al.used {
			errors << '${defaults_allow_path}:${al.line}: stale: no argument of ${al.wrapper} for ${al.param} of ${al.cfn} breaks the defaults rule (remove the line)'
		}
	}
}

// via_text writes the helpers an argument was traced through.
fn via_text(via string) string {
	return if via == '' { '' } else { ' (through ${via})' }
}

// line_text is one line of `coverage --defaults`.
fn (u DefaultUse) line_text() string {
	verdict := if u.allow != '' { 'allowed (${u.allow})' } else { u.kind.label() }
	return '${u.file}:${u.line}: ${u.wrapper}: ${u.cfn} ${u.param} (C++ default `${u.cpp_default}`): ${verdict}: ${u.detail}${via_text(u.via)}\n'
}
