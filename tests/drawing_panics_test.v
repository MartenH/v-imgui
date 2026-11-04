// The argument checks of the drawing group that panic. V cannot recover from a panic, so
// each case runs in a copy of this test binary (VIMGUI_DRAWING_PANIC_CASE).
module main

import os
import imgui
import imgui.testing

const panic_case_env = 'VIMGUI_DRAWING_PANIC_CASE'

fn testsuite_begin() {
	case := os.getenv(panic_case_env)
	if case == '' {
		return
	}
	if case == 'nil_shared_data' {
		imgui.DrawList.new(unsafe { nil })
	} else {
		mut h := testing.Harness.new()
		h.frame(fn [case] (mut h testing.Harness) {
			prim_case(case)
		})
	}
	println('no panic')
	exit(0)
}

// prim_case misuses the prim_* methods of the window's draw list as `case` says.
fn prim_case(case string) {
	dl := imgui.window_draw_list()
	uv := imgui.font_tex_uv_white_pixel()
	p := imgui.vec2(10, 10)
	match case {
		'vtx_unreserved' {
			// the probe of the review: no reservation, many vertices
			for _ in 0 .. 200000 {
				dl.prim_write_vtx(p, uv, 0xffffffff)
			}
		}
		'idx_past_reserve' {
			dl.prim_reserve(3, 3)
			for _ in 0 .. 3 {
				dl.prim_write_vtx(p, uv, 0xffffffff)
			}
			base := u16(dl._VtxCurrentIdx - 3)
			for i in 0 .. 4 {
				dl.prim_write_idx(base + u16(i % 3))
			}
		}
		'idx_no_vertex' {
			dl.prim_reserve(1, 1)
			dl.prim_write_idx(u16(60000))
		}
		'rect_short' {
			dl.prim_reserve(6, 3)
			dl.prim_rect(p, p + imgui.vec2(5, 5), 0xffffffff)
		}
		'rect_uv_short' {
			dl.prim_reserve(5, 4)
			dl.prim_rect_uv(p, p + imgui.vec2(5, 5), uv, uv, 0xffffffff)
		}
		'quad_uv_short' {
			dl.prim_reserve(6, 4)
			dl.prim_vtx(p, uv, 0xffffffff)
			dl.prim_quad_uv(p, p, p, p, uv, uv, uv, uv, 0xffffffff)
		}
		'vtx_short' {
			dl.prim_reserve(1, 1)
			dl.prim_vtx(p, uv, 0xffffffff)
			dl.prim_vtx(p, uv, 0xffffffff)
		}
		'reserve_negative' {
			dl.prim_reserve(-1, 4)
		}
		'unreserve_negative' {
			dl.prim_reserve(6, 4)
			dl.prim_unreserve(0, -4)
		}
		'unreserve_too_many' {
			dl.prim_reserve(6, 4)
			dl.prim_write_vtx(p, uv, 0xffffffff)
			// 3 vertices are left, not 4
			dl.prim_unreserve(6, 4)
		}
		'ok' {
			// what the checks allow: exactly the reservation, and unreserving the rest
			dl.prim_reserve(9, 7)
			dl.prim_rect(p, p + imgui.vec2(5, 5), 0xffffffff)
			dl.prim_vtx(p, uv, 0xffffffff)
			dl.prim_write_vtx(p, uv, 0xffffffff)
			dl.prim_write_idx(u16(dl._VtxCurrentIdx - 1))
			dl.prim_unreserve(1, 1)
		}
		else {
			panic('unknown case ${case}')
		}
	}
}

fn run_case(case string) os.Result {
	os.setenv(panic_case_env, case, true)
	res := os.exec([os.executable()])
	os.unsetenv(panic_case_env)
	return res
}

fn panics(case string, msg string) {
	res := run_case(case)
	assert res.exit_code != 0, '${case}: ${res.output}'
	assert !res.output.contains('no panic'), '${case}: ${res.output}'
	assert res.output.contains(msg), '${case}: ${res.output}'
}

// test_draw_list_new_panics_without_shared_data: every drawing method reads the shared
// data, so DrawList.new refuses nil instead of handing Dear ImGui a list that crashes.
fn test_draw_list_new_panics_without_shared_data() {
	panics('nil_shared_data', 'imgui.DrawList.new: shared_data is nil')
}

// test_prim_methods_stay_in_the_reservation: Dear ImGui writes through the reserved
// pointers without bounds checks, so the prim_* methods check the space left.
fn test_prim_methods_stay_in_the_reservation() {
	res := run_case('ok')
	assert res.exit_code == 0 && res.output.contains('no panic'), res.output
	panics('vtx_unreserved', 'imgui.DrawList.prim_write_vtx: needs 0 indices and 1 vertices of the reservation, but only 0 and 0 are reserved')
	panics('idx_past_reserve', 'imgui.DrawList.prim_write_idx: needs 1 indices and 0 vertices of the reservation, but only 0 and 0 are reserved')
	panics('idx_no_vertex', 'imgui.DrawList.prim_write_idx: index 60000 refers to no vertex')
	panics('rect_short', 'imgui.DrawList.prim_rect: needs 6 indices and 4 vertices of the reservation, but only 6 and 3 are reserved')
	panics('rect_uv_short', 'imgui.DrawList.prim_rect_uv: needs 6 indices and 4 vertices of the reservation, but only 5 and 4 are reserved')
	panics('quad_uv_short', 'imgui.DrawList.prim_quad_uv: needs 6 indices and 4 vertices of the reservation, but only 5 and 3 are reserved')
	panics('vtx_short', 'imgui.DrawList.prim_vtx: needs 1 indices and 1 vertices of the reservation, but only 0 and 0 are reserved')
	panics('reserve_negative', 'imgui.DrawList.prim_reserve: bad counts -1 indices, 4 vertices')
	panics('unreserve_negative', 'imgui.DrawList.prim_unreserve: bad counts 0 indices, -4 vertices')
	panics('unreserve_too_many', 'imgui.DrawList.prim_unreserve: needs 6 indices and 4 vertices of the reservation, but only 6 and 3 are reserved')
}
