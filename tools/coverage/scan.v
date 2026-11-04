module main

// A small scanner for formatted V source (`v fmt`): it finds the top-level functions
// and, in each body, the references to C functions and to other V functions. Within the
// module a call `.name(` is taken to mean every method called `name`: that
// over-approximates calls between functions, never under-approximates them. Calls made
// by the tests are resolved by the receiver's type where it can be found (types.v).

enum FnKind {
	free   // fn name()
	method // fn (r T) name()
	static // fn T.name()
}

struct VFn {
mut:
	name   string // display name: button, ListClipper.step, C.ImDrawList.add_line
	short  string // name without the type: button, step, add_line
	typ    string // receiver or static type ('' for free functions)
	recv   string // the receiver declaration of a method: `mut h Harness`
	params string // the parameter list, without the parentheses
	ret    string // the return type, as written ('' for none)
	kind   FnKind
	is_pub bool
	file   string
	line   int
	body   string // with comments removed
}

// A reference in a body: `a.b.c(`, split at the dots.
struct Ref {
	parts     []string
	called    bool // followed by `(`
	after_dot bool // preceded by `.`: a method of an expression (`f().step(`)
	pos       int  // where the first part starts in the body
}

// strip_comments removes // and (nested) /* */ comments; string literals are kept, so
// `//` in a string is not a comment. Newlines are kept, so line numbers stay valid.
fn strip_comments(src string) string {
	mut out := []u8{cap: src.len}
	mut i := 0
	for i < src.len {
		c := src[i]
		if c == `/` && i + 1 < src.len && src[i + 1] == `/` {
			for i < src.len && src[i] != `\n` {
				i++
			}
			continue
		}
		if c == `/` && i + 1 < src.len && src[i + 1] == `*` {
			mut depth := 0
			for i < src.len {
				if src[i] == `/` && i + 1 < src.len && src[i + 1] == `*` {
					depth++
					i += 2
					continue
				}
				if src[i] == `*` && i + 1 < src.len && src[i + 1] == `/` {
					depth--
					i += 2
					if depth == 0 {
						break
					}
					continue
				}
				if src[i] == `\n` {
					out << `\n`
				}
				i++
			}
			continue
		}
		if c == `'` || c == `"` || c == `\`` {
			out << c
			i++
			for i < src.len && src[i] != c && src[i] != `\n` {
				if src[i] == `\\` && i + 1 < src.len {
					out << src[i]
					i++
				}
				out << src[i]
				i++
			}
			if i < src.len {
				out << src[i]
				i++
			}
			continue
		}
		out << c
		i++
	}
	return out.bytestr()
}

// parse_fns returns the top-level functions of a formatted V file (header at column
// 0, body closed by `}` at column 0). Declarations of C functions are skipped.
fn parse_fns(file string, src string) []VFn {
	lines := strip_comments(src).split('\n')
	mut out := []VFn{}
	mut i := 0
	for i < lines.len {
		line := lines[i]
		mut rest := ''
		mut is_pub := false
		if line.starts_with('pub fn ') {
			rest = line['pub fn '.len..]
			is_pub = true
		} else if line.starts_with('fn ') {
			rest = line['fn '.len..]
		} else {
			i++
			continue
		}
		mut f := VFn{
			is_pub: is_pub
			file:   file
			line:   i + 1
		}
		if rest.starts_with('(') {
			recv := rest[1..].all_before(')')
			rest = rest[1..].all_after(')').trim_left(' ')
			f.kind = .method
			f.recv = recv
			f.typ = recv.fields().last().trim_left('&')
		}
		mut n := 0
		for n < rest.len && (rest[n].is_letter() || rest[n].is_digit() || rest[n] in [
			`_`,
			`.`,
		]) {
			n++
		}
		if n == 0 {
			// an operator method: fn (a Vec2) + (b Vec2) Vec2
			n = rest.index(' ') or { rest.len }
		}
		name := rest[..n]
		if f.kind == .free && name.starts_with('C.') {
			i++
			continue // fn C.strlen(s &char) uint
		}
		f.params, f.ret = signature(rest[n..])
		if f.kind == .free && name.contains('.') {
			f.kind = .static
			f.typ = name.all_before_last('.')
			f.short = name.all_after_last('.')
		} else {
			f.short = name
		}
		f.name = if f.typ == '' { f.short } else { '${f.typ}.${f.short}' }
		if line.ends_with('{}') {
			out << f // empty body
			i++
			continue
		}
		if !line.ends_with('{') {
			i++
			continue // no body
		}
		mut body := []string{}
		i++
		for i < lines.len && lines[i] != '}' {
			body << lines[i]
			i++
		}
		f.body = body.join('\n')
		out << f
		i++
	}
	return out
}

// signature splits what follows a function's name, `[T](a int, b T) ?T {`, into the
// parameter list and the return type.
fn signature(s string) (string, string) {
	mut i := 0
	if s.starts_with('[') {
		i = s.index(']') or { return '', '' } + 1
	}
	if i >= s.len || s[i] != `(` {
		return '', ''
	}
	end := matching(s, i)
	if end < 0 {
		return '', ''
	}
	return s[i + 1..end], s[end + 1..].trim_right('{}').trim_space()
}

// matching returns the index of the bracket that closes the one at `i` (`(`, `[` or
// `{`), skipping string literals; -1 when there is none.
fn matching(s string, i int) int {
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
			j++
			continue
		}
		if c == `'` || c == `"` || c == `\`` {
			quote = c
		} else if c in [`(`, `[`, `{`] {
			depth++
		} else if c in [`)`, `]`, `}`] {
			depth--
			if depth == 0 {
				return j
			}
		}
		j++
	}
	return -1
}

fn is_ident_start(c u8) bool {
	return c.is_letter() || c == `_`
}

fn is_ident(c u8) bool {
	return c.is_letter() || c.is_digit() || c == `_`
}

// refs returns the dotted names in `body`. String literals are skipped, except the
// code inside `${...}`.
fn refs(body string) []Ref {
	mut out := []Ref{}
	mut i := 0
	mut quote := u8(0)
	mut interp := []u8{} // the quotes of the strings whose ${...} we are in
	mut braces := []int{}
	mut depth := 0
	for i < body.len {
		c := body[i]
		if quote != 0 {
			if c == `\\` {
				i += 2
				continue
			}
			if c == quote {
				quote = 0
			} else if c == `$` && i + 1 < body.len && body[i + 1] == `{` {
				interp << quote
				braces << depth
				depth++
				quote = 0
				i += 2
				continue
			}
			i++
			continue
		}
		if c == `'` || c == `"` {
			quote = c
			i++
			continue
		}
		if c == `\`` {
			// a rune literal
			i++
			for i < body.len && body[i] != `\`` {
				if body[i] == `\\` {
					i++
				}
				i++
			}
			i++
			continue
		}
		if c == `{` {
			depth++
		} else if c == `}` {
			depth--
			if braces.len > 0 && depth == braces.last() {
				quote = interp.pop()
				braces.pop()
			}
		}
		if !is_ident_start(c) || (i > 0 && is_ident(body[i - 1])) {
			i++
			continue
		}
		// `.name` but not `...name` (struct update)
		after_dot := i > 0 && body[i - 1] == `.` && !(i > 1 && body[i - 2] == `.`)
		pos := i
		mut parts := []string{}
		for {
			start := i
			for i < body.len && is_ident(body[i]) {
				i++
			}
			parts << body[start..i]
			if i + 1 < body.len && body[i] == `.` && is_ident_start(body[i + 1]) {
				i++
				continue
			}
			break
		}
		mut j := i
		// generic calls: f[T](...)
		if j < body.len && body[j] == `[` && parts.last().len > 0 {
			k := body.index_after('](', j) or { -1 }
			if k > 0 && !body[j..k].contains('\n') && !body[j..k].contains(' ') {
				j = k + 1
			}
		}
		out << Ref{
			parts:     parts
			called:    j < body.len && body[j] == `(`
			after_dot: after_dot
			pos:       pos
		}
	}
	return out
}

fn is_type_name(s string) bool {
	return s.len > 0 && s[0].is_capital()
}

// FnIndex finds functions by how they are referenced.
struct FnIndex {
mut:
	fns     []VFn
	free    map[string][]int // short name -> free functions
	methods map[string][]int // short name -> methods
	static  map[string][]int // Type.name -> static functions
}

fn FnIndex.new(fns []VFn) FnIndex {
	mut x := FnIndex{
		fns: fns
	}
	for i, f in fns {
		match f.kind {
			.free { x.free[f.short] << i }
			.method { x.methods[f.short] << i }
			.static { x.static[f.name] << i }
		}
	}
	return x
}
