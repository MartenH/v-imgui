# Plan

v-imgui is a general-purpose Dear ImGui module for V: the goal is the whole public Dear
ImGui API, idiomatic and tested, for any V program. Applications that use it (such as
blobly_vcp) only decide what comes first.

Each milestone has a "done when" check that fails until the milestone is reached.

## M1: coverage is measurable (done)

How much of the API is wrapped is a number the repository tracks itself.

- `tools/coverage` (`make coverage`) lists every public function and struct method
  (`imgui.h`, `imgui_freetype.h`: 751 cimgui overloads), classifies each as wrapped,
  raw-only (with a reason) or missing, finds which wrappers the tests call, and writes
  [COVERAGE.md](COVERAGE.md).
- `coverage/groups/<group>.txt` splits the unwrapped functions into 8 groups that can
  be worked on in parallel; `coverage/raw_only/<group>.txt` holds each group's raw-only
  functions. Each group has thresholds that only go down.
- `imgui.testing` runs frames headless with injected input and records item rectangles.
- [CONTRIBUTING.md](CONTRIBUTING.md) fixes the binding conventions.

Done when: `make coverage` run twice changes nothing; `make test` passes, including
`tests/coverage_test.v` (COVERAGE.md current, coverage/ valid, thresholds met) and the
unit tests of the tool; group `core` has 0 missing functions and 0 untested wrappers.

## M2: the whole public Dear ImGui API

Idiomatic wrappers for every public function and struct method of `imgui.h` and
`imgui_freetype.h`, each called by a test, following CONTRIBUTING.md. A function stays
without a wrapper only with a documented raw-only reason.

The groups (owned functions in `coverage/groups/<group>.txt`, counts as of M1):

| group | missing | scope and host/C changes |
|---|---:|---|
| values | 43 | Drag, slider, vertical-slider and input variants: 2/3/4 components (`&[N]f32`, `&[N]int`), scalar (`DataType`, `i8`..`u64`, `f64`), ranges, `input_double`; `checkbox_flags`, `radio_button_int`, `value_*`, `plot_lines`/`plot_histogram` (`[]f32`) and their `_getter` overloads. No host changes. |
| color_style | 30 | ColorEdit3, ColorPicker3/4, ColorButton, SetColorEditOptions, RGB/HSV/U32 conversions, GetColorU32 and PushStyleColor variants, PushStyleVarX/Y, style colour names, ImGuiStyle (constructor for a default style), ImColor (as Vec4/u32 helpers), ShowStyleEditor/StyleSelector and the Show* tool windows (about, user guide, debug log, ID stack). No host changes. |
| trees_lists | 84 | TreeNode/TreeNodeEx with a separate id (constant `%.*s` label), TreePush, closable collapsing header, item storage ids, tree open state, combo and list box (arrays and getters), multi-select (BeginMultiSelect/EndMultiSelect requests) with ImGuiSelectionBasicStorage/ExternalStorage, ImGuiStorage/StoragePair and state storage, ImGuiTextFilter, ImGuiTextRange, ImGuiTextBuffer (`GuiTextBuffer`). No host changes. |
| dnd_docking | 41 | Drag and drop (sources, targets, payloads as V bytes, ImGuiPayload), DockSpace/DockSpaceOverViewport, window class and dock ids, viewports (ImGuiViewport, find by id/handle), multi-viewport: `AppConfig.viewports` sets `ViewportsEnable` and the host calls UpdatePlatformWindows/RenderPlatformWindowsDefault and restores its GL context; ImGuiPlatformIO/ImeData/Monitor. Host changes in `host.c.v`, with a host test. |
| drawing | 115 | Every ImDrawList method (methods on `&C.ImDrawList`; text as (begin, end)), ImDrawListSplitter, ImDrawData, ImDrawCmd, clip rects, window/background/foreground draw lists, draw-list shared data, Image/ImageWithBg/ImageButton with a V `TextureRef`, ImTextureData, GetFontTexUvWhitePixel; user textures: the host creates OpenGL textures from RGBA pixels and frees them (`host_textures.c.v`), images are decoded with vlib `stbi`. Host/C changes: GL texture functions, with a host test; headless tests use the null renderer. |
| windows_layout | 75 | SetWindow*/SetNextWindow* (size constraints, content size, scroll, bg alpha, collapsed), `_by_name` variants, cursor X/Y and start position, scroll X and scroll-from-position, window queries (appearing, collapsed, width/height, DPI scale), item queries (IsItem*, IsAnyItem*, GetItemID/Flags), ids with pointers and ints, popup variants (by id, on item click, context void), SetTooltip (unformatted), table extras (header, angled headers, column/row queries, enable, bg colour, ImGuiTableSortSpecs), legacy Columns, item flags, SetNextItemAllowOverlap/Shortcut, IsRectVisible, SetTabItemClosed. No host changes. |
| io_input | 74 | Mouse and keyboard queries and actions (released, chords, key names, drag deltas, clicked counts, hovering rects, cursor), key owners, SetNextFrameWantCapture*, nav cursor, ImGuiIO methods (input events, as methods on `&C.ImGuiIO`; imgui.testing can then use them), ImGuiInputTextCallbackData (a V callback option for input_text), the remaining ListClipper methods, ini settings to/from disk and memory, logging (LogText with `%.*s`), context get/set, allocator and MemAlloc/MemFree, debug tools (DebugLog unformatted, item picker, flash style colour, text encoding), ImGuiOnceUponAFrame. No host changes. |
| fonts | 56 | ImFontAtlas (fonts from memory and compressed data, keeping V memory alive or copying it; remove, clear, custom rects), ImFont (CalcTextSizeA, word wrap, glyph queries, RenderChar/RenderText), ImFontBaked, ImFontGlyph, ImFontAtlasRect, ImFontGlyphRangesBuilder, the FreeType loader, GetFont/GetFontBaked, ShowFontSelector. No host changes. |

All groups can proceed in parallel. Where one has to wait for another, the order is:
windows_layout, io_input, trees_lists, values, fonts, color_style, drawing, dnd_docking.

Done when: every `coverage/groups/*.txt` has `max_missing 0` and `max_unexercised 0`,
`tests/coverage_test.v` requires 0 for every group (not only `core`), and `make test`
passes. COVERAGE.md then shows no missing function and 100% of the wrappers tested.

## M3: ImPlot as `imgui.plot` (done)

ImPlot through cimplot as an optional submodule, with the same rigor as the core.

- Build the pinned cimplot (`999ce3e173aa0d7b5a3d08d6727dda028b7e8e25`, ImPlot
  `1351ab2c46d7a05a60f3533047bfba8a953520a1`) with the same flags and Dear ImGui
  configuration. Done: `scripts/fetch_cimplot.sh`, `build/libvimplot.a`, linked only by
  module `imgui.plot`.
- Generate its raw binding from cimplot's JSON with `tools/gen` into `plot/` (module
  `imgui.plot`), with its own binding, layout and enum tests. Done:
  `tests/gen_plot_*_test.v`, and `tests/plot_raw_test.v` renders a plot headless.
- An idiomatic layer (`plot.begin_plot(...)`, `plot.plot_line(...)` with V slices, ...)
  following CONTRIBUTING.md, and headless tests through `imgui.testing`. Done: `plot/*.v`
  wraps all 435 public overloads (412 wrapped, 23 raw-only with reasons); the plot items
  are generic over the 10 element types cimplot instantiates (and V's `int`);
  `tests/plot_test.v` and `tests/plot_items_test.v` call every wrapper, and
  `examples/plot` runs it in a window.
- Coverage of `implot.h` in COVERAGE.md, with its own groups. Done: the ImPlot part of
  COVERAGE.md, group `plot` (the default group of every ImPlot function, thresholds in
  `coverage/groups/plot.txt`) and `coverage/raw_only/plot.txt`; more groups can split
  it like M2's.

Done when: `make` builds ImPlot, `make gen` is deterministic for it, its coverage has 0
missing and 0 untested wrappers, and `make test` passes; a program that does not import
`imgui.plot` is unaffected.

## M4: a public module

- Works with the pinned V `92cf0f5` and with current V master.
- GitHub Actions CI: build, `make gen` and `make coverage` with no diff, the strict,
  layout and enum tests, the headless tests and the host smoke test under xvfb; for
  both V versions.
- `v.mod` version 0.1.0 and the tag `v0.1.0`.

Done when: the CI workflow is green on both V versions on the tagged commit.

## Later

- Wrappers for the internal API (`imgui_internal.h`) only on demand; the raw layer
  already declares it.
- A Windows (MinGW) build when someone needs it.
