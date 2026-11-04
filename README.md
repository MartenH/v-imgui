# v-imgui

[Dear ImGui](https://github.com/ocornut/imgui) (docking branch) for V, with a
GLFW + OpenGL 3 window host.

- **The whole API, generated.** `tools/gen` reads [cimgui](https://github.com/cimgui/cimgui)'s
  JSON description of a pinned Dear ImGui and writes V declarations of the real C API:
  every function (`fn C.igButton`), struct (`C.ImGuiIO`) and enum. V uses the C
  compiler's layout of every struct, and the tests check every declaration against
  `cimgui.h` and the compiled C++.
  Upgrading Dear ImGui means regenerating, not editing a hand-written copy.
- **An idiomatic layer** on top: V strings, `Vec2`/`Vec4`, option structs with Dear
  ImGui's defaults, `&bool` out-parameters and growable text buffers. How much of the
  public API it wraps is measured, not guessed: [COVERAGE.md](COVERAGE.md) is generated
  and checked by the tests. The goal is all of it ([PLAN.md](PLAN.md)).
- **A test harness**, `imgui.testing`: Dear ImGui frames without a window, with injected
  mouse and keyboard input and layout checks, for this module's tests and yours.
- **A host:** a GLFW + OpenGL 3 window, FreeType fonts scaled for the monitor, and an
  event-driven frame loop that sleeps while idle, with a thread-safe `wake()`.

Status: usable for windows built from the common widgets. Linux only, WSLg included.
[ImPlot](https://github.com/epezent/implot) is available as module `imgui.plot`, so far
as a raw binding only ([ImPlot](#implot-imguiplot)). See [PLAN.md](PLAN.md) for the milestones,
[COVERAGE.md](COVERAGE.md) for what is wrapped and [CONTRIBUTING.md](CONTRIBUTING.md)
for the binding conventions.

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
make            # fetch the pinned cimgui + Dear ImGui into build/cimgui and cimplot + ImPlot
                # into build/cimplot, build build/libvimgui.a and build/libvimplot.a
make gen        # regenerate the raw bindings from cimgui's and cimplot's JSON (no diff unless
                # they changed; files whose content is unchanged are not rewritten, so make
                # rebuilds nothing)
make coverage   # classify the public API (wrapped, raw-only, missing) and write COVERAGE.md
make test       # strict binding and scalar type check, layout check, enum values,
                # coverage report, headless frame tests, host smoke test
make examples   # build/hello and build/demo
```

- `make` runs `scripts/fetch_cimgui.sh`, which checks out cimgui at the pinned commit
  with its Dear ImGui submodule, and `scripts/fetch_cimplot.sh`, which does the same for
  cimplot and its ImPlot submodule. To fetch from local clones instead of GitHub, set
  `CIMGUI_SRC=/path/to/cimgui` and `CIMPLOT_SRC=/path/to/cimplot`.
- Everything is compiled with the same flags. The Dear ImGui configuration lives only in
  `c/vimgui_config.h`: `IMGUI_DISABLE_OBSOLETE_FUNCTIONS`, FreeType and stb_truetype,
  and C linkage for the backends. Dear ImGui aborts with "Mismatched struct layout"
  when translation units disagree about it, so the V side includes the same header.
- The library holds Dear ImGui (core, tables, widgets, demo), the FreeType font loader,
  cimgui, and the GLFW, OpenGL 3 and null backends. The V module links it with
  `-lglfw -lGL -lfreetype -lstdc++ -lm`.
- ImPlot (core, items, demo) and cimplot go into a second library, `build/libvimplot.a`,
  compiled with the same flags and `c/vimgui_config.h`. Only module `imgui.plot` links
  it, so a program that does not import `imgui.plot` contains nothing of ImPlot.
- `make test` and `make examples` run V with `VMODULES=build/vmodules`. That directory
  only holds this checkout, so they use it even when another copy is installed.
- Build V programs with gcc (`-cc gcc`). With this V, set `V_MACOS_V3_NO_FALLBACK=1`
  (the Makefile does). V then reports C errors instead of retrying with another compiler.

## Usage

```v
import imgui

struct State {
mut:
	clicks int
}

fn main() {
	mut app := imgui.App.new(title: 'Hello', width: 480, height: 240)!
	mut st := &State{}
	app.run(fn [mut st] (mut app imgui.App) {
		if imgui.begin('Hello') {
			imgui.text('Hello from V!')
			if imgui.button('Click me') {
				st.clicks++
			}
			imgui.same_line()
			imgui.text('${st.clicks} clicks')
		}
		imgui.end()
	})
	println('${st.clicks} clicks')
}
```

Keep the app's state behind a reference (`&State{}`). A closure's `[mut x]` captures a
copy of `x`: a plain `mut clicks := 0` would count inside the frame function, but still
be 0 after `app.run()` returns.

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

Everything is in the one module `imgui`, except ImPlot (`imgui.plot`, in `plot/`) and
the test harness (`imgui.testing`).
- The raw layer is C declarations, which V makes global: a program that imports
  `imgui` can call any of them.
- The idiomatic functions are ordinary V functions in the same module.

| file | what |
|------|------|
| `gen_funcs.c.v` | generated: every cimgui function, e.g. `fn C.igBegin(name &char, p_open &bool, flags WindowFlags) bool` |
| `gen_structs.c.v` | generated: every struct as `C.ImGuiIO`, `C.ImDrawList`, `C.ImVector_ImWchar`, ... |
| `gen_enums.v` | generated: every enum as a V enum, plus the multi-bit flag constants |
| `gen_bitfields.c.v` | generated: accessors for C bit-fields and narrow-enum fields |
| `types.v`, `context.v`, `text.v`, `widgets.v`, `containers.v`, `input_text.v`, `fonts.v` | the idiomatic layer |
| `host.c.v` | the GLFW + OpenGL 3 host |
| `plot/` | module `imgui.plot`: ImPlot's raw binding (`plot/gen_*.v`, generated) and `plot.c.v` (what it links and includes) |
| `testing/` | module `imgui.testing`, the headless test harness |
| `c/` | `vimgui_config.h` (the one Dear ImGui configuration), `vimgui.h` (what V includes), `vimplot.h` (what `imgui.plot` includes), `vimgui_host.cpp` (`wake()`, the GLFW error callback), generated helpers (`vimgui_*`, `vimplot_*`) |
| `tools/gen/` | the generator |
| `tools/coverage/`, `coverage/` | the coverage tool, and its inputs: the groups and the raw-only functions |
| `scripts/` | `fetch_cimgui.sh`, `fetch_cimplot.sh`; `check_c_warnings.sh` (used by `make test`) |
| `tests/` | the tests (the `gen_*` ones except `gen_tool_test.v` are generated) |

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
  - **Narrow enums.** `ImGuiSortDirection` is 1 byte in C++ (`enum : ImU8`) but
    int-sized in cimgui's C mode. A struct field of that type
    (`ImGuiTableColumnSortSpecs.SortDirection`) is left out of the V struct, because
    reading the C field would include padding bytes that C++ never writes; use
    `spec.get_sort_direction()` / `set_sort_direction()`. The functions that take or
    return it (`igTableGetColumnNextSortDirection`, `igTableSetColumnSortDirection`)
    keep their names, but `c/vimgui_narrow.h` redirects them to C++ wrappers that pass
    the enum as one byte.
- **Enums** drop the `ImGui`/`Im` prefix and use snake_case members:
  `ImGuiCol_FrameBgHovered` is `imgui.Col.frame_bg_hovered`, and `ImGuiKey_A` is
  `imgui.Key.a`.
  - Flag enums (`WindowFlags`, `TableFlags`, ...) are `@[flag]` enums: they combine with
    `|` and have `.has()`.
  - Bits that Dear ImGui leaves unnamed are `reserved_bit_N`.
  - Multi-bit values are constants, such as `imgui.table_flags_borders` or
    `imgui.window_flags_no_decoration`.
  - The single-bit internal flags of `imgui_internal.h` (`ImGuiDockNodeFlags_DockSpace`,
    `ImGuiButtonFlags_PressedOnDoubleClick`, ...) are members of the public flag enum,
    so they combine with the public ones: `C.igDockBuilderAddNode(id, .dock_space)`.
    The `*FlagsPrivate` enums exist too, and the internal masks are constants
    (`imgui.dock_node_flags_saved_flags_mask`).
  - Some flags hold a small number rather than bits: the mouse button of
    `PopupFlags` and the sizing policy of `TableFlags`. Their values are constants
    (`imgui.popup_flags_mouse_button_left`, `imgui.table_flags_sizing_fixed_fit`), and
    their bits are named `<field>_bit_N`. Pass one value; OR-ing two gives a third
    (left | right is middle).
  - Parameters and fields of a flag type take the enum:
    `C.igBegin(c'x', unsafe { nil }, .no_title_bar | .no_move)`.
- **Type mapping**: C `int` is `i32` and `size_t` is `uint` (in this V, `int` is
  64-bit). `const char*` is `&char`, `T*` is `&T`, and arrays in parameters are pointers.
  - **Pointers to const.** V cannot declare `const`, so `const T*` is `&T`, a `T*` in
    C, and storing a `const T*` in it makes gcc warn (`-Wdiscarded-qualifiers`). The
    functions that return a `const T*` (`igGetClipboardText`, `igGetStyleColorVec4`,
    ...) keep their names, but `c/vimgui_unconst.h` redirects them through
    `vimgui_unconst_T(const T* p)`, which returns the pointer as `T*` (the C compiler
    still checks `T`). Struct fields cannot be redirected: read a `const T*` field with
    `C.vimgui_unconst_T(p.Field)`, for example
    `C.vimgui_unconst_ImGuiTableColumnSortSpecs(specs.Specs)`.
  - Where V cannot spell the C pointer type, the parameter is `voidptr`: callbacks,
    `va_list`, `const char**`, `const char* const[]`.
  - Pointers to `ImS64`/`ImU64` are `voidptr` too, because those are `long long` while
    V's `i64` is `int64_t`.
- Functions with a format string (`igText`, `igSetTooltip`, ...) are declared variadic.
  **Never pass a V string as the format.** Use the idiomatic functions, or `c'%s'`.

### ImPlot (`imgui.plot`)

`import imgui.plot` adds ImPlot's raw binding, generated from
[cimplot](https://github.com/cimgui/cimplot) the same way and checked by the same kind
of tests (`tests/gen_plot_*_test.v`):

- **Functions** keep cimplot's names, including the per-type instances of ImPlot's
  templates: `C.ImPlot_BeginPlot`, `C.ImPlot_PlotLine_FloatPtrInt`,
  `C.ImPlot_PlotLine_doublePtrdoublePtr`, `C.ImPlot_PlotBars_S32PtrInt`, ...
  (`S8`..`U64`, `Float`, `double`). Pointers to `ImS64`/`ImU64` data are `voidptr`.
- **Structs** are `C.ImPlotStyle`, `C.ImPlotContext`, ...; cimplot renames its value
  types in C like cimgui: `C.ImPlotPoint_c`, `C.ImPlotRange_c`, `C.ImPlotRect_c`,
  `C.ImPlotSpec_c` (the item style that every `Plot*` function takes by value),
  `C.ImPlotTime_c`. The Dear ImGui types they use are module imgui's (`C.ImVec2_c`).
- **Enums** drop `ImPlot`: `ImPlotFlags_NoLegend` is `plot.Flags.no_legend`,
  `ImPlotAxisFlags_LockMin` is `plot.AxisFlags.lock_min`, `ImAxis_Y1` is `plot.Axis.y1`,
  `ImPlotCol_Line` is `plot.Col.line`. Parameters of a Dear ImGui enum type take
  module imgui's enum (`imgui.MouseButton`).
- ImPlot has its own context: create it after Dear ImGui's and destroy it before.

```v
import imgui
import imgui.plot

// after imgui.create_context(): ctx := C.ImPlot_CreateContext()
// before imgui.destroy_context(): C.ImPlot_DestroyContext(ctx)

fn squares(ys []f32) {
	p := C.ImPlotSpec_ImPlotSpec() // ImPlotSpec's defaults (a heap copy)
	spec := *p
	C.ImPlotSpec_destroy(p)
	if C.ImPlot_BeginPlot(c'squares', imgui.vec2(400, 300).c(), plot.Flags.no_legend) {
		C.ImPlot_PlotLine_FloatPtrInt(c'y', ys.data, i32(ys.len), 1.0, 0.0, spec)
		C.ImPlot_EndPlot()
	}
}
```

The idiomatic layer for ImPlot (`plot.begin_plot(...)`, `plot.line(...)` with V slices)
is next (PLAN.md, M3).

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

The idiomatic layer covers (function by function: [COVERAGE.md](COVERAGE.md)):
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
  reads the result. It is also safe while and after the app shuts down (then it does
  nothing): a lock serialises it with `glfwTerminate`.
- **Scale.** The window size, style sizes and fonts are multiplied by the primary
  monitor's content scale, once. (GLFW's `GLFW_SCALE_TO_MONITOR` is not used: on X11 it
  would scale the size a second time.) `scale:` or the environment variable
  `VIMGUI_SCALE` overrides it.
- **Popups.** `begin_popup_context_item`/`_window` open on a right-click; for another
  button pass e.g. `flags: imgui.popup_flags_mouse_button_left`.
- **Fonts.** FreeType renders all fonts.
  - The main font is `font_path`, or else the installed `font_family` (`sans-serif`,
    found with `fc-match`).
  - `merge_fonts` add their glyphs to the main font, e.g. a symbol font.
  - `mono_family` is loaded as `app.mono_font`; use it with
    `imgui.push_font(app.mono_font, 0)`.
  - Without any font file, Dear ImGui's built-in font is used. A font file that cannot
    be loaded (missing, empty, not a font) falls back the same way.
  - To load more fonts, use `imgui.add_font('Noto Sans', size: 15)`.
- Other options: `vsync`, `theme`, `clear_color`, `docking`, `keyboard_nav`, `ini_path`
  (`''` means the window layout is not saved), and `max_frames` (or `VIMGUI_MAX_FRAMES`).

## Testing your UI: `imgui.testing`

`import imgui.testing` runs Dear ImGui frames without a window: a context with the null
renderer (it accepts the 1.92 dynamic font textures, so fonts work without a GPU) and
input queued through ImGuiIO, as a platform backend would. Each frame's `ui` function
runs inside a window that covers the display (`window: false` to draw your own
windows).

```v
import imgui
import imgui.testing

struct Clicks {
mut:
	n int
}

fn test_ok_button() {
	mut h := testing.Harness.new() // display 800x600, 60 fps
	defer {
		h.free()
	}
	mut c := &Clicks{}
	ui := fn [mut c] (mut h testing.Harness) {
		if imgui.button('OK') {
			c.n++
		}
		h.record('ok') // remember the last item's rectangle
		imgui.same_line()
		imgui.button('Cancel')
		h.record('cancel')
	}
	h.frame(ui)               // lay out
	h.click_item('ok', ui)    // move, press, release: three frames
	assert c.n == 1
	assert h.overlaps() == [] // no two recorded items overlap
	assert h.clipped() == []  // every recorded item is fully visible
}
```

- `Harness.new(cfg)`: `display_size`, `delta_time`, `config_flags`, `freetype`,
  `window`, `window_size`, `window_flags`. One harness is current at a time; `free()`
  destroys its context.
- Frames: `frame(ui)`, `run(n, ui)`.
- Input for the next frame: `mouse_move`, `mouse_down`, `mouse_up`, `mouse_wheel`,
  `key_down`, `key_up`, `input_chars` (text is never a format string).
- Interactions that run their frames: `click(pos, ui, button: .right)`,
  `click_item(name, ui)`, `double_click`, `drag(from, to, ui, steps: 5)`,
  `wheel(pos, delta, ui)`, `press(imgui.chord(.mod_ctrl, .s), ui)`,
  `type_text(s, ui)`.
- Items: `record(name)` inside a frame saves `testing.last_item()` (id, rectangle,
  clip rectangle); `item(name)`, `has_item`, `item_names`, `forget`; `ItemRect` has
  `size()`, `center()`, `contains()`, `overlaps()`, `clipped()`; `h.overlaps(names...)`
  and `h.clipped(names...)` check all recorded items (or the named ones).

A popup is positioned on its second frame: run one more frame after opening it before
clicking its items.

## Tests

`make test` runs:

- `tests/gen_binding_test.v` (generated) calls **every** generated function with typed
  arguments and reads **every** struct field into a typed variable. These run in a
  branch that is never taken.
  - It is compiled with `-cstrict` (`-Wall -Wextra`) plus
    `-Werror=incompatible-pointer-types -Werror=int-conversion`, so a wrong pointer or
    struct type in a declaration is a C error.
  - C converts scalars silently (a `float` return assigned to a V `bool` compiles), so
    the test also compares the size, float-ness and signedness of every scalar
    parameter, return value and field (about 3000) with its C type
    (`c/vimgui_typecheck.h`). The V side of that comparison is the generator's type
    table, i.e. the types it writes into the declarations; a hand edit of a generated
    file is caught by `tests/gen_tool_test.v` instead, which requires the committed
    files to equal fresh generator output. Signedness is not compared for enums: V flag
    enums are `u32`, C's flag typedefs `int`.
  - The program links, so every function exists in the library.
  - gcc must not warn about anything in this module's code or headers, here or when
    all of the module is compiled with `-cstrict -no-skip-unused` (through
    `examples/demo`). `scripts/check_c_warnings.sh` reads the C compiler output
    (`-show-c-output`, kept in `build/strict-*.log`) and ignores only the warnings in
    V's own runtime, which `-Werror` would otherwise turn into errors.
- `tests/gen_layout_test.v` (generated) compares the layout of every struct with what
  the C++ compiler that built Dear ImGui sees (`c/vimgui_layout.cpp`): `sizeof` of the
  struct and `offsetof` of each field as V's C compiler sees them (cimgui.h, C mode),
  and the size of each field's V type.
- `tests/gen_enum_test.v` (generated) checks that every V enum member and constant has
  the value of its C enumerator.
- `tests/gen_plot_binding_test.v`, `tests/gen_plot_layout_test.v` and
  `tests/gen_plot_enum_test.v` (generated) do the same for ImPlot's binding (strict
  compile of every function and field, scalar types against `c/vimplot_typecheck.h`,
  layout against `c/vimplot_layout.cpp`, enum values), and `tests/plot_raw_test.v` runs
  headless frames with an ImPlot context next to the Dear ImGui one: a plot with a line,
  its size and fitted axes.
- `tests/gen_tool_test.v` runs the generator into an empty directory and checks that
  its output equals the committed files, that a second run writes nothing and leaves
  every modification time alone, and that after one file is edited only that one is
  written back.
- `tests/coverage_test.v` runs `tools/coverage` and checks that `COVERAGE.md` is
  current, that every entry of `coverage/` is valid (no unknown function, nothing both
  wrapped and raw-only, raw-only reasons that apply, every entry in its owner's file)
  and that every group is within its thresholds. `tools/coverage/coverage_test.v` tests
  the tool itself (call graphs through private helpers, raw-only parsing, rejected
  names). See [CONTRIBUTING.md](CONTRIBUTING.md).
- `tests/core_test.v` calls every wrapper of the `core` group and checks its effect;
  `tests/testing_test.v` checks the harness (input, overlap and clipping detection).
- `tests/headless_test.v` runs frames without a window through `imgui.testing`. It
  checks that:
  - a button reports a click exactly on the release frame
  - a checkbox toggles
  - text input receives characters and grows its buffer
  - `%s %n` in text is drawn as text
  - tables, tabs, popups and the list clipper lay out
  - multi-column sort specs report the right direction, with every allocation filled
    with garbage first
  - a context popup opens on the requested mouse button only
  - internal dock node flags combine with public ones
  - FreeType fonts load, and empty or tiny font files are rejected instead of aborting
- `tests/host_test.v` opens a real window and renders frames. The frames only come
  quickly if `wake()` from a worker thread works; the worker keeps calling `wake()`
  through the shutdown. It also checks that the window size is scaled once. It is
  skipped only when there is no display (no `DISPLAY`/`WAYLAND_DISPLAY`, or GLFW cannot
  connect) or with `VIMGUI_SKIP_HOST_TEST=1`; any other failure to open the window
  fails it.

## Pinned versions

| what | version |
|------|---------|
| cimgui | `053280dfff63a74cc56a3e493671bee4bb6c60e4` |
| Dear ImGui | 1.92.8 docking, `b61e56346a92cfcaf1f43a545ca37b0b32239654` |
| cimplot | `999ce3e173aa0d7b5a3d08d6727dda028b7e8e25` |
| ImPlot | 1.1 WIP, `1351ab2c46d7a05a60f3533047bfba8a953520a1` |

They are set in `scripts/fetch_cimgui.sh` and `scripts/fetch_cimplot.sh`. cimplot is
generated against cimgui, so upgrade them together. To upgrade:
1. Change the pins.
2. Run `make`, `make gen` and `make test`.
3. Fix what the strict check reports in the idiomatic layer.

## Licences

v-imgui is MIT licensed (see `LICENSE`).
- The library it builds contains Dear ImGui (MIT, Omar Cornut) and cimgui (MIT, Stephan
  Dilly); the ImPlot library contains ImPlot (MIT, Evan Pezent) and cimplot (MIT,
  Victor Bombí). All are downloaded at build time.
- FreeType (FreeType License or GPLv2) and GLFW (zlib) are linked dynamically from the
  system.

See `THIRD_PARTY_NOTICES.md`.

## Next steps

[PLAN.md](PLAN.md): wrappers for the whole public API (M2), the idiomatic layer of
`imgui.plot` (M3), CI and v0.1.0 (M4). Multi-viewport (platform windows) is available in the docking
branch, but the host does not enable it yet (M2, group dnd_docking).
