// demo: the widgets an issue tracker needs - tabs, a sortable table, text input,
// wrapped text, popups, a menu bar, keyboard shortcuts - plus a worker thread that
// wakes the UI, and Dear ImGui's own demo window.
//
//   v run examples/demo            (VIMGUI_MAX_FRAMES=N exits after N frames)
module main

import imgui
import time

struct Issue {
	number int
	title  string
	state  string
	body   string
}

struct Demo {
mut:
	issues    []Issue
	selected  int = -1
	filter    imgui.TextBuffer
	comment   imgui.TextBuffer
	comments  []string
	show_demo bool = true
	dark      bool = true
	ticks     int
	results   chan int
	status    string = 'ready'
}

const lorem = 'Dear ImGui wraps long text at the window edge. Resize the window to see this ' +
	'paragraph reflow. Percent signs such as 100% or %s %n are shown as typed: v-imgui never ' +
	'passes V strings as format strings.'

fn (mut d Demo) menu_bar(mut app imgui.App) {
	if imgui.begin_menu_bar() {
		if imgui.begin_menu('File', true) {
			if imgui.menu_item('Refresh', shortcut: 'F5') {
				d.status = 'refreshed'
			}
			imgui.separator()
			if imgui.menu_item('Quit', shortcut: 'Ctrl+Q') {
				app.close()
			}
			imgui.end_menu()
		}
		if imgui.begin_menu('View', true) {
			imgui.menu_item_toggle('Dear ImGui demo', &d.show_demo)
			if imgui.menu_item_toggle('Dark theme', &d.dark) {
				imgui.set_theme(if d.dark { imgui.Theme.dark } else { imgui.Theme.light })
			}
			imgui.end_menu()
		}
		imgui.end_menu_bar()
	}
}

fn (mut d Demo) issue_table() {
	imgui.set_next_item_width(-1)
	imgui.input_text('##filter', mut d.filter, hint: 'Filter issues')
	filter := d.filter.str().to_lower()
	flags := imgui.TableFlags.borders_inner_h | .row_bg | .sortable | .scroll_y | .resizable
	if imgui.begin_table('issues', 3, flags: flags, outer_size: imgui.vec2(0, 220)) {
		imgui.table_setup_scroll_freeze(0, 1)
		imgui.table_setup_column('#', flags: .width_fixed, user_id: 0)
		imgui.table_setup_column('Title', flags: .width_stretch, user_id: 1)
		imgui.table_setup_column('State', flags: .width_fixed, user_id: 2)
		imgui.table_headers_row()
		if specs := imgui.table_sort_specs() {
			s := specs[0]
			match s.user_id {
				0 {
					d.issues.sort_with_compare(fn (a &Issue, b &Issue) int {
						return a.number - b.number
					})
				}
				1 { d.issues.sort(a.title < b.title) }
				else { d.issues.sort(a.state < b.state) }
			}
			if !s.ascending {
				d.issues.reverse_in_place()
			}
		}
		for i, issue in d.issues {
			if filter != '' && !issue.title.to_lower().contains(filter) {
				continue
			}
			imgui.table_next_row()
			imgui.table_next_column()
			if imgui.selectable('#${issue.number}', d.selected == i, flags: .span_all_columns) {
				d.selected = i
			}
			if imgui.begin_popup_context_item('') {
				if imgui.menu_item('Copy title') {
					imgui.set_clipboard_text(issue.title)
				}
				imgui.end_popup()
			}
			imgui.table_next_column()
			imgui.text(issue.title)
			imgui.table_next_column()
			col := if issue.state == 'open' {
				imgui.hex(0x3fb950, false)
			} else {
				imgui.hex(0xa371f7, false)
			}
			imgui.text_colored(col, issue.state)
		}
		imgui.end_table()
	}
}

fn (mut d Demo) detail() {
	if d.selected < 0 || d.selected >= d.issues.len {
		imgui.text_disabled('Select an issue')
		return
	}
	issue := d.issues[d.selected]
	imgui.separator_text('#${issue.number} ${issue.title}')
	imgui.text_wrapped(issue.body)
	imgui.spacing()
	for c in d.comments {
		imgui.bullet_text(c)
	}
	imgui.input_text_multiline('##comment', mut d.comment, size: imgui.vec2(-1, 80))
	if imgui.button('Comment') || imgui.shortcut(imgui.chord(.mod_ctrl, .enter)) {
		if d.comment.len() > 0 {
			d.comments << d.comment.str()
			d.comment.clear()
		}
	}
	imgui.set_item_tooltip('Ctrl+Enter')
	imgui.same_line()
	if imgui.button('Close issue...') {
		imgui.open_popup('Close?')
	}
	if imgui.begin_popup_modal('Close?', flags: .always_auto_resize) {
		imgui.text('Close #${issue.number}?')
		if imgui.button('Close', size: imgui.vec2(100, 0)) {
			d.issues[d.selected] = Issue{
				...issue
				state: 'closed'
			}
			imgui.close_current_popup()
		}
		imgui.same_line()
		if imgui.button('Cancel', size: imgui.vec2(100, 0)) {
			imgui.close_current_popup()
		}
		imgui.end_popup()
	}
}

fn (mut d Demo) frame(mut app imgui.App) {
	// Results from the worker thread arrive here; wake() made the loop draw this frame.
	for {
		select {
			n := <-d.results {
				d.ticks = n
			}
			else {
				break
			}
		}
	}
	if imgui.shortcut(imgui.chord(.mod_ctrl, .q), flags: .route_global) {
		app.close()
	}
	imgui.set_next_window_fullscreen()
	if imgui.begin('##main', flags: imgui.fullscreen_window_flags | .menu_bar) {
		d.menu_bar(mut app)
		if imgui.begin_tab_bar('tabs') {
			if imgui.begin_tab_item('Issues') {
				d.issue_table()
				d.detail()
				imgui.end_tab_item()
			}
			if imgui.begin_tab_item('About') {
				imgui.text_wrapped(lorem)
				imgui.push_font(app.mono_font, 0)
				imgui.text('monospace: fn main() { println("hi") }')
				imgui.pop_font()
				imgui.text('Dear ImGui ${imgui.version()}, scale ${app.scale}')
				imgui.end_tab_item()
			}
			imgui.end_tab_bar()
		}
		imgui.separator()
		imgui.text_disabled('${d.status} | worker ticks: ${d.ticks} | frames: ${app.frames}')
	}
	imgui.end()
	if d.show_demo {
		imgui.show_demo_window(&d.show_demo)
	}
}

fn worker(results chan int) {
	for i in 1 .. 1_000_000 {
		time.sleep(time.second)
		results <- i or { return }
		imgui.wake()
	}
}

fn main() {
	mut app := imgui.App.new(title: 'v-imgui demo', width: 1100, height: 760) or {
		eprintln('demo: ${err.msg()}')
		exit(1)
	}
	mut d := &Demo{
		filter:  imgui.TextBuffer.new('')
		comment: imgui.TextBuffer.new('')
		results: chan int{cap: 16}
	}
	for n in 1 .. 41 {
		d.issues << Issue{
			number: n
			title:  'Issue number ${n}: ' + ['crash on start', 'wrong colour', 'slow list',
				'typo in docs'][n % 4]
			state:  if n % 3 == 0 { 'closed' } else { 'open' }
			body:   lorem
		}
	}
	spawn worker(d.results)
	app.run(fn [mut d] (mut app imgui.App) {
		d.frame(mut app)
	})
	d.results.close()
	println('demo: rendered ${app.frames} frames')
}
