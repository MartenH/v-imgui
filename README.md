# v-imgui

[Dear ImGui](https://github.com/ocornut/imgui) (docking branch) for V, with a
GLFW + OpenGL 3 window host.

- **The whole API, generated.** `tools/gen` reads [cimgui](https://github.com/cimgui/cimgui)'s
  JSON description of a pinned Dear ImGui and writes V declarations of the real C API:
  every function (`fn C.igButton`), struct (`C.ImGuiIO`) and enum. V uses the C
  compiler's layout of every struct, and gcc checks every declaration against `cimgui.h`.
  Upgrading Dear ImGui means regenerating, not editing a hand-written copy.
- **An idiomatic layer** on top: V strings, `Vec2`/`Vec4`, option structs with Dear
  ImGui's defaults, `&bool` out-parameters and growable text buffers. It covers what an
  issue/PR client needs and grows with what its users need.
- **A host:** a GLFW + OpenGL 3 window, FreeType fonts scaled for the monitor, and an
  event-driven frame loop that sleeps while idle, with a thread-safe `wake()`.

Status: usable for windows built from the common widgets. Linux only, WSLg included.
ImPlot is not included yet (see [Next steps](#next-steps)).

## Install

Requirements: Linux, V (tested with V 0.5.2 `92cf0f5`), gcc/g++, git, make,
pkg-config, and the development packages of GLFW 3, FreeType and OpenGL.
`fc-match` (fontconfig) is used to find fonts when it is installed.

```sh
sudo apt install build-essential git pkg-config libglfw3-dev libfreetype-dev libgl-dev fontconfig
```

The module is named `imgui`. Clone it as `imgui` into a module path, then build the
native library there:

```sh
git clone https://github.com/MartenH/v-imgui ~/.vmodules/imgui
make -C ~/.vmodules/imgui
```

You can also keep the checkout elsewhere and link it: `ln -s ~/src/v-imgui ~/.vmodules/imgui`.

## Building

```sh
make            # fetch the pinned cimgui + Dear ImGui into build/cimgui, build build/libvimgui.a
make gen        # regenerate the raw binding from cimgui's JSON (no diff unless cimgui changed)
make test       # strict binding check, layout check, headless frame tests, host smoke test
make examples   # build/hello and build/demo
```

- `make` runs `scripts/fetch_cimgui.sh`, which checks out cimgui at the pinned commit
  with its Dear ImGui submodule. To fetch from a local clone instead of GitHub, set
  `CIMGUI_SRC=/path/to/cimgui`.
- Everything is compiled with the same flags. The Dear ImGui configuration lives only in
  `c/vimgui_config.h`: `IMGUI_DISABLE_OBSOLETE_FUNCTIONS`, FreeType and stb_truetype,
  and C linkage for the backends. Dear ImGui aborts with "Mismatched struct layout"
  when translation units disagree about it, so the V side includes the same header.
- The library holds Dear ImGui (core, tables, widgets, demo), the FreeType font loader,
  cimgui, and the GLFW, OpenGL 3 and null backends. The V module links it with
  `-lglfw -lGL -lfreetype -lstdc++ -lm`.
- `make test` and `make examples` run V with `VMODULES=build/vmodules`. That directory
  only holds this checkout, so they use it even when another copy is installed.
- Build V programs with gcc (`-cc gcc`). With this V, set `V_MACOS_V3_NO_FALLBACK=1`
  (the Makefile does). V then reports C errors instead of retrying with another compiler.

## Usage

```v
import imgui

fn main() {
	mut app := imgui.App.new(title: 'Hello', width: 480, height: 240)!
	mut clicks := 0
	app.run(fn [mut clicks] (mut app imgui.App) {
		if imgui.begin('Hello') {
			imgui.text('Hello from V!')
			if imgui.button('Click me') {
				clicks++
			}
			imgui.same_line()
			imgui.text('${clicks} clicks')
		}
		imgui.end()
	})
}
```

`examples/hello` is this program. `examples/demo` shows:

- tabs, and a sortable, filterable table
- text input and wrapped text
- a context menu, a modal and a menu bar
- shortcuts and a monospace font
- a worker thread that wakes the UI
- Dear ImGui's demo window

`VIMGUI_MAX_FRAMES=N` makes any app exit after N frames:

```sh
make examples && VIMGUI_MAX_FRAMES=60 build/demo
```

## Layout

Everything is in the one module `imgui`.
- The raw layer is C declarations, which V makes global: a program that imports
  `imgui` can call any of them.
- The idiomatic functions are ordinary V functions in the same module.

| file | what |
|------|------|
| `gen_funcs.c.v` | generated: every cimgui function, e.g. `fn C.igBegin(name &char, p_open &bool, flags WindowFlags) bool` |
| `gen_structs.c.v` | generated: every struct as `C.ImGuiIO`, `C.ImDrawList`, `C.ImVector_ImWchar`, ... |
| `gen_enums.v` | generated: every enum as a V enum, plus the multi-bit flag constants |
| `gen_bitfields.c.v` | generated: accessors for C bit-fields |
| `types.v`, `context.v`, `text.v`, `widgets.v`, `containers.v`, `input_text.v`, `fonts.v` | the idiomatic layer |
| `host.c.v` | the GLFW + OpenGL 3 host |
| `c/` | `vimgui_config.h` (the one Dear ImGui configuration), `vimgui.h` (what V includes), generated helpers |
| `tools/gen/` | the generator |
| `tests/` | the tests (the `gen_*` ones are generated) |

### The raw layer

- **Functions** keep cimgui's names. Where C++ overloads a function, cimgui adds a
  suffix (`igPushID_Str`, `igPushID_Int`). Call them as `C.igButton(c'OK', C.ImVec2_c{})`.
  Each declaration has the original C signature in a comment above it. The raw layer
  also has Dear ImGui's internal API (`imgui_internal.h`), the FreeType loader, and the
  GLFW, OpenGL 3 and null backends.
- **Structs** are `C.ImGuiIO`, `C.ImGuiStyle`, ... with all their fields.
  - cimgui renames some value types in C, and V uses those names: `C.ImVec2_c`,
    `C.ImVec4_c`, `C.ImRect_c`, `C.ImColor_c`, `C.ImTextureRef_c`.
  - V cannot declare bit-fields. Read and write them with accessors:
    `glyph.get_codepoint()`, `glyph.set_visible(1)`, or
    `C.vimgui_ImFontGlyph_get_Codepoint(glyph)`.
- **Enums** drop the `ImGui`/`Im` prefix and use snake_case members:
  `ImGuiCol_FrameBgHovered` is `imgui.Col.frame_bg_hovered`, and `ImGuiKey_A` is
  `imgui.Key.a`.
  - Flag enums (`WindowFlags`, `TableFlags`, ...) are `@[flag]` enums: they combine with
    `|` and have `.has()`.
  - Bits that Dear ImGui leaves unnamed are `reserved_bit_N`.
  - Multi-bit values are constants, such as `imgui.table_flags_borders` or
    `imgui.window_flags_no_decoration`.
  - Parameters and fields of a flag type take the enum:
    `C.igBegin(c'x', unsafe { nil }, .no_title_bar | .no_move)`.
- **Type mapping**: C `int` is `i32` and `size_t` is `uint` (in this V, `int` is
  64-bit). `const char*` is `&char`, `T*` is `&T`, and arrays in parameters are pointers.
  - Where V cannot spell the C pointer type, the parameter is `voidptr`: callbacks,
    `va_list`, `const char**`, `const char* const[]`.
  - Pointers to `ImS64`/`ImU64` are `voidptr` too, because those are `long long` while
    V's `i64` is `int64_t`.
- Functions with a format string (`igText`, `igSetTooltip`, ...) are declared variadic.
  **Never pass a V string as the format.** Use the idiomatic functions, or `c'%s'`.

### The idiomatic layer

V strings are used everywhere.
- Text (`text`, `text_wrapped`, `text_colored`, tooltips, ...) goes to Dear ImGui as a
  (begin, end) pair, or as the argument of a constant `"%.*s"`. A `%` in user data is
  therefore printed as typed.
- Labels and ids use the string's bytes directly, because V strings are NUL-terminated.

Optional arguments are option structs with Dear ImGui's defaults:

```v
if imgui.begin_table('issues', 3, flags: imgui.table_flags_borders | .row_bg | .sortable) {
	imgui.table_setup_column('Title', flags: .width_stretch, user_id: 1)
	imgui.table_headers_row()
	if specs := imgui.table_sort_specs() { /* sort by specs[0].user_id, .ascending */ }
	...
	imgui.end_table()
}
mut title := imgui.TextBuffer.new('')
imgui.input_text('##title', mut title, hint: 'Title')    // grows as needed; title.str()
imgui.checkbox('Draft', &draft)                           // &bool out-parameter
if imgui.shortcut(imgui.chord(.mod_ctrl, .enter)) { ... } // Ctrl+Enter
```

The idiomatic layer covers:
- windows and child windows, layout and ids
- text and wrapping
- buttons, checkboxes, radio buttons, selectables, combos, sliders, drags, int/float
  input and colour edit
- trees and headers, and tooltips
- tables (with sort specs) and tab bars
- popups, context menus, modals and menu bars
- keyboard chords and shortcuts, and item and mouse queries
- scrolling, the clipboard, and a list clipper for long lists
- fonts and themes

For anything else, call the raw function.

### The host

`imgui.App.new(cfg)` opens the window and sets everything up. `app.run(frame_fn)` calls
`frame_fn` once per frame until the window closes, then shuts down. For your own loop,
use `app.begin_frame()`, `app.end_frame()` and `app.shutdown()`.

- **Event-driven loop.** While nothing happens, the loop sleeps in
  `glfwWaitEventsTimeout(idle_timeout)`.
  - The timeout is 0.5 s by default, and shorter while a text field has focus, so the
    cursor blinks.
  - After any event, the loop renders `settle_frames` more frames.
  - `app.request_frames(n)` keeps it drawing (animations, progress).
- **`imgui.wake()`** makes the loop draw a frame. It is safe to call from any thread: a
  worker thread can push a result into a channel and call `wake()`, and the next frame
  reads the result.
- **Scale.** The window size, style sizes and fonts are multiplied by the primary
  monitor's content scale. `scale:` or the environment variable `VIMGUI_SCALE`
  overrides it.
- **Fonts.** FreeType renders all fonts.
  - The main font is `font_path`, or else the installed `font_family` (`sans-serif`,
    found with `fc-match`).
  - `merge_fonts` add their glyphs to the main font, e.g. a symbol font.
  - `mono_family` is loaded as `app.mono_font`; use it with
    `imgui.push_font(app.mono_font, 0)`.
  - Without any font file, Dear ImGui's built-in font is used.
  - To load more fonts, use `imgui.add_font('Noto Sans', size: 15)`.
- Other options: `vsync`, `theme`, `clear_color`, `docking`, `keyboard_nav`, `ini_path`
  (`''` means the window layout is not saved), and `max_frames` (or `VIMGUI_MAX_FRAMES`).

## Tests

`make test` runs:

- `tests/gen_binding_test.v` (generated) calls **every** generated function with typed
  arguments and reads **every** struct field into a typed variable. These run in a
  branch that is never taken.
  - It is compiled with `-cstrict` (`-Wall -Wextra`) plus
    `-Werror=incompatible-pointer-types -Werror=int-conversion`, so a wrong declaration
    is a C error.
  - The program links, so every function exists in the library.
- `tests/gen_layout_test.v` (generated) compares two views of every struct: `sizeof` of
  the struct and `offsetof` of each field, as V's C compiler sees them (cimgui.h), must
  equal what the C++ compiler that built Dear ImGui sees (`c/vimgui_layout.cpp`).
- `tests/headless_test.v` runs frames without a window, using the null renderer and
  injected input. It checks that:
  - a button reports a click exactly on the release frame
  - a checkbox toggles
  - text input receives characters and grows its buffer
  - `%s %n` in text is drawn as text
  - tables, tabs, popups and the list clipper lay out
  - FreeType fonts load
- `tests/host_test.v` opens a real window and renders frames. The frames only come
  quickly if `wake()` from a worker thread works. It is skipped without a display.

## Pinned versions

| what | version |
|------|---------|
| cimgui | `053280dfff63a74cc56a3e493671bee4bb6c60e4` |
| Dear ImGui | 1.92.8 docking, `b61e56346a92cfcaf1f43a545ca37b0b32239654` |

Both are set in `scripts/fetch_cimgui.sh`. To upgrade:
1. Change both.
2. Run `make`, `make gen` and `make test`.
3. Fix what the strict check reports in the idiomatic layer.

## Licences

v-imgui is MIT licensed (see `LICENSE`).
- The library it builds contains Dear ImGui (MIT, Omar Cornut) and cimgui (MIT, Stephan
  Dilly). Both are downloaded at build time.
- FreeType (FreeType License or GPLv2) and GLFW (zlib) are linked dynamically from the
  system.

See `THIRD_PARTY_NOTICES.md`.

## Next steps

- **ImPlot** through cimplot:
  - add its sources to the Makefile, with the same flags
  - add its JSON to the generator
  - add an idiomatic plotting layer
- More idiomatic wrappers as users need them: drag and drop, multi-select, docking
  helpers, images and textures.
- Multi-viewport (platform windows) is available in the docking branch, but the host
  does not enable it.
