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

## M2: the whole public Dear ImGui API (done)

Idiomatic wrappers for every public function and struct method of `imgui.h` and
`imgui_freetype.h`, each called by a test, following CONTRIBUTING.md. A function stays
without a wrapper only with a documented raw-only reason.

Result (COVERAGE.md): all 751 public overloads are covered, 618 wrapped and 133
raw-only with a reason, 0 missing; all 636 wrappers are called by tests.

| group | functions | wrapped | raw-only | missing | wrappers (all tested) | tests |
|---|---:|---:|---:|---:|---:|---|
| core | 233 | 173 | 60 | 0 | 190 | `tests/core_test.v`, `tests/core_options_test.v`, `tests/headless_test.v`, `tests/host_test.v` |
| values | 43 | 43 | 0 | 0 | 43 | `tests/values_test.v` |
| color_style | 30 | 24 | 6 | 0 | 27 | `tests/color_style_test.v` |
| trees_lists | 84 | 70 | 14 | 0 | 74 | `tests/trees_lists_test.v` |
| dnd_docking | 41 | 26 | 15 | 0 | 26 | `tests/dnd_docking_test.v`, `tests/dnd_docking_host_test.v` |
| drawing | 115 | 99 | 16 | 0 | 98 | `tests/drawing_test.v`, `tests/drawing_host_test.v`, `tests/drawing_panics_test.v` |
| windows_layout | 75 | 69 | 6 | 0 | 69 | `tests/windows_layout_test.v` |
| io_input | 74 | 66 | 8 | 0 | 68 | `tests/io_input_test.v` |
| fonts | 56 | 48 | 8 | 0 | 48 | `tests/fonts_test.v` |

(A wrapper counts for every group whose functions it calls, so the wrapper column adds
up to more than 636.) The groups were written in parallel branches and merged; the
merge brought the core wrappers in line with the conventions (doc comments on every
`pub fn`, the missing options as trailing option structs, contexts that share a font
atlas) and made `tests/coverage_test.v` require 0 for every group.

The scope of each group, as planned (owned functions in `coverage/groups/<group>.txt`,
missing counts as of M1):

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

Evidence: every `coverage/groups/*.txt` has `max_missing 0` and `max_unexercised 0`;
`tests/coverage_test.v` asserts 0 missing and 0 untested for every group and for the
totals; `make coverage` and `make gen` run twice change nothing; `make test` passes.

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

Evidence: `make` builds `build/libvimplot.a`; `make gen` reports `0 of 26 files
changed` on a second run; the ImPlot part of COVERAGE.md has 435 overloads, 412
wrapped, 23 raw-only, 0 missing, and 171 of 171 wrappers tested (group `plot`, required
by `tests/coverage_test.v`); `examples/hello` links no ImPlot code, `examples/demo`
has a plot tab.

## M4: a public module (done)

- Works with the pinned V (`a9c119a` since 2026-12-16, `26dcf9e` from 2026-12-02, `92cf0f5` before) and with current V master. Done: the whole suite
  (`make`, `make gen`, `make coverage`, `make test`, `make examples`, `make fmt-check`)
  passes unchanged with V master `213eb9b920b91bcbb2d24c5b98a48d3f49137a42`
  (2026-11-04); no version-specific code was needed. README.md lists the supported V
  versions and `scripts/install_v.sh` builds any V commit (from the matching vc
  snapshot) into a directory of its own.
- GitHub Actions CI: build, `make gen` and `make coverage` with no diff, `v fmt
  -verify`, the strict, layout and enum tests, the headless tests and the host tests
  under xvfb (Mesa llvmpipe), the examples built and run for a few frames; for both V
  versions, on every push and weekly. Done: `.github/workflows/ci.yml`, green on GitHub
  since the first run on main (run 41909667539, commit `8fbe468`). In the Linux and
  Windows jobs the host tests cannot be skipped: `VIMGUI_REQUIRE_HOST_TEST=1` turns "no
  display" into a failure (`imgui.testing.skip_host_test`), and on X11 the
  multi-viewport test then requires real platform windows. (The macOS jobs skip them:
  see M5.)
- `v.mod` version 0.1.0 and the tag `v0.1.0`. Done: the annotated tag `v0.1.0` is on
  commit `7387725`, and its release is
  <https://github.com/MartenH/v-imgui/releases/tag/v0.1.0> (M5).
- Installing it: `git clone --branch v0.1.0` into the module path as `imgui`, or
  `v install https://github.com/MartenH/v-imgui@v0.1.0`, which checks out the tag as
  `imgui` (the name in `v.mod`) where `import imgui` finds it (checked with the pinned
  V and V master). Registering it on [vpm](https://vpm.vlang.io), so that it installs
  by name, is a manual step for the owner, who has to log in there; not done yet. The
  registered name decides the install path, so check then that `v install` still puts
  it where `import imgui` finds it.

Done when: the CI workflow is green on both V versions on the tagged commit.

Evidence: CI is green for the pinned V and V master on Linux, Windows and macOS on
`7387725`, both on main (run 41939973243) and for the tag `v0.1.0` (run 41941704573).

## M5: Platforms and prebuilt releases (done)

v-imgui on Linux x86-64, Windows x86-64 (MinGW-w64 gcc, UCRT: MSYS2's UCRT64) and macOS
arm64, with prebuilt native libraries for each release.

- The native build per platform (`native.mk`). Done: Linux keeps the system's GLFW and
  FreeType; Windows and macOS build the pinned GLFW 3.5.1 and FreeType 2.14.3
  (`scripts/fetch_deps.sh`, FreeType's default options with the modules of
  `c/vimgui_ftmodule.h`) into static libraries, so programs need nothing but the
  compiler. The headers V needs go to `build/include/`. MSVC is out of scope.
- The host and the module on every platform. Done on Linux and Windows (tested in CI
  and locally): system fonts found in the font directories of Windows, an SRW lock
  instead of pthreads on Windows, `#flag windows` lines (libgcc, libstdc++ and
  winpthreads linked statically). macOS: written, compiled and tested headless in CI,
  but **untested in a window**: there is no Mac, and GitHub's macOS runners have no
  accelerated OpenGL (OpenGL 3.2 core with GLSL 150, Retina framebuffers through the
  backends' scale, `#flag darwin` lines; the host has never opened a window there).
- Prebuilt packages. Done: `scripts/prebuilt.sh` packs `vimgui-<version>-<platform>.tar.gz`
  (libraries, `include/`, licences, `manifest.txt` with the source fingerprint), and
  `make` installs the package of the version in `v.mod` when its fingerprint matches
  the checkout, after checking its SHA-256, else builds from source
  (`VIMGUI_PREBUILT=0/1`, `VIMGUI_PREBUILT_URL`). `.github/workflows/release.yml`
  builds the three packages (Linux on Ubuntu 22.04), tests each in a fresh checkout that
  cannot fetch the sources (headless tests, examples, and the fallbacks: no package,
  fingerprint mismatch, `VIMGUI_PREBUILT=0`), and for a tag `v*` publishes them with
  `SHA256SUMS` and build provenance attestations; on other pushes it is a dry run that
  uploads them as workflow artifacts.
- CI on the three platforms (`.github/workflows/ci.yml`), for the pinned V and V
  master. Done: Linux and Windows build from source, run `make test` with the host tests
  in a real window (Windows: Mesa's llvmpipe for Windows) and build and run the
  examples. macOS (`macos-15`) builds from source, runs the strict and headless tests
  and builds the examples; the host tests and the example runs are skipped there with
  a warning, because the runner VMs have no accelerated OpenGL, which GLFW requires on
  macOS (`scripts/macos_gl_probe.c` decides). See the README for the state of each job.

Done when: all CI jobs are green on main; the release workflow publishes the 3
packages for v0.1.0; a fresh install on each platform uses the prebuilt package.

Evidence: CI run 41939973243 is green on main (`7387725`) for all six jobs. Release run
41941704494 for the tag `v0.1.0` built the three packages, installed each in a fresh
checkout that cannot fetch the sources (`VIMGUI_PREBUILT=1`, the same files that were
then published), ran the headless tests and built the examples against it, checked
the fallbacks, and published
<https://github.com/MartenH/v-imgui/releases/tag/v0.1.0> with
`vimgui-0.1.0-linux-x86_64.tar.gz`, `vimgui-0.1.0-macos-arm64.tar.gz`,
`vimgui-0.1.0-windows-x86_64-mingw-ucrt.tar.gz` and `SHA256SUMS`, each with a build
provenance attestation (`gh attestation verify` passes). On Linux, a fresh
`v install https://github.com/MartenH/v-imgui@v0.1.0` and `make` with the source URLs
pointing nowhere downloaded the published package, and a hello program built against
it ran.
The macOS host still has never opened a window (see above).

## Later

- Wrappers for the internal API (`imgui_internal.h`) only on demand; the raw layer
  already declares it.
- MSVC and Windows on ARM, Linux on ARM, macOS on Intel: when someone needs them.
