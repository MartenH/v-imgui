// Tests of the value widgets (group values): drags, sliders, vertical sliders, number
// fields with 2/3/4 components and of any number type, ranges, flag checkboxes, int
// radio buttons, Value() and the plots. Every widget is drawn in a headless frame (so
// Dear ImGui's asserts check its use) and driven with the mouse or keyboard.
module main

import imgui
import imgui.testing

fn test_data_type_of() {
	assert imgui.data_type_of[i8]() == .s8
	assert imgui.data_type_of[u8]() == .u8
	assert imgui.data_type_of[i16]() == .s16
	assert imgui.data_type_of[u16]() == .u16
	assert imgui.data_type_of[i32]() == .s32
	assert imgui.data_type_of[u32]() == .u32
	assert imgui.data_type_of[int]() == if sizeof(int) == 8 {
		imgui.DataType.s64
	} else {
		imgui.DataType.s32
	}
	assert imgui.data_type_of[i64]() == .s64
	assert imgui.data_type_of[u64]() == .u64
	assert imgui.data_type_of[f32]() == .float
	assert imgui.data_type_of[f64]() == .double
}

// left/right/top/bottom return a point just inside an edge of a recorded item.
fn left(r testing.ItemRect) imgui.Vec2 {
	return imgui.vec2(r.min.x + 3, r.center().y)
}

fn right(r testing.ItemRect) imgui.Vec2 {
	return imgui.vec2(r.max.x - 3, r.center().y)
}

fn top(r testing.ItemRect) imgui.Vec2 {
	return imgui.vec2(r.center().x, r.min.y + 2)
}

fn bottom(r testing.ItemRect) imgui.Vec2 {
	return imgui.vec2(r.center().x, r.max.y - 2)
}

// drag_right drags from just inside the left edge of `name` by `dx` pixels. It first
// waits for the double-click time, so that pressing where the previous drag started is
// not a double click (which turns a drag box into a text field).
fn drag_right(mut h testing.Harness, name string, dx f32, ui testing.UiFn) {
	h.run(20, ui)
	from := left(h.item(name))
	h.drag(from, from + imgui.vec2(dx, 0), ui)
}

// ---- drags

struct DragFloats {
mut:
	f2      [2]f32
	f3      [3]f32
	f4      [4]f32
	lo      f32 = 10
	hi      f32 = 20
	changed map[string]int
}

fn test_drag_float_n_and_range() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &DragFloats{
		f2: [f32(1), 2]!
		f3: [f32(1), 2, 3]!
		f4: [f32(1), 2, 3, 4]!
	}
	ui := fn [mut p] (mut h testing.Harness) {
		if imgui.drag_float2('##f2', &p.f2) {
			p.changed['f2']++
		}
		h.record('f2')
		if imgui.drag_float3('##f3', &p.f3, speed: 0.5, min: 0, max: 30) {
			p.changed['f3']++
		}
		h.record('f3')
		if imgui.drag_float4('##f4', &p.f4,
			speed:  2
			format: '%.1f'
			flags:  .no_speed_tweaks
		) {
			p.changed['f4']++
		}
		h.record('f4')
		if imgui.drag_float_range2('##range', &p.lo, &p.hi,
			min:        0
			max:        100
			format:     'lo %.1f'
			format_max: 'hi %.1f'
		)
		{
			p.changed['range']++
		}
		h.record('range')
	}
	h.frame(ui)
	assert h.overlaps() == []
	assert h.clipped() == []
	// dragging the first box changes only the first component
	drag_right(mut h, 'f2', 60, ui)
	assert p.f2[0] > 30 && p.f2[0] < 70
	assert p.f2[1] == 2
	assert p.changed['f2'] > 0
	// speed 0.5 and a maximum of 30
	drag_right(mut h, 'f3', 300, ui)
	assert p.f3[0] == 30
	assert p.f3[1] == 2 && p.f3[2] == 3
	// speed 2, rounded to the format's one decimal
	drag_right(mut h, 'f4', 40, ui)
	assert p.f4[0] > 40
	assert p.f4[0] == f32(int(p.f4[0] * 10)) / 10
	assert p.f4[1..] == [f32(2), 3, 4]
	// the lower box cannot pass the upper value
	drag_right(mut h, 'range', 200, ui)
	assert p.lo == 20
	assert p.hi == 20
	assert p.changed['range'] > 0
}

struct DragInts {
mut:
	i       int = 5
	i2      [2]int
	i3      [3]int
	i4      [4]int
	lo      int = 1
	hi      int = 100
	changed map[string]int
}

fn test_drag_int_n_and_range() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	big := 1 << 40
	mut p := &DragInts{
		i2: [big, 7]!
		i3: [1, 2, 3]!
		i4: [1, 2, 3, 4]!
	}
	ui := fn [mut p] (mut h testing.Harness) {
		if imgui.drag_int('##i', &p.i, min: 0, max: 10) {
			p.changed['i']++
		}
		h.record('i')
		if imgui.drag_int2('##i2', &p.i2) {
			p.changed['i2']++
		}
		h.record('i2')
		if imgui.drag_int3('##i3', &p.i3, speed: 0.5, format: '%d px') {
			p.changed['i3']++
		}
		h.record('i3')
		if imgui.drag_int4('##i4', &p.i4, min: -3, max: 3, flags: imgui.slider_flags_always_clamp) {
			p.changed['i4']++
		}
		h.record('i4')
		if imgui.drag_int_range2('##range', &p.lo, &p.hi,
			speed:      1
			min:        0
			max:        50
			format_max: 'up to %d'
		)
		{
			p.changed['range']++
		}
		h.record('range')
	}
	h.frame(ui)
	assert h.overlaps() == []
	drag_right(mut h, 'i', 200, ui)
	assert p.i == 10
	// the second box: the first value (outside the C int range) is left alone
	r2 := h.item('i2')
	from := imgui.vec2(r2.max.x - 10, r2.center().y)
	h.drag(from, from + imgui.vec2(30, 0), ui)
	assert p.i2[0] == big
	assert p.i2[1] > 7 + 10
	drag_right(mut h, 'i3', -60, ui)
	assert p.i3[0] < -10
	assert p.i3[1] == 2 && p.i3[2] == 3
	drag_right(mut h, 'i4', -100, ui)
	assert p.i4 == [-3, 2, 3, 4]! // clamped when changed
	assert p.changed['i'] > 0 && p.changed['i2'] > 0 && p.changed['i3'] > 0
	assert p.changed['i4'] > 0
	// the lower value is clamped to the minimum
	drag_right(mut h, 'range', -100, ui)
	assert p.lo == 0
	assert p.hi == 100
	assert p.changed['range'] > 0
}

struct DragScalars {
mut:
	a  i8 = 3
	b  u64
	c  f64   = 1.5
	d  int   = 7
	n  []u16 = [u16(10), 20, 30]
	ok []bool
}

fn test_drag_scalar() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &DragScalars{}
	ui := fn [mut p] (mut h testing.Harness) {
		p.ok << imgui.drag_scalar('##a', &p.a, min: -10, max: 10)
		h.record('a')
		p.ok << imgui.drag_scalar('##b', &p.b)
		h.record('b')
		p.ok << imgui.drag_scalar('##c', &p.c, speed: 0.5, format: '%.2f')
		h.record('c')
		p.ok << imgui.drag_scalar('##d', &p.d, flags: .no_input)
		h.record('d')
		p.ok << imgui.drag_scalar_n('##n', mut p.n, max: u16(25), min: u16(0))
		h.record('n')
		// nothing to draw
		mut empty := []f32{}
		p.ok << imgui.drag_scalar_n('##empty', mut empty)
	}
	h.frame(ui)
	assert h.overlaps() == []
	drag_right(mut h, 'a', 200, ui)
	assert p.a == 10
	// without bounds an unsigned value stops at 0
	drag_right(mut h, 'b', -100, ui)
	assert p.b == 0
	drag_right(mut h, 'b', 60, ui)
	assert p.b > 30
	drag_right(mut h, 'c', 40, ui)
	assert p.c > 10 && p.c < 30
	drag_right(mut h, 'd', -50, ui)
	assert p.d < -20
	// only the first component moves, up to the maximum
	drag_right(mut h, 'n', 100, ui)
	assert p.n == [u16(25), 20, 30]
	assert true in p.ok
}

// ---- sliders

struct Sliders {
mut:
	f2    [2]f32 = [f32(5), 5]!
	f3    [3]f32 = [f32(5), 5, 5]!
	f4    [4]f32 = [f32(5), 5, 5, 5]!
	i2    [2]int = [5, 5]!
	i3    [3]int = [5, 5, 5]!
	i4    [4]int = [5, 5, 5, 5]!
	angle f32
	small f32
	n     map[string]int
}

fn test_slider_n_and_angle() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Sliders{}
	ui := fn [mut p] (mut h testing.Harness) {
		if imgui.slider_float2('##f2', &p.f2, 0, 10) {
			p.n['f2']++
		}
		h.record('f2')
		if imgui.slider_float3('##f3', &p.f3, 0, 10, format: '%.1f') {
			p.n['f3']++
		}
		h.record('f3')
		if imgui.slider_float4('##f4', &p.f4, 0, 10, flags: .logarithmic) {
			p.n['f4']++
		}
		h.record('f4')
		if imgui.slider_int2('##i2', &p.i2, 0, 10) {
			p.n['i2']++
		}
		h.record('i2')
		if imgui.slider_int3('##i3', &p.i3, 0, 10, format: '%d%%') {
			p.n['i3']++
		}
		h.record('i3')
		if imgui.slider_int4('##i4', &p.i4, 0, 10, flags: imgui.slider_flags_always_clamp) {
			p.n['i4']++
		}
		h.record('i4')
		if imgui.slider_angle('##angle', &p.angle) {
			p.n['angle']++
		}
		h.record('angle')
		imgui.slider_angle('##small', &p.small, degrees_min: 0, degrees_max: 90, format: '%.1f')
		h.record('small')
	}
	h.frame(ui)
	assert h.overlaps() == []
	assert h.clipped() == []
	// the left edge of the first slider sets its minimum, the right edge of the last
	// slider its maximum; the others keep their value
	h.click(left(h.item('f2')), ui)
	h.click(right(h.item('f2')), ui)
	assert p.f2 == [f32(0), 10]!
	h.click(left(h.item('f3')), ui)
	assert p.f3 == [f32(0), 5, 5]!
	h.click(right(h.item('f4')), ui)
	assert p.f4 == [f32(5), 5, 5, 10]!
	h.click(left(h.item('i2')), ui)
	h.click(right(h.item('i2')), ui)
	assert p.i2 == [0, 10]!
	h.click(right(h.item('i3')), ui)
	assert p.i3 == [5, 5, 10]!
	h.click(left(h.item('i4')), ui)
	assert p.i4 == [0, 5, 5, 5]!
	for name in ['f2', 'f3', 'f4', 'i2', 'i3', 'i4'] {
		assert p.n[name] > 0, name
	}
	// the angle is in radians, the slider in degrees (-360 .. 360 by default)
	h.click(right(h.item('angle')), ui)
	assert p.angle > 6.2 && p.angle < 6.3
	h.click(left(h.item('angle')), ui)
	assert p.angle < -6.2 && p.angle > -6.3
	assert p.n['angle'] > 0
	h.click(right(h.item('small')), ui)
	assert p.small > 1.55 && p.small < 1.58
}

struct ScalarSliders {
mut:
	a  u8 = 50
	b  i64
	c  []f64 = [0.5, 0.5]
	d  f32   = 0.5
	e  int   = 50
	g  i16
	ok []bool
}

fn test_slider_scalar_and_vertical() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &ScalarSliders{}
	ui := fn [mut p] (mut h testing.Harness) {
		p.ok << imgui.slider_scalar('##a', &p.a, u8(0), u8(200))
		h.record('a')
		p.ok << imgui.slider_scalar('##b', &p.b, i64(-1000), i64(1000), format: '%lld units')
		h.record('b')
		p.ok << imgui.slider_scalar_n('##c', mut p.c, -1.0, 1.0,
			flags: imgui.slider_flags_always_clamp
		)
		h.record('c')
		mut empty := []i32{}
		p.ok << imgui.slider_scalar_n('##empty', mut empty, i32(0), i32(1))
		imgui.v_slider_float('##d', imgui.vec2(20, 100), &p.d, 0, 1)
		h.record('d')
		imgui.same_line()
		imgui.v_slider_int('##e', imgui.vec2(20, 100), &p.e, 0, 100, format: '%d%%')
		h.record('e')
		imgui.same_line()
		imgui.v_slider_scalar('##g', imgui.vec2(30, 120), &p.g, i16(-5), i16(5))
		h.record('g')
	}
	h.frame(ui)
	assert h.overlaps() == []
	assert h.item('d').size() == imgui.vec2(20, 100)
	assert h.item('e').size() == imgui.vec2(20, 100)
	assert h.item('g').size() == imgui.vec2(30, 120)
	h.click(right(h.item('a')), ui)
	assert p.a == 200
	h.click(left(h.item('b')), ui)
	assert p.b == -1000
	h.click(left(h.item('c')), ui)
	assert p.c == [-1.0, 0.5]
	// vertical sliders: the top is the maximum
	h.click(top(h.item('d')), ui)
	assert p.d == 1
	h.click(bottom(h.item('e')), ui)
	assert p.e == 0
	h.click(top(h.item('g')), ui)
	assert p.g == 5
	h.click(bottom(h.item('g')), ui)
	assert p.g == -5
	assert true in p.ok
}

// ---- number fields

struct Inputs {
mut:
	f2 [2]f32
	f3 [3]f32
	f4 [4]f32
	i2 [2]int
	i3 [3]int
	i4 [4]int
	d  f64
	ro [2]f32 = [f32(1), 2]!
	n  map[string]int
}

// type_into clicks the first field of `name` and replaces its text with `s`.
fn type_into(mut h testing.Harness, name string, s string, ui testing.UiFn) {
	h.click(left(h.item(name)), ui)
	h.press(imgui.chord(.mod_ctrl, .a), ui)
	h.type_text(s, ui)
	h.press(imgui.chord(.enter), ui)
}

fn test_input_n_and_double() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Inputs{}
	ui := fn [mut p] (mut h testing.Harness) {
		if imgui.input_float2('##f2', &p.f2) {
			p.n['f2']++
		}
		h.record('f2')
		if imgui.input_float3('##f3', &p.f3, format: '%.1f') {
			p.n['f3']++
		}
		h.record('f3')
		if imgui.input_float4('##f4', &p.f4) {
			p.n['f4']++
		}
		h.record('f4')
		if imgui.input_int2('##i2', &p.i2) {
			p.n['i2']++
		}
		h.record('i2')
		if imgui.input_int3('##i3', &p.i3) {
			p.n['i3']++
		}
		h.record('i3')
		if imgui.input_int4('##i4', &p.i4, flags: .chars_decimal) {
			p.n['i4']++
		}
		h.record('i4')
		if imgui.input_double('##d', &p.d, step: 0.25, step_fast: 10, format: '%.4f') {
			p.n['d']++
		}
		h.record('d')
		imgui.input_float2('##ro', &p.ro, flags: .read_only)
		h.record('ro')
	}
	h.frame(ui)
	assert h.overlaps() == []
	type_into(mut h, 'f2', '1.5', ui)
	assert p.f2 == [f32(1.5), 0]!
	type_into(mut h, 'f3', '-2.25', ui)
	assert p.f3[0] == -2.25 // the format rounds what is shown, not what is typed
	assert p.f3[1] == 0 && p.f3[2] == 0
	type_into(mut h, 'f4', '1e3', ui)
	assert p.f4 == [f32(1000), 0, 0, 0]!
	type_into(mut h, 'i2', '42', ui)
	assert p.i2 == [42, 0]!
	type_into(mut h, 'i3', '-7', ui)
	assert p.i3 == [-7, 0, 0]!
	type_into(mut h, 'i4', '123', ui)
	assert p.i4 == [123, 0, 0, 0]!
	for name in ['f2', 'f3', 'f4', 'i2', 'i3', 'i4'] {
		assert p.n[name] > 0, name
	}
	type_into(mut h, 'd', '3.125', ui)
	assert p.d == 3.125
	// the "+" button adds the step, with Ctrl the fast step
	d := h.item('d')
	plus := imgui.vec2(d.max.x - d.size().y / 2, d.center().y)
	h.click(plus, ui)
	assert p.d == 3.375
	h.key_down(.mod_ctrl)
	h.click(plus, ui)
	h.key_up(.mod_ctrl)
	h.frame(ui)
	assert p.d == 13.375
	assert p.n['d'] >= 3
	type_into(mut h, 'ro', '9', ui)
	assert p.ro == [f32(1), 2]!
}

struct ScalarInputs {
mut:
	a  i16 = 10
	b  u32
	c  []i64 = [i64(0), 0]
	d  f32
	ok []bool
}

fn test_input_scalar() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &ScalarInputs{}
	ui := fn [mut p] (mut h testing.Harness) {
		p.ok << imgui.input_scalar('##a', &p.a, step: i16(3), step_fast: i16(30))
		h.record('a')
		p.ok << imgui.input_scalar('##b', &p.b)
		h.record('b')
		p.ok << imgui.input_scalar_n('##c', mut p.c, format: '%lld')
		h.record('c')
		p.ok << imgui.input_scalar('##d', &p.d, step: f32(0.5), format: '%.2f')
		h.record('d')
		mut empty := []u8{}
		p.ok << imgui.input_scalar_n('##empty', mut empty, step: u8(1))
	}
	h.frame(ui)
	assert h.overlaps() == []
	a := h.item('a')
	minus := imgui.vec2(a.max.x - a.size().y * 1.5 - imgui.style().ItemInnerSpacing.x,
		a.center().y)
	plus := imgui.vec2(a.max.x - a.size().y / 2, a.center().y)
	h.click(plus, ui)
	assert p.a == 13
	h.click(minus, ui)
	h.click(minus, ui)
	assert p.a == 7
	h.key_down(.mod_ctrl)
	h.click(plus, ui)
	h.key_up(.mod_ctrl)
	h.frame(ui)
	assert p.a == 37
	// without a step there are no buttons: the field is the whole item
	b := h.item('b')
	assert b.size().x > a.size().x - 1
	type_into(mut h, 'b', '4000000000', ui)
	assert p.b == 4000000000
	type_into(mut h, 'c', '1099511627776', ui)
	assert p.c == [i64(1) << 40, 0]
	type_into(mut h, 'd', '0.75', ui)
	d := h.item('d')
	h.click(imgui.vec2(d.max.x - d.size().y / 2, d.center().y), ui)
	assert p.d == 1.25
	assert true in p.ok
}

// ---- flags, radio buttons, Value

struct Flags {
mut:
	i       int
	u       u32 = 0x8000_0000
	radio   int
	clicked map[string]int
}

fn test_checkbox_flags_and_radio_button_int() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	high := 1 << 40
	mut p := &Flags{
		i: high
	}
	ui := fn [mut p] (mut h testing.Harness) {
		if imgui.checkbox_flags('a', &p.i, 0b01) {
			p.clicked['a']++
		}
		h.record('a')
		if imgui.checkbox_flags('ab', &p.i, 0b11) {
			p.clicked['ab']++
		}
		h.record('ab')
		if imgui.checkbox_flags_u32('high', &p.u, 0x8000_0000) {
			p.clicked['high']++
		}
		h.record('high')
		if imgui.checkbox_flags_u32('low', &p.u, 0x1) {
			p.clicked['low']++
		}
		h.record('low')
		for i in 0 .. 3 {
			if imgui.radio_button_int('r${i}', &p.radio, i) {
				p.clicked['r']++
			}
			h.record('r${i}')
		}
	}
	h.frame(ui)
	assert h.overlaps() == []
	h.click_item('a', ui)
	assert p.i == high | 0b01
	h.click_item('ab', ui)
	assert p.i == high | 0b11
	h.click_item('a', ui)
	assert p.i == high | 0b10
	// partially set: a click sets all of the bits
	h.click_item('ab', ui)
	assert p.i == high | 0b11
	h.click_item('ab', ui)
	assert p.i == high
	assert p.clicked['a'] == 2 && p.clicked['ab'] == 3
	h.click_item('high', ui)
	assert p.u == 0
	h.click_item('low', ui)
	h.click_item('high', ui)
	assert p.u == 0x8000_0001
	assert p.clicked['high'] == 2 && p.clicked['low'] == 1
	h.click_item('r2', ui)
	assert p.radio == 2
	h.click_item('r1', ui)
	assert p.radio == 1
	h.click_item('r1', ui)
	assert p.radio == 1
	assert p.clicked['r'] == 3
}

fn test_value() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	h.frame(fn (mut h testing.Harness) {
		imgui.value_bool('b', true)
		h.record('true')
		imgui.value_bool('b', false)
		h.record('false')
		imgui.value_int('i', 7)
		h.record('int1')
		imgui.value_int('i', -1234567)
		h.record('int7')
		imgui.value_u32('u', 7)
		h.record('u1')
		imgui.value_u32('u', 1234567)
		h.record('u7')
		imgui.value_f32('f', 1.5)
		h.record('f3') // "f: 1.500"
		imgui.value_f32('f', 1.5, float_format: '%.0f')
		h.record('f0') // "f: 2"
		imgui.value_f32('%s %n', 1.5, float_format: '%.1f')
		h.record('f1') // the prefix is printed as is
	})
	w := fn [h] (name string) f32 {
		return h.item(name).size().x
	}
	assert w('false') > w('true')
	assert w('int7') > w('int1')
	assert w('u7') > w('u1')
	assert w('u1') == w('int1')
	assert w('f3') > w('f0')
	assert w('f1') > w('f0')
	assert h.overlaps() == []
}

// ---- plots

struct PlotProbe {
mut:
	calls []int
}

fn ramp(data voidptr, idx i32) f32 {
	mut p := unsafe { &PlotProbe(data) }
	p.calls << int(idx)
	return f32(idx) * 0.5
}

struct Plots {
mut:
	lines PlotProbe
	hist  PlotProbe
}

fn test_plots() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	mut p := &Plots{}
	values := [f32(0), 1, 4, 9, 16, 25, 36, 49]
	ui := fn [mut p, values] (mut h testing.Harness) {
		p.lines.calls.clear()
		p.hist.calls.clear()
		imgui.plot_lines('##lines', values, graph_size: imgui.vec2(200, 60))
		h.record('lines')
		imgui.plot_lines('##every2', values, stride: 8, overlay_text: '%s %n', values_offset: 1)
		h.record('every2')
		imgui.plot_histogram('##hist', values,
			scale_min:  0
			scale_max:  50
			graph_size: imgui.vec2(150,
				40)
		)
		h.record('hist')
		imgui.plot_histogram('##empty', []f32{})
		h.record('empty')
		// with an explicit scale, the getter is only called to draw, from values_offset
		imgui.plot_lines_getter('##getter', ramp, &p.lines, 10,
			values_offset: 3
			scale_min:     0
			scale_max:     5
			graph_size:    imgui.vec2(100, 30)
			overlay_text:  'ramp'
		)
		h.record('getter')
		// without one, it is also called to find the scale
		imgui.plot_histogram_getter('##hgetter', ramp, &p.hist, 6)
		h.record('hgetter')
	}
	h.frame(ui)
	assert h.item('lines').size() == imgui.vec2(200, 60)
	assert h.item('hist').size() == imgui.vec2(150, 40)
	assert h.item('getter').size() == imgui.vec2(100, 30)
	assert h.item('every2').size().y > 0
	assert h.item('empty').size().y > 0
	assert h.overlaps() == []
	assert p.lines.calls.len > 0
	assert p.lines.calls[0] == 3
	assert p.lines.calls.all(it >= 0 && it < 10)
	assert p.hist.calls.len >= 6 * 2
	assert p.hist.calls[..6] == [0, 1, 2, 3, 4, 5]
	assert p.hist.calls.all(it >= 0 && it < 6)
	// hovering a plot reads the hovered value once more, for a tooltip window
	idle := p.hist.calls.len
	h.mouse_move(h.item('hgetter').center())
	h.frame(ui)
	h.frame(ui)
	assert p.hist.calls.len > idle
	tooltip := C.igFindWindowByName(c'##Tooltip_00')
	assert tooltip != unsafe { nil }
	assert tooltip.Active
}
