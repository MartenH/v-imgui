// Host test of the drawing group: OpenGL textures made from pixels and image files,
// drawn with image() and add_image(), and draw callbacks called by the OpenGL 3
// renderer. Skipped without a display (no DISPLAY / WAYLAND_DISPLAY, or GLFW cannot
// connect to it) or with VIMGUI_SKIP_HOST_TEST=1; with a display, any failure fails.
module main

import imgui
import os
import stbi

fn C.glIsTexture(texture u32) u8
fn C.glBindTexture(target u32, texture u32)
fn C.glGetTexImage(target u32, level i32, format u32, typ u32, pixels voidptr)
fn C.glGetTexParameteriv(target u32, pname u32, params &i32)

const gl_texture_2d = u32(0x0DE1)
const gl_rgba = u32(0x1908)
const gl_unsigned_byte = u32(0x1401)
const gl_texture_mag_filter = u32(0x2800)
const gl_texture_min_filter = u32(0x2801)
const gl_nearest = i32(0x2600)
const gl_linear = i32(0x2601)

// read_texture reads the RGBA pixels of OpenGL texture `t` back.
fn read_texture(t imgui.Texture) []u8 {
	mut out := []u8{len: t.width * t.height * 4}
	C.glBindTexture(gl_texture_2d, t.id)
	C.glGetTexImage(gl_texture_2d, 0, gl_rgba, gl_unsigned_byte, out.data)
	C.glBindTexture(gl_texture_2d, 0)
	return out
}

// tex_filters returns the minification and magnification filters of texture `t`.
fn tex_filters(t imgui.Texture) (i32, i32) {
	mut min := i32(0)
	mut mag := i32(0)
	C.glBindTexture(gl_texture_2d, t.id)
	C.glGetTexParameteriv(gl_texture_2d, gl_texture_min_filter, &min)
	C.glGetTexParameteriv(gl_texture_2d, gl_texture_mag_filter, &mag)
	C.glBindTexture(gl_texture_2d, 0)
	return min, mag
}

struct RenderLog {
mut:
	calls  int
	frames int
	errors []string
}

fn on_render(_ &C.ImDrawList, cmd &C.ImDrawCmd) {
	mut log := unsafe { &RenderLog(cmd.UserCallbackData) }
	log.calls++
}

fn test_host_textures_and_draw_callbacks() {
	if os.getenv('VIMGUI_SKIP_HOST_TEST') == '1' || !imgui.display_available() {
		eprintln('no display or VIMGUI_SKIP_HOST_TEST=1; skipping the host texture test')
		return
	}
	mut app := imgui.App.new(
		title:      'v-imgui textures'
		width:      320
		height:     240
		hidden:     true
		max_frames: 3
	) or {
		if err is imgui.NoDisplayError {
			eprintln('${err.msg()}; skipping the host texture test')
			return
		}
		assert false, 'a display is available but the host failed: ${err.msg()}'
		return
	}
	// 2x2 RGBA: red, green / blue, white
	px := [u8(255), 0, 0, 255, 0, 255, 0, 255, 0, 0, 255, 255, 255, 255, 255, 255]
	mut tex := app.create_texture(px, 2, 2)!
	assert tex.id != 0 && tex.width == 2 && tex.height == 2
	assert C.glIsTexture(tex.id) != 0
	assert read_texture(tex) == px
	// a wrong pixel count or size is an error, not a crash
	if _ := app.create_texture(px[..15], 2, 2) {
		assert false, 'accepted 15 bytes for a 2x2 texture'
	}
	if _ := app.create_texture([]u8{}, 0, 0) {
		assert false, 'accepted a 0x0 texture'
	}
	px2 := []u8{len: 16, init: u8(index * 10)}
	app.update_texture(tex, px2)!
	assert read_texture(tex) == px2
	if _ := app.update_texture(tex, px2[..8]) {
		assert false, 'accepted 8 bytes for a 2x2 update'
	}
	mut nearest := app.create_texture(px, 2, 2, filter: .nearest)!
	assert nearest.id != tex.id
	// the filter: linear by default, nearest when asked for
	min_l, mag_l := tex_filters(tex)
	assert min_l == gl_linear && mag_l == gl_linear
	min_n, mag_n := tex_filters(nearest)
	assert min_n == gl_nearest && mag_n == gl_nearest

	// image files through stbi: a 3x2 PNG
	dir := os.join_path(os.vtmp_dir(), 'vimgui_drawing_host_test_${os.getpid()}')
	os.mkdir_all(dir)!
	defer {
		os.rmdir_all(dir) or {}
	}
	png := os.join_path(dir, 'img.png')
	img_px := []u8{len: 3 * 2 * 4, init: u8(index * 7)}
	stbi.stbi_write_png(png, 3, 2, 4, img_px.data, 3 * 4)!
	mut loaded := app.load_texture(png)!
	assert loaded.width == 3 && loaded.height == 2
	assert read_texture(loaded) == img_px
	mut from_mem := app.load_texture_from_memory(os.read_bytes(png)!)!
	assert from_mem.width == 3 && read_texture(from_mem) == img_px
	if _ := app.load_texture(os.join_path(dir, 'missing.png')) {
		assert false, 'loaded a missing file'
	}
	if _ := app.load_texture_from_memory([]u8{}) {
		assert false, 'loaded no data'
	}
	if _ := app.load_texture_from_memory([u8(1), 2, 3, 4]) {
		assert false, 'loaded garbage'
	}

	// draw them with a custom loop (so the textures can be freed while the OpenGL
	// context lives); the OpenGL 3 renderer calls the draw callback once per frame
	mut log := &RenderLog{}
	textures := [tex, nearest, loaded, from_mem]
	for app.begin_frame() {
		log.frames++
		// a window with an explicit size is drawn from its first frame (an auto-sized
		// one is hidden in it)
		imgui.set_next_window_pos(imgui.vec2(0, 0), .always, imgui.vec2(0, 0))
		imgui.set_next_window_size(imgui.vec2(300, 220), .always)
		if imgui.begin('textures') {
			for t in textures {
				imgui.image(t.ref(), t.size() + imgui.vec2(30, 30))
				imgui.same_line()
			}
			imgui.new_line()
			dl := imgui.window_draw_list()
			p := imgui.cursor_screen_pos()
			dl.add_image(tex.ref(), p, p + imgui.vec2(40, 40))
			dl.add_callback(on_render, userdata: voidptr(log))
			dl.add_callback(unsafe { imgui.DrawCallback(imgui.platform_io().DrawCallback_ResetRenderState) })
		}
		imgui.end()
		app.end_frame()
		mut drawn := map[u64]bool{}
		for l in imgui.draw_data().draw_lists() {
			for cmd in l.commands() {
				if cmd.UserCallback == unsafe { nil } {
					drawn[cmd.tex_id()] = true
				}
			}
		}
		for t in textures {
			if u64(t.id) !in drawn {
				log.errors << 'frame ${log.frames}: no command draws texture ${t.id}'
			}
		}
	}
	assert log.frames == 3
	assert log.calls == 3
	assert log.errors == []
	// destroy_texture deletes the texture and zeroes the variable
	tex_id := tex.id
	app.destroy_texture(mut tex)
	assert C.glIsTexture(tex_id) == 0
	assert tex == imgui.Texture{}
	ids := [nearest.id, loaded.id, from_mem.id]
	app.destroy_texture(mut nearest)
	app.destroy_texture(mut loaded)
	app.destroy_texture(mut from_mem)
	for id in ids {
		assert C.glIsTexture(id) == 0
	}
	assert nearest.id == 0 && loaded.id == 0 && from_mem.id == 0
	// OpenGL reuses texture names: destroying the (zeroed) variable again must not
	// delete a texture created since, even one that got the same name
	mut fresh := app.create_texture(px, 2, 2)!
	app.destroy_texture(mut tex)
	assert C.glIsTexture(fresh.id) != 0
	assert read_texture(fresh) == px
	mut zero := imgui.Texture{}
	app.destroy_texture(mut zero)
	assert C.glIsTexture(fresh.id) != 0
	fresh_id := fresh.id
	app.destroy_texture(mut fresh)
	assert C.glIsTexture(fresh_id) == 0
	app.shutdown()
	// after shutdown there is no OpenGL context: an error, not a crash
	if _ := app.create_texture(px, 2, 2) {
		assert false, 'created a texture after shutdown'
	}
	mut stale := imgui.Texture{
		id:     fresh_id
		width:  2
		height: 2
	}
	app.destroy_texture(mut stale)
}
