module main

// Which method a test calls. A call `x.name(` in a test is resolved by the type of `x`
// where the scanner can find it: from a declaration (`x := imgui.TextFilter.new()`,
// `mut x := plot.f()`, `for x in y.fonts()`), a parameter (`fn (mut h testing.Harness)`,
// `dl &C.ImDrawList`), a struct field (`p.filter`, `imgui.io().Fonts`) or the return
// type of a call (`imgui.window_draw_list().add_line(`). When the type is not found, the
// call counts only for a method whose name no other method of imgui, imgui.plot or
// imgui.testing has, and that is not a method of V's builtin types: `p.list.clear()`
// says nothing about TextFilter.clear.

// builtin_methods are the methods of V's builtin types (string, arrays, maps, numbers;
// vlib/builtin and the ones the compiler provides): a call of one of these names on a
// value of unknown type is not taken for a wrapper of the same name.
const builtin_methods = ['after', 'after_char', 'all', 'all_after', 'all_after_first', 'all_after_last',
	'all_before', 'all_before_last', 'any', 'ascii_str', 'at', 'before', 'bin', 'bool', 'byterune',
	'bytes', 'bytestr', 'camel_to_snake', 'capitalize', 'char_str', 'clear', 'clone', 'clone_to_depth',
	'close', 'compare', 'contains', 'contains_any', 'contains_any_substr', 'contains_only',
	'contains_u8', 'count', 'delete', 'delete_last', 'delete_many', 'drop', 'ends_with', 'ensure_cap',
	'eq_epsilon', 'expand_tabs', 'f32', 'f64', 'fields', 'filter', 'find_between', 'first', 'format',
	'free', 'get', 'graphemes', 'grow_cap', 'grow_len', 'hash', 'hex', 'hex2', 'hex_full', 'i16',
	'i32', 'i64', 'i8', 'index', 'index_after', 'index_any', 'index_u8', 'insert', 'int', 'is_alnum',
	'is_ascii', 'is_bin_digit', 'is_blank', 'is_capital', 'is_digit', 'is_hex_digit', 'is_identifier',
	'is_int', 'is_letter', 'is_lower', 'is_oct_digit', 'is_pure_ascii', 'is_space', 'is_title',
	'is_upper', 'join', 'join_lines', 'keys', 'last', 'last_index', 'last_index_u8', 'len_utf8',
	'limit', 'lpad', 'map', 'match_glob', 'max', 'min', 'move', 'msg', 'normalize_tabs', 'parse_int',
	'parse_uint', 'pop', 'pop_left', 'prepend', 'push_many', 'repeat', 'replace', 'replace_char',
	'replace_each', 'replace_once', 'reverse', 'reverse_in_place', 'rpad', 'rsplit', 'rsplit_any',
	'rsplit_nth', 'rsplit_once', 'runes', 'snake_to_camel', 'sort', 'sort_with_compare', 'sorted',
	'sorted_with_compare', 'split', 'split_any', 'split_by_space', 'split_into_lines', 'split_n',
	'split_nth', 'split_once', 'starts_with', 'starts_with_capital', 'str', 'str_escaped', 'string',
	'strip_margin', 'substr', 'title', 'to_lower', 'to_upper', 'to_wide', 'trim', 'trim_indent',
	'trim_left', 'trim_right', 'trim_space', 'trim_string_left', 'trim_string_right', 'try_pop',
	'try_push', 'u16', 'u32', 'u64', 'u8', 'uncapitalize', 'values', 'vbytes', 'vstring', 'wait',
	'wrap']

const modules = ['imgui', 'plot', 'testing']

// A method (or function) of one of the modules: the index of its FnIndex and the
// position in it.
struct Target {
	mod string // imgui, plot or testing
	idx int
}

// Typer knows the types of the module functions and of struct fields.
struct Typer {
mut:
	rets    map[string]string            // 'imgui.f', 'imgui.T.new', 'C.ImDrawList.m', 'C.igF', 'main:<file>.f' -> type
	fields  map[string]map[string]string // type -> field -> type
	methods map[string][]Target          // '<type>.<name>' -> methods
	by_name map[string][]Target          // name -> every method of that name
}

// qualified returns the key of a type written with a module (`imgui.Vec2`,
// `plot.Point`, `testing.Harness`, `imgui.plot.Point`).
fn qualified(s string) string {
	if s.starts_with('imgui.plot.') {
		return 'plot.' + s['imgui.plot.'.len..]
	}
	return s
}

// struct_fields parses the struct declarations of a formatted V file of module `mod`
// into `out`: type -> field -> type.
fn struct_fields(src string, mod string, mut out map[string]map[string]string) {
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
		i++
		if name == '' {
			continue
		}
		key := if name.starts_with('C.') { name } else { '${mod}.${name}' }
		mut fs := map[string]string{}
		for i < lines.len && lines[i] != '}' {
			f := lines[i].trim_space()
			i++
			if f == '' || f.ends_with(':') || f.starts_with('@[') {
				continue
			}
			parts := f.all_before('=').fields()
			if parts.len < 2 {
				continue // an embedded struct
			}
			fs[parts[0]] = typ_key(parts[1..].join(' '), mod)
		}
		out[key] = fs.clone()
	}
}

// typ_key turns a type as written in module `mod` into a key: `&C.ImFont` ->
// `C.ImFont`, `?TextFilter` (in imgui) -> `imgui.TextFilter`, `[]&C.ImFont` ->
// `[]C.ImFont`, `map[string]Rect` -> `map:imgui.Rect`, `imgui.plot.Point` ->
// `plot.Point`. Builtin types stay as they are; other shapes (functions, multiple
// returns) are ''.
fn typ_key(t string, mod string) string {
	mut s := t.trim_space()
	for {
		old := s
		for p in ['mut ', 'shared ', '?', '!', '&', '*'] {
			if s.starts_with(p) {
				s = s[p.len..].trim_space()
			}
		}
		if s == old {
			break
		}
	}
	if s.starts_with('[]') {
		e := typ_key(s[2..], mod)
		return if e == '' { '' } else { '[]' + e }
	}
	if s.starts_with('[') {
		k := s.index(']') or { return '' }
		e := typ_key(s[k + 1..], mod)
		return if e == '' { '' } else { '[]' + e }
	}
	if s.starts_with('map[') {
		// map[K]V: indexing gives V
		k := matching(s, 3)
		if k < 0 {
			return ''
		}
		v := typ_key(s[k + 1..], mod)
		return if v == '' { '' } else { 'map:' + v }
	}
	if s == '' || s.starts_with('fn ') || s.starts_with('fn(') || s.starts_with('(')
		|| s.contains(' ') {
		return ''
	}
	s = s.all_before('[')
	if s.starts_with('C.') {
		return s
	}
	if s.contains('.') {
		return qualified(s)
	}
	if !s[0].is_capital() {
		return s
	}
	return '${mod}.${s}'
}

// Typer.new indexes the functions of the modules (and the test files' own functions,
// as module `main`; each file as a module of its own) and the struct and C function
// declarations of `struct_srcs` (path -> [module, source]).
fn Typer.new(idx map[string]FnIndex, struct_srcs map[string][]string) Typer {
	mut t := Typer{}
	for mod in sorted_keys_idx(idx) {
		x := idx[mod]
		for i, f in x.fns {
			// every test file is a program of its own
			m := if mod == 'main' { test_mod(f.file) } else { mod }
			match f.kind {
				.free {
					t.rets['${m}.${f.short}'] = typ_key(f.ret, m)
				}
				.static {
					t.rets['${typ_key(f.typ, m)}.${f.short}'] = typ_key(f.ret, m)
				}
				.method {
					recv := typ_key(f.typ, m)
					t.rets['${recv}.${f.short}'] = typ_key(f.ret, m)
					if mod in modules {
						t.methods['${recv}.${f.short}'] << Target{mod, i}
						t.by_name[f.short] << Target{mod, i}
					}
				}
			}
		}
	}
	mut paths := struct_srcs.keys()
	paths.sort()
	for path in paths {
		ms := struct_srcs[path]
		struct_fields(ms[1], ms[0], mut t.fields)
		// the C functions of the raw binding: fn C.igGetMainViewport() &C.ImGuiViewport
		for line in ms[1].split_into_lines() {
			if line.starts_with('fn C.') {
				rest := line['fn C.'.len..]
				name := rest.all_before('(')
				_, ret := signature(rest[name.len..])
				t.rets['C.${name}'] = typ_key(ret, ms[0])
			}
		}
	}
	return t
}

fn sorted_keys_idx(m map[string]FnIndex) []string {
	mut k := m.keys()
	k.sort()
	return k
}

// A variable's type from a declaration at `pos` of a body.
struct Decl {
	pos  int
	name string
	typ  string
}

// declarations finds the variables of `body` (a function of module `mod`, with its
// receiver and parameters) and their types, in the order they are declared.
fn (t &Typer) declarations(f VFn, mod string) []Decl {
	mut out := []Decl{}
	if f.recv != '' {
		out << param_decls(f.recv, mod, -1)
	}
	out << param_decls(f.params, mod, -1)
	body := f.body
	mut line_start := 0
	for line_start < body.len {
		mut line_end := body.index_after('\n', line_start) or { body.len }
		if line_end < 0 {
			line_end = body.len
		}
		line := body[line_start..line_end]
		trimmed := line.trim_left('\t ')
		indent := line.len - trimmed.len
		pos := line_start + indent
		// closures and nested function literals: fn [captures] (params)
		mut k := 0
		for {
			j := line.index_after('fn ', k) or { -1 }
			if j < 0 {
				break
			}
			if j == 0 || !is_ident(line[j - 1]) {
				mut rest := line[j + 3..].trim_left(' ')
				if rest.starts_with('[') {
					rest = rest.all_after(']').trim_left(' ')
				}
				if rest.starts_with('(') {
					e := matching(rest, 0)
					if e > 0 {
						out << param_decls(rest[1..e], mod, line_start + j)
					}
				}
			}
			k = j + 3
		}
		// [mut] name := expr
		mut d := trimmed
		if d.starts_with('mut ') {
			d = d[4..]
		}
		mut n := 0
		for n < d.len && is_ident(d[n]) {
			n++
		}
		if n > 0 && d[n..].starts_with(' := ') && is_ident_start(d[0]) {
			start := pos + (trimmed.len - d.len) + n + 4
			out << Decl{pos, d[..n], t.expr_type(body[start..], mod, out, pos)}
		} else if n > 0 && d[n..].starts_with(', ') && d.contains(' := ') {
			// a, b := x, y
			vars := d.all_before(' := ').split(',').map(it.trim_space().trim_string_left('mut '))
			vals := split_top(d.all_after(' := '))
			if vars.len == vals.len {
				for k2, v in vars {
					out << Decl{pos, v, t.expr_type(vals[k2], mod, out, pos)}
				}
			}
		}
		// for x in expr / for i, x in expr
		if trimmed.starts_with('for ') && trimmed.contains(' in ') {
			vars := trimmed[4..].all_before(' in ').split(',').map(it.trim_space().trim_string_left('mut '))
			expr_start := pos + trimmed.index(' in ') or { 0 } + 4
			et := t.expr_type(body[expr_start..], mod, out, pos)
			if et.starts_with('[]') && vars.len > 0 {
				out << Decl{pos, vars.last(), et[2..]}
			}
		}
		line_start = line_end + 1
	}
	return out
}

// param_decls declares the parameters of a parameter list (`mut h testing.Harness,
// dl &C.ImDrawList`).
fn param_decls(params string, mod string, pos int) []Decl {
	mut out := []Decl{}
	for p in split_top(params) {
		mut q := p.trim_space()
		if q.starts_with('mut ') {
			q = q[4..]
		}
		name := q.all_before(' ')
		if name == '' || name == q || !is_ident_start(name[0]) {
			continue
		}
		out << Decl{pos, name, typ_key(q.all_after(' '), mod)}
	}
	return out
}

// split_top splits at the commas that are not inside brackets.
fn split_top(s string) []string {
	mut out := []string{}
	mut depth := 0
	mut start := 0
	for i, c in s {
		if c in [`(`, `[`, `{`] {
			depth++
		} else if c in [`)`, `]`, `}`] {
			depth--
		} else if c == `,` && depth == 0 {
			out << s[start..i]
			start = i + 1
		}
	}
	out << s[start..]
	return out
}

fn lookup(decls []Decl, name string, pos int) string {
	mut typ := ''
	for d in decls {
		if d.pos > pos {
			break
		}
		if d.name == name {
			typ = d.typ
		}
	}
	return typ
}

// expr_type returns the type of the expression at the start of `s` (it reads as far as
// the expression goes), or '' when it cannot tell.
fn (t &Typer) expr_type(s string, mod string, decls []Decl, pos int) string {
	mut e := s.trim_left(' \t')
	for {
		old := e
		for p in ['mut ', '&', '*'] {
			if e.starts_with(p) {
				e = e[p.len..].trim_left(' ')
			}
		}
		if e.starts_with('unsafe {') {
			e = e['unsafe {'.len..].trim_left(' \n\t')
		}
		if e == old {
			break
		}
	}
	// the head: names joined by dots
	mut i := 0
	mut names := []string{}
	for {
		start := i
		for i < e.len && is_ident(e[i]) {
			i++
		}
		if i == start {
			break
		}
		names << e[start..i]
		if i + 1 < e.len && e[i] == `.` && is_ident_start(e[i + 1]) {
			i++
			continue
		}
		break
	}
	if names.len == 0 {
		return ''
	}
	called := i < e.len && e[i] == `(`
	literal := i < e.len && e[i] == `{`
	// the type of the head and how many of its names it used
	mut typ := ''
	mut used := 0
	first := names[0]
	if first in modules && names.len >= 2 {
		if is_type_name(names[1]) {
			if names.len >= 3 && (names.len > 3 || called) {
				typ = t.rets['${first}.${names[1]}.${names[2]}'] or { '' }
				used = 3
			} else if names.len == 2 && literal {
				typ = '${first}.${names[1]}'
				used = 2
			}
		} else if names.len == 2 && called {
			typ = t.rets['${first}.${names[1]}'] or { '' }
			used = 2
		} else if names.len > 2 && is_ident_start(names[1][0]) {
			// imgui.f().x is not a head; imgui.plot.f( is module imgui.plot
			if first == 'imgui' && names[1] == 'plot' {
				return t.expr_type(e['imgui.'.len..], mod, decls, pos)
			}
		}
	} else if first == 'C' && names.len >= 2 {
		if literal && names.len == 2 {
			typ = 'C.${names[1]}'
		} else if called && names.len == 2 {
			typ = t.rets['C.${names[1]}'] or { '' } // a function of the raw binding
		}
		used = names.len
	} else if is_type_name(first) {
		if literal && names.len == 1 {
			typ = '${mod}.${first}'
		}
		used = names.len
	} else {
		if names.len == 1 && called {
			typ = t.rets['${mod}.${first}'] or { '' }
		} else {
			typ = lookup(decls, first, pos)
		}
		used = 1
	}
	if typ == '' && used < names.len && used > 0 {
		return ''
	}
	// the rest: .field, .method(...), [index], calls and literals
	mut rest := names[used..].clone()
	mut j := i
	for {
		if rest.len > 0 {
			name := rest[0]
			rest.delete(0)
			if typ == '' {
				return ''
			}
			if rest.len == 0 && j < e.len && e[j] == `(` {
				typ = t.rets['${typ}.${name}'] or { '' }
			} else {
				typ = t.fields[typ][name] or { '' }
			}
			continue
		}
		if j >= e.len {
			break
		}
		c := e[j]
		if c == `(` || c == `{` {
			k := matching(e, j)
			if k < 0 {
				break
			}
			j = k + 1
			continue
		}
		if c == `[` {
			k := matching(e, j)
			if k < 0 {
				break
			}
			typ = if typ.starts_with('[]') {
				typ[2..]
			} else if typ.starts_with('map:') {
				typ[4..]
			} else {
				''
			}
			j = k + 1
			continue
		}
		if c == `?` || c == `!` {
			j++
			continue
		}
		if c == `.` && j + 1 < e.len && is_ident_start(e[j + 1]) {
			k := j + 1
			mut m := k
			for m < e.len && is_ident(e[m]) {
				m++
			}
			rest << e[k..m]
			j = m
			continue
		}
		break
	}
	return typ
}

// receiver_text returns the expression before the `.` at `dot` in `body`: `f(x)` for
// `f(x).name(`, `a.b[i]` for `a.b[i].name(`.
fn receiver_text(body string, dot int) string {
	mut i := dot - 1
	for i >= 0 {
		c := body[i]
		if c == `)` || c == `]` || c == `}` {
			open := match c {
				`)` { `(` }
				`]` { `[` }
				else { `{` }
			}
			mut depth := 0
			for i >= 0 {
				if body[i] == c {
					depth++
				} else if body[i] == open {
					depth--
					if depth == 0 {
						break
					}
				}
				i--
			}
			i--
			continue
		}
		if is_ident(c) || c == `.` || c == `?` || c == `!` {
			i--
			continue
		}
		break
	}
	return body[i + 1..dot]
}

// method_targets resolves the method call `r` in function `f` of module `mod` (a test
// or harness function) to the methods of the modules it may call.
fn (t &Typer) method_targets(f VFn, mod string, decls []Decl, r Ref) []Target {
	name := r.parts.last()
	mut recv := ''
	if r.after_dot {
		head := receiver_text(f.body, r.pos - 1)
		recv = head
		if r.parts.len > 1 {
			recv += '.' + r.parts[..r.parts.len - 1].join('.')
		}
	} else {
		recv = r.parts[..r.parts.len - 1].join('.')
	}
	typ := t.expr_type(recv, mod, decls, r.pos)
	if typ != '' {
		return t.methods['${typ}.${name}'] or { []Target{} }
	}
	all := t.by_name[name] or { []Target{} }
	if all.len == 1 && name !in builtin_methods {
		return all
	}
	return []Target{}
}
