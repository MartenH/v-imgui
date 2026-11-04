// Tests of the value widgets (group values): drags, sliders, vertical sliders, number
// fields with 2/3/4 components and of any number type, ranges, flag checkboxes, int
// radio buttons, Value() and the plots. Every widget is drawn in a headless frame (so
// Dear ImGui's asserts check its use) and driven with the mouse or keyboard.
module main

import os
import math
import imgui
import imgui.testing

// A copy of this test binary started with VIMGUI_TEST_PLOT_STRIDE=<n> only draws a plot
// with that stride, which must panic (see test_plot_stride_panics).
fn testsuite_begin() {
	stride := os.getenv('VIMGUI_TEST_PLOT_STRIDE')
	if stride != '' {
		values := [f32(1), 2, 3, 4]
		imgui.plot_lines('##bad', values, stride: int(stride.i64()))
		println('no panic')
		exit(0)
	}
}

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

// ---- the boxes of multi-component widgets

// item_w is the item width the tests of multi-component widgets push.
const item_w = f32(240)

// box returns the rectangle of box `i` of the `n` boxes of a multi-component widget
// recorded as `r` and drawn with the item width item_w: Dear ImGui splits the width
// minus the inner spacing between the boxes into n parts (PushMultiItemsWidths).
fn box(r testing.ItemRect, n int, i int) testing.ItemRect {
	sp := imgui.style().ItemInnerSpacing.x
	w := item_w - sp * f32(n - 1)
	x0 := r.min.x + f32(math.floor(w * f32(i) / f32(n))) + sp * f32(i)
	x1 := r.min.x + f32(math.floor(w * f32(i + 1) / f32(n))) + sp * f32(i)
	return testing.ItemRect{
		name: '${r.name}[${i}]'
		min:  imgui.vec2(x0, r.min.y)
		max:  imgui.vec2(x1, r.max.y)
	}
}

// drag_box drags box `i` of the `n` boxes of `name` from its center by `dx` pixels
// (after the double-click time, see drag_right).
fn drag_box(mut h testing.Harness, name string, n int, i int, dx f32, ui testing.UiFn) {
	h.run(20, ui)
	from := box(h.item(name), n, i).center()
	h.drag(from, from + imgui.vec2(dx, 0), ui)
}

type GetFn = fn () []f64

type EditFn = fn (mut h testing.Harness, b testing.ItemRect, i int)

type OkFn = fn (i int, old f64, new f64) bool

fn f64s[T](a []T) []f64 {
	return a.map(f64(it))
}

// each_box checks that each of the `n` boxes of the multi-component widget `name` edits
// its own component: the widget is item_w wide, and for every i, after `edit` acted on
// box i, component i (and only it) changed, to a value for which `ok` holds. A wrapper
// that passes Dear ImGui fewer components, or copies back fewer, fails.
fn each_box(mut h testing.Harness, name string, n int, get GetFn, edit EditFn, ok OkFn) {
	assert h.item(name).size().x == item_w, name
	for i in 0 .. n {
		old := get()
		assert old.len == n, name
		edit(mut h, box(h.item(name), n, i), i)
		new := get()
		for j in 0 .. n {
			if j == i {
				assert new[j] != old[j] && ok(i, old[j], new[j]), '${name}[${i}]: ${old[j]} -> ${new[j]}'
			} else {
				assert new[j] == old[j], '${name}[${j}] changed by box ${i}: ${old[j]} -> ${new[j]}'
			}
		}
	}
}

// drag_edit drags a box by `dx` pixels from its center (after the double-click time).
fn drag_edit(dx f32, ui testing.UiFn) EditFn {
	return fn [dx, ui] (mut h testing.Harness, b testing.ItemRect, i int) {
		h.run(20, ui)
		h.drag(b.center(), b.center() + imgui.vec2(dx, 0), ui)
	}
}

// click_edit clicks just inside the left or right edge of a box.
fn click_edit(at_right bool, ui testing.UiFn) EditFn {
	return fn [at_right, ui] (mut h testing.Harness, b testing.ItemRect, i int) {
		h.click(if at_right { right(b) } else { left(b) }, ui)
	}
}

// type_edit clicks a box, selects its text and types `text(i)` and Enter.
fn type_edit(text fn (i int) string, ui testing.UiFn) EditFn {
	return fn [text, ui] (mut h testing.Harness, b testing.ItemRect, i int) {
		h.click(b.center(), ui)
		h.press(imgui.chord(.mod_ctrl, .a), ui)
		h.type_text(text(i), ui)
		h.press(imgui.chord(.enter), ui)
	}
}

fn equals(x f64) OkFn {
	return fn [x] (i int, old f64, new f64) bool {
		return new == x
	}
}

// ---- rendered text

struct LogProbe {
mut:
	text string
}

// logged_frame runs one frame of `ui` with Dear ImGui's logging to a buffer on
// (LogToBuffer) and returns the text rendered in it: the values of drag boxes, labels,
// tooltips, ...
fn logged_frame(mut h testing.Harness, ui testing.UiFn) string {
	mut log := &LogProbe{}
	h.frame(fn [ui, mut log] (mut h testing.Harness) {
		C.igLogToBuffer(-1)
		ui(mut h)
		ctx := C.igGetCurrentContext()
		log.text = unsafe { cstring_to_vstring(C.ImGuiTextBuffer_c_str(&ctx.LogBuffer)) }
		C.igLogFinish()
	})
	return log.text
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
		imgui.push_item_width(item_w)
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
		imgui.pop_item_width()
	}
	h.frame(ui)
	assert h.overlaps() == []
	assert h.clipped() == []
	// each box changes its own component, speed 1
	each_box(mut h, 'f2', 2, fn [p] () []f64 {
		return f64s(p.f2[..])
	}, drag_edit(60, ui), fn (i int, old f64, new f64) bool {
		return new > old + 30 && new < old + 70
	})
	// speed 0.5 and a maximum of 30
	each_box(mut h, 'f3', 3, fn [p] () []f64 {
		return f64s(p.f3[..])
	}, drag_edit(300, ui), equals(30))
	// speed 2, rounded to the format's one decimal
	each_box(mut h, 'f4', 4, fn [p] () []f64 {
		return f64s(p.f4[..])
	}, drag_edit(40, ui), fn (i int, old f64, new f64) bool {
		return new > old + 30 && f32(new) == f32(math.round(new * 10)) / 10
	})
	for name in ['f2', 'f3', 'f4'] {
		assert p.changed[name] > 0, name
	}
	// the lower box cannot pass the upper value
	drag_right(mut h, 'range', 200, ui)
	assert p.lo == 20
	assert p.hi == 20
	assert p.changed['range'] > 0
	// the upper box is clamped to the maximum, and shown with format_max
	drag_box(mut h, 'range', 2, 1, 300, ui)
	assert p.lo == 20
	assert p.hi == 100
	text := logged_frame(mut h, ui)
	assert text.contains('{ lo 20.0 } { hi 100.0 }'), text
	// it cannot pass the lower value
	drag_box(mut h, 'range', 2, 1, -1000, ui)
	assert p.lo == 20
	assert p.hi == 20
	drag_box(mut h, 'range', 2, 1, 30, ui)
	assert p.lo == 20
	assert p.hi > 30 && p.hi < 70
}

struct DragInts {
mut:
	i       int = 5
	i2      [2]int
	i3      [3]int
	i4      [4]int
	lo      int = 5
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
		imgui.push_item_width(item_w)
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
		imgui.pop_item_width()
	}
	h.frame(ui)
	assert h.overlaps() == []
	drag_right(mut h, 'i', 200, ui)
	assert p.i == 10
	// the second box: the first value (outside the C int range) is left alone
	drag_box(mut h, 'i2', 2, 1, 30, ui)
	assert p.i2[0] == big
	assert p.i2[1] > 7 + 10
	each_box(mut h, 'i3', 3, fn [p] () []f64 {
		return f64s(p.i3[..])
	}, drag_edit(-60, ui), fn (i int, old f64, new f64) bool {
		return new < old - 10
	})
	// clamped when changed
	each_box(mut h, 'i4', 4, fn [p] () []f64 {
		return f64s(p.i4[..])
	}, drag_edit(-100, ui), equals(-3))
	assert p.changed['i'] > 0 && p.changed['i2'] > 0 && p.changed['i3'] > 0
	assert p.changed['i4'] > 0
	// the upper value is shown with format_max, the lower one with format
	mut text := logged_frame(mut h, ui)
	assert text.contains('{ 5 } { up to 100 }'), text
	// the upper box: clamped to the maximum when changed, never below the lower value
	drag_box(mut h, 'range', 2, 1, -20, ui)
	assert p.hi > 20 && p.hi < 50
	assert p.changed['range'] > 0
	drag_box(mut h, 'range', 2, 1, 300, ui)
	assert p.hi == 50
	drag_box(mut h, 'range', 2, 1, -300, ui)
	assert p.hi == 5
	drag_box(mut h, 'range', 2, 1, 20, ui)
	assert p.hi > 10 && p.hi <= 50
	assert p.lo == 5
	// the lower value is clamped to the minimum
	hi := p.hi
	drag_right(mut h, 'range', -100, ui)
	assert p.lo == 0
	assert p.hi == hi
	text = logged_frame(mut h, ui)
	assert text.contains('{ 0 } { up to ${hi} }'), text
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
		imgui.push_item_width(item_w)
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
		imgui.pop_item_width()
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
	// one box per element, each down to the minimum
	each_box(mut h, 'n', 3, fn [p] () []f64 {
		return f64s(p.n)
	}, drag_edit(-100, ui), equals(0))
	// and up to the maximum
	drag_box(mut h, 'n', 3, 2, 100, ui)
	assert p.n == [u16(0), 0, 25]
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
		imgui.push_item_width(item_w)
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
		imgui.pop_item_width()
	}
	h.frame(ui)
	assert h.overlaps() == []
	assert h.clipped() == []
	// the right edge of each slider sets its own component to the maximum
	each_box(mut h, 'f2', 2, fn [p] () []f64 {
		return f64s(p.f2[..])
	}, click_edit(true, ui), equals(10))
	each_box(mut h, 'f3', 3, fn [p] () []f64 {
		return f64s(p.f3[..])
	}, click_edit(true, ui), equals(10))
	each_box(mut h, 'f4', 4, fn [p] () []f64 {
		return f64s(p.f4[..])
	}, click_edit(true, ui), equals(10))
	each_box(mut h, 'i2', 2, fn [p] () []f64 {
		return f64s(p.i2[..])
	}, click_edit(true, ui), equals(10))
	each_box(mut h, 'i3', 3, fn [p] () []f64 {
		return f64s(p.i3[..])
	}, click_edit(true, ui), equals(10))
	each_box(mut h, 'i4', 4, fn [p] () []f64 {
		return f64s(p.i4[..])
	}, click_edit(true, ui), equals(10))
	// and the left edge to the minimum
	h.click(left(box(h.item('f2'), 2, 0)), ui)
	assert p.f2 == [f32(0), 10]!
	h.click(left(box(h.item('i4'), 4, 3)), ui)
	assert p.i4 == [10, 10, 10, 0]!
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
	c  []f64 = [0.5, 0.5, 0.5]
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
		imgui.push_item_width(item_w)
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
		imgui.pop_item_width()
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
	// one slider per element
	each_box(mut h, 'c', 3, fn [p] () []f64 {
		return p.c.clone()
	}, click_edit(false, ui), equals(-1))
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
		imgui.push_item_width(item_w)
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
		imgui.pop_item_width()
	}
	h.frame(ui)
	assert h.overlaps() == []
	// each field edits its own component; i + 1.25 for floats, (i + 1) * 10 + 7 for ints
	float_text := fn (i int) string {
		return '${i + 1}.25'
	}
	float_ok := fn (i int, old f64, new f64) bool {
		return new == f64(i) + 1.25
	}
	int_text := fn (i int) string {
		return '-${i + 1}7'
	}
	int_ok := fn (i int, old f64, new f64) bool {
		return new == -(f64(i + 1) * 10 + 7)
	}
	each_box(mut h, 'f2', 2, fn [p] () []f64 {
		return f64s(p.f2[..])
	}, type_edit(float_text, ui), float_ok)
	// the format rounds what is shown, not what is typed
	each_box(mut h, 'f3', 3, fn [p] () []f64 {
		return f64s(p.f3[..])
	}, type_edit(float_text, ui), float_ok)
	each_box(mut h, 'f4', 4, fn [p] () []f64 {
		return f64s(p.f4[..])
	}, type_edit(float_text, ui), float_ok)
	each_box(mut h, 'i2', 2, fn [p] () []f64 {
		return f64s(p.i2[..])
	}, type_edit(int_text, ui), int_ok)
	each_box(mut h, 'i3', 3, fn [p] () []f64 {
		return f64s(p.i3[..])
	}, type_edit(int_text, ui), int_ok)
	// .chars_decimal allows the minus sign
	each_box(mut h, 'i4', 4, fn [p] () []f64 {
		return f64s(p.i4[..])
	}, type_edit(int_text, ui), int_ok)
	assert p.i4 == [-17, -27, -37, -47]!
	type_into(mut h, 'f4', '1e3', ui)
	assert p.f4 == [f32(1000), 2.25, 3.25, 4.25]!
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
	c  []i64 = [i64(0), 0, 0]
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
		imgui.push_item_width(item_w)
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
		imgui.pop_item_width()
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
	// one field per element, 64-bit
	each_box(mut h, 'c', 3, fn [p] () []f64 {
		return f64s(p.c)
	}, type_edit(fn (i int) string {
		return '${(i64(1) << 40) + i}'
	}, ui), fn (i int, old f64, new f64) bool {
		return new == f64((i64(1) << 40) + i)
	})
	assert p.c == [i64(1) << 40, (i64(1) << 40) + 1, (i64(1) << 40) + 2]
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
		imgui.value_f32('f', 1.5, format: '%.0f')
		h.record('f0') // "f: 2"
		imgui.value_f32('%s %n', 1.5, format: '%.1f')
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
	neg   PlotProbe
	wide  PlotProbe
	high  PlotProbe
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
		p.neg.calls.clear()
		p.wide.calls.clear()
		p.high.calls.clear()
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
		// the offset is taken modulo the count: the getter never sees an index outside
		// 0 .. count-1, whatever the offset
		imgui.plot_lines_getter('##neg', ramp, &p.neg, 4,
			values_offset: -3
			scale_min:     0
			scale_max:     2
		)
		imgui.plot_histogram_getter('##wide', ramp, &p.wide, 4,
			values_offset: (1 << 32) - 2
			scale_min:     0
			scale_max:     2
		)
		imgui.plot_lines_getter('##high', ramp, &p.high, 4,
			values_offset: max_i32 - 1
			scale_min:     0
			scale_max:     2
		)
		imgui.plot_lines_getter('##none', ramp, &p.high, 0, values_offset: -5)
		imgui.plot_histogram_getter('##below', ramp, &p.high, -2, values_offset: 7)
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
	// -3 is 1 (mod 4), 2^32 - 2 is 2, and 2^31 - 2 is 2
	assert p.neg.calls.len > 0 && p.neg.calls[0] == 1, '${p.neg.calls}'
	assert p.neg.calls.all(it >= 0 && it < 4), '${p.neg.calls}'
	assert p.wide.calls.len > 0 && p.wide.calls[0] == 2, '${p.wide.calls}'
	assert p.wide.calls.all(it >= 0 && it < 4), '${p.wide.calls}'
	assert p.high.calls.len > 0 && p.high.calls[0] == 2, '${p.high.calls}'
	assert p.high.calls.all(it >= 0 && it < 4), '${p.high.calls}'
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

// tooltip_values hovers the plot `name`, which shows `items` items (bars, or line
// segments), at the middle of each item and returns the "index: value" pairs of the
// tooltips Dear ImGui shows: the values the plot draws at each position.
fn tooltip_values(mut h testing.Harness, name string, items int, ui testing.UiFn) map[int]f64 {
	r := h.item(name)
	pad := imgui.style().FramePadding
	x0 := r.min.x + pad.x
	w := r.size().x - 2 * pad.x
	mut out := map[int]f64{}
	for k in 0 .. items {
		h.mouse_move(imgui.vec2(x0 + w * (f32(k) + 0.5) / f32(items), r.center().y))
		h.frame(ui)
		words := logged_frame(mut h, ui).fields()
		for i, word in words {
			if i + 1 < words.len && word.len > 1 && word.ends_with(':')
				&& word[..word.len - 1].bytes().all(it.is_digit()) {
				out[word[..word.len - 1].int()] = words[i + 1].f64()
			}
		}
	}
	h.mouse_move(imgui.vec2(-100, -100))
	h.frame(ui)
	return out
}

// sample returns what a plot of `values` with `step` values per point and `offset`
// draws at each of its `n` positions.
fn sample(values []f32, step int, offset int, n int) map[int]f64 {
	mut out := map[int]f64{}
	for i in 0 .. n {
		out[i] = values[((i + offset) % n) * step]
	}
	return out
}

struct PlotTops {
mut:
	hist_top  f32
	lines_top f32
}

// top_of returns the smallest y of the vertices of colour `col` that the window's draw
// list got since it had `from` vertices: the top of what a plot drew in that colour.
fn top_of(from int, col u32) f32 {
	dl := C.igGetWindowDrawList()
	mut top := f32(1e9)
	for i in from .. dl.VtxBuffer.Size {
		v := unsafe { dl.VtxBuffer.Data[i] }
		if v.col == col && v.pos.y < top {
			top = v.pos.y
		}
	}
	return top
}

fn test_plot_values() {
	mut h := testing.Harness.new()
	defer {
		h.free()
	}
	values := [f32(0), 1, 4, 9, 16, 25, 36, 49]
	mut p := &PlotTops{}
	ui := fn [values, mut p] (mut h testing.Harness) {
		size := imgui.vec2(240, 40)
		imgui.plot_histogram('##stride', values, stride: 8, values_offset: 1, graph_size: size)
		h.record('stride')
		imgui.plot_lines('##lstride', values, stride: 8, values_offset: 1, graph_size: size)
		h.record('lstride')
		imgui.plot_histogram('##odd', values[..7], stride: 8, graph_size: size)
		h.record('odd')
		imgui.plot_histogram('##neg', values, values_offset: -3, graph_size: size)
		h.record('neg')
		imgui.plot_lines('##wide', values, values_offset: (1 << 32) - 2, graph_size: size)
		h.record('wide')
		imgui.plot_histogram('##every3', values,
			stride:        12
			values_offset: max_i32
			graph_size:    size
		)
		h.record('every3')
		// the scale: the largest value, 49, is drawn 49 / 100 or 49 / 64 of the way up
		dl := C.igGetWindowDrawList()
		mut from := dl.VtxBuffer.Size
		imgui.plot_histogram('##scale', values, scale_min: 0, scale_max: 100, graph_size: size)
		h.record('scale')
		p.hist_top = top_of(from, imgui.color_u32(.plot_histogram, 1))
		from = dl.VtxBuffer.Size
		imgui.plot_lines('##lscale', values, scale_min: 0, scale_max: 64, graph_size: size)
		h.record('lscale')
		p.lines_top = top_of(from, imgui.color_u32(.plot_lines, 1))
	}
	h.frame(ui)
	assert h.overlaps() == []
	// stride 8: every second value, 4 of them; offset 1: starting at the second of them
	assert tooltip_values(mut h, 'stride', 4, ui) == sample(values, 2, 1, 4)
	assert tooltip_values(mut h, 'lstride', 3, ui) == sample(values, 2, 1, 4)
	// 7 values with stride 8: 4 of them, the last one is values[6]
	assert tooltip_values(mut h, 'odd', 4, ui) == sample(values, 2, 0, 4)
	// offsets are taken modulo the count: -3 is 5, 2^32 - 2 is 6; with stride 12 there
	// are 3 values, and 2^31 - 1 is 1 (mod 3)
	assert tooltip_values(mut h, 'neg', 8, ui) == sample(values, 1, 5, 8)
	assert tooltip_values(mut h, 'wide', 7, ui) == sample(values, 1, 6, 8)
	assert tooltip_values(mut h, 'every3', 3, ui) == sample(values, 3, 1, 3)
	h.frame(ui)
	pad := imgui.style().FramePadding
	inner := fn [pad] (r testing.ItemRect, t f32) f32 {
		return r.min.y + pad.y + (r.size().y - 2 * pad.y) * t
	}
	assert math.abs(p.hist_top - inner(h.item('scale'), 1 - f32(49) / 100)) < 1
	assert math.abs(p.lines_top - inner(h.item('lscale'), 1 - f32(49) / 64)) < 3
}

// test_plot_stride_panics runs a copy of this test binary that draws a plot with a
// stride which is not a positive multiple of 4 that fits a C int (see testsuite_begin).
fn test_plot_stride_panics() {
	for stride in ['0', '6', '-4', '${i64(1) << 32}'] {
		os.setenv('VIMGUI_TEST_PLOT_STRIDE', stride, true)
		res := os.exec([os.executable()])
		os.unsetenv('VIMGUI_TEST_PLOT_STRIDE')
		assert res.exit_code != 0, 'stride ${stride}: ${res.output}'
		assert res.output.contains('plot stride must be a positive multiple of 4, not ${stride}'), res.output
	}
}
