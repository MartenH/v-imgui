# Contributing to v-imgui

v-imgui is a general-purpose Dear ImGui module for V. These rules make wrappers written
by different people (or agents working in parallel) add up to one consistent API. They
are derived from the idiomatic layer (`widgets.v`, `containers.v`, `text.v`,
`input_text.v`, `fonts.v`, `context.v`, `types.v`), and every wrapper, the core ones
included, follows them: a C++ parameter with a default is an option
(`pop_style_color(count: 2)`, `set_next_window_pos(pos, cond: .once, pivot: p)`,
`drag_float(label, v, speed: 0.1)`).

See [PLAN.md](PLAN.md) for the milestones and [COVERAGE.md](COVERAGE.md) for what is
wrapped.

## Workflow

1. `CIMGUI_SRC=/path/to/cimgui make` once (or plain `make`), then work in a branch.
2. Pick functions of **your group**. Every public function belongs to exactly one group:
   `coverage/groups/<group>.txt` lists what a group owns; `core` owns the rest.
3. Write the wrappers (see the rules below) in your group's files, and tests that call
   every new `pub fn` in `tests/<group>_test.v` (more files: `tests/<group>_*_test.v`).
4. A function that should not get a wrapper goes into `coverage/raw_only/<group>.txt`
   with a reason (see [Raw-only functions](#raw-only-functions)).
5. `make coverage`, then lower `max_missing` in `coverage/groups/<group>.txt` to the
   number it reports for your group. Keep `max_unexercised` at 0.
6. `v fmt -w` your files, `make fmt-check` and `make test`, commit. CI runs the same
   (and `make gen`/`make coverage` with no diff) with the pinned V and with V master.

Only edit your own group's files under `coverage/`, your own `.v` files and your own
tests.

ImPlot (module `imgui.plot`, see [ImPlot](#implot-imguiplot)) works the same way: its
functions belong to group `plot` unless another group lists them. `COVERAGE.md` is generated: when two branches conflict in it, take either side
and run `make coverage`.

`make test` fails when `COVERAGE.md` is stale, when a raw-only or group file is invalid
(unknown function, a raw-only function that is also wrapped, an entry in another group's
file, a bad reason), or when a group has more missing functions or untested wrappers
than its thresholds. It also fails when README.md or PLAN.md quote a coverage figure
that is not the current one: update them in the same change as COVERAGE.md. And it
fails when a wrapper passes anything but an option with the C++ default for a C++
parameter that has a default, unless `coverage/defaults_allow.txt` says why (see
[The defaults check](#the-defaults-check)).

### What counts

`tools/coverage` decides, for every overload that cimgui lists in `imgui.h` and
`imgui_freetype.h` (and cimplot in `implot.h`, wrapped by module `imgui.plot`):

- **wrapped**: a hand-written `pub fn` of module `imgui` (a file in the repository root
  not named `gen_*`) references `C.<cimgui name>`, directly or through private
  functions it calls. Calling another `pub fn` does not count: that one is the wrapper.
- **raw-only**: listed in `coverage/raw_only/<group>.txt`;
- **missing**: neither.

A wrapper is **tested** when a function in `tests/*.v` (not the generated
`tests/gen_*` ones) calls it, directly or through `imgui.testing`. The scanner reads
the source, it does not type-check, so call wrappers as `imgui.name(...)`,
`imgui.Type.name(...)` or `value.method(...)`; `import imgui { name }` is not seen.
Comments and string literals are ignored. A method call `value.method(...)` counts for
the method of `value`'s type, which the scanner finds from a declaration
(`f := imgui.TextFilter.new()`, `for f in atlas.fonts()`), a parameter (`dl
&C.ImDrawList`), a struct field or the return type of a call
(`imgui.window_draw_list().add_line(...)`). When it cannot find the type, the call
counts only for a method whose name no other method of imgui, imgui.plot or
imgui.testing has, and that is not a method of V's builtin types: `p.list.clear()` does
not test `TextFilter.clear`. Declare such values with their type in view.

## Where code goes

One file per API area; new functions go into new files, not into the core files above
(fix a core file only when your wrapper needs it). Tests go to `tests/<group>_test.v`.

| group | files |
|---|---|
| values | `widgets_drag.v`, `widgets_slider.v`, `widgets_input.v` (InputFloat2.., InputDouble, InputScalar), `widgets_value.v` (CheckboxFlags, RadioButton int, Value, PlotLines, PlotHistogram) |
| color_style | `color.v` (colour edit, picker, button, conversions, ImColor), `style.v` (GetColorU32 and PushStyle* variants, style colour names, ImGuiStyle, editor and selectors), `tool_window.v` (the Show* windows) |
| trees_lists | `trees.v`, `combo_list.v`, `multi_select.v`, `storage.v` (ImGuiStorage, state storage), `text_filter.v` (ImGuiTextFilter, ImGuiTextRange, ImGuiTextBuffer) |
| dnd_docking | `drag_drop.v`, `docking.v`, `viewports.v`; multi-viewport support in `host.c.v` |
| drawing | `draw_list.v`, `draw_data.v` (ImDrawListSplitter, ImDrawData, ImDrawCmd), `images.v` (Image*, ImTextureRef, ImTextureData), `host_textures.c.v` (OpenGL textures for the host, image files) |
| windows_layout | `windows.v`, `layout.v` (cursor, item width/flags, ids), `items.v` (item queries), `popups.v`, `tooltips.v`, `tables.v`, `columns.v` |
| io_input | `io.v` (ImGuiIO methods, SetNextFrameWantCapture*), `input.v` (mouse, keyboard, shortcuts, key owners, cursor), `input_text_callback.v`, `clipper.v` (more ListClipper methods), `settings.v` (ini), `logging.v`, `debug_tools.v`, `memory.v` (contexts, allocator) |
| fonts | `font_atlas.v`, `font.v` (ImFont, ImFontBaked, ImFontGlyph, GetFont*), `font_glyphs.v` (ImFontGlyphRangesBuilder), FreeType in `fonts.v` |

## Naming

### Functions

The V name is the snake_case of the C++ name:

- Words split at lower-to-upper changes; a run of capitals is one word, except that its
  last capital starts the next word when a lower-case letter follows; digits stay with
  the word before them. `DragFloat2` → `drag_float2`, `TextLinkOpenURL` →
  `text_link_open_url`, `VSliderFloat` → `v_slider_float`, `GetTexID` → `tex_id`,
  `AddInputCharactersUTF8` → `add_input_characters_utf8`, `LogToTTY` → `log_to_tty`.
  The one exception is the lower-case `to` between colour spaces:
  `ColorConvertRGBtoHSV` → `color_convert_rgb_to_hsv`, `HSVtoRGB` → `hsv_to_rgb`.
- A leading `Get` is dropped (`GetWindowWidth` → `window_width`, `GetIO` → `io`,
  `GetFontBaked` → `font_baked`), except:
  - `GetID` and its overloads keep it: `get_id`, `get_id_ptr`, `get_id_int`;
  - a `Get` after the `Table` prefix is dropped too: `TableGetColumnCount` →
    `table_column_count`, `TableGetSortSpecs` → `table_sort_specs`;
  - methods whose remaining name is a primitive type keep it, so they pair with
    their setters: `ImGuiStorage::GetInt` → `get_int` (with `set_int`), `GetBool`,
    `GetFloat`, `GetVoidPtr`, `GetIntRef` → `get_int_ref`, ...
- `Is`, `Begin`, `End`, `Push`, `Pop`, `Set`, `Show`, `Add`, ... are kept.
- Struct methods are V methods named the same way: `ImDrawList::AddLine` →
  `dl.add_line(...)`; cimgui's lower-case names stay (`ImGuiTextBuffer::append` →
  `append`).
- A V function that combines several Dear ImGui calls may have its own name
  (`text_wrapped_at`, `set_next_window_fullscreen`, `combo`); it still needs a doc
  comment that says which Dear ImGui functions it uses.

### Overloads

cimgui names C++ overloads with suffixes (`igPushID_Str`, `_StrStr`, `_Ptr`, `_Int`).
When only one overload of a function is public, it gets the plain name (no suffix:
`igSetScrollFromPosY_Float` → `set_scroll_from_pos_y`, `igGetForegroundDrawList_ViewportPtr`
→ `foreground_draw_list`). Otherwise one overload gets the plain name and the others
a suffix:

| cimgui suffix | V suffix |
|---|---|
| `_Nil`, `_Str` (label), `_Vec2`/`_Bool` (the value variant), `_TreeNodeFlags`, `_Col`, `_FloatPtr`, `_Str_arr` | plain name |
| `_StrStr` (a `(begin, end)` id) | plain name; `_Str` then becomes raw-only `overload:` (V strings know their length) |
| `_ID` | `_id` |
| `_Ptr` | `_ptr` (takes `voidptr`) |
| `_Int`, `_IntPtr` | `_int` |
| `_Uint`, `_UintPtr`, `_U32` | `_u32` |
| `_Float` (when not the plain one) | `_f32` |
| `_Bool` (when not the plain one) | `_bool` |
| `_Vec4` (when not the plain one) | `_vec4` |
| `_S64Ptr`, `_U64Ptr` | `_i64`, `_u64` |
| `_BoolPtr` whose parameter is `p_selected` | `_toggle` |
| `_BoolPtr` whose parameter is `p_open` / `p_visible` | `_closable` |
| `_Str` whose string is a window name | `_by_name` |
| `_FnStrPtr`, `_FnFloatPtr` (getter callbacks) | `_getter` |

The public overloads, all named (existing names in **bold**):

| C++ | V |
|---|---|
| BeginChild | **`begin_child`** (`_Str`), `begin_child_id` (`_ID`) |
| CheckboxFlags | `checkbox_flags` (`_IntPtr`, `flags &int`), `checkbox_flags_u32` (`_UintPtr`) |
| CollapsingHeader | **`collapsing_header`** (`_TreeNodeFlags`), `collapsing_header_closable` (`_BoolPtr`, `p_visible`) |
| Combo | **`combo`** (`[]string`; may switch to `_Str_arr`), `_Str` (zero-separated) raw-only `overload:combo`, `combo_getter` (`_FnStrPtr`) |
| GetColorU32 | **`color_u32`** (`_Col`), `color_u32_vec4` (`_Vec4`), `color_u32_u32` (`_U32`) |
| GetID | **`get_id`** (`_StrStr`), `_Str` raw-only, `get_id_ptr`, `get_id_int` |
| IsRectVisible | `is_rect_visible` (`_Nil`, a size), `is_rect_visible_rect` (`_Vec2`, min and max) |
| ListBox | `list_box` (`_Str_arr`, `[]string`), `list_box_getter` (`_FnStrPtr`) |
| MenuItem | **`menu_item`**, **`menu_item_toggle`** |
| OpenPopup | **`open_popup`** (`_Str`), `open_popup_id` (`_ID`) |
| PlotLines, PlotHistogram | `plot_lines` / `plot_histogram` (`_FloatPtr`, `[]f32`), `plot_lines_getter` / `plot_histogram_getter` (`_FnFloatPtr`) |
| PushID | **`push_id`** (`_StrStr`), `_Str` raw-only, `push_id_ptr`, **`push_id_int`** |
| PushStyleColor | **`push_style_color`** (`_Vec4`), `push_style_color_u32` (`_U32`) |
| PushStyleVar | **`push_style_var`** (`_Float`), **`push_style_var_vec2`** (`_Vec2`) |
| RadioButton | **`radio_button`** (`_Bool`), `radio_button_int` (`_IntPtr`, `v &int, v_button int`) |
| Selectable | **`selectable`**, **`selectable_toggle`** |
| SetWindowPos/Size/Collapsed/Focus | `set_window_pos` (`_Vec2`), `set_window_size`, `set_window_collapsed` (`_Bool`), `set_window_focus` (`_Nil`); `set_window_pos_by_name` (`_Str`), `set_window_size_by_name`, `set_window_collapsed_by_name`, `set_window_focus_by_name` |
| TreeNode | **`tree_node`** (`_Str`), `tree_node_id` (`_StrStr`: id and label), `tree_node_ptr` (`_Ptr`: voidptr id and label); `TreeNodeV_*` raw-only `va_list:` |
| TreeNodeEx | **`tree_node_ex`**, `tree_node_ex_id`, `tree_node_ex_ptr`; `TreeNodeExV_*` raw-only `va_list:` |
| TreePush | `tree_push` (`_Str`), `tree_push_ptr` (`_Ptr`) |
| Value | `value_bool`, `value_int`, `value_u32`, `value_f32` (all overloads differ only in the type) |
| ImDrawList::AddText | `add_text` (`_Vec2`), `add_text_font` (`_FontPtr`) |
| ImColor, ImVec2, ImVec4, ImTextureRef, ImGuiStoragePair, ImGuiTextRange constructors | see [Struct types](#struct-types) |

### Types

- V wrapper types drop the `ImGui` or `Im` prefix: `ImGuiTextFilter` → `TextFilter`,
  `ImDrawListSplitter` → `DrawListSplitter`, `ImTextureRef` → `TextureRef`. When that
  name is taken (`TextBuffer` is the input-text buffer), drop only `Im`:
  `ImGuiTextBuffer` → `GuiTextBuffer`.
- Enums and flags are the generated V enums (`WindowFlags`, `Col`, `Key`, `Cond`,
  `MouseButton`, ...; multi-bit values are the generated constants). Never take or
  return a plain integer for an enum or flag type.
- Option structs: `<PascalCase of the V function>Cfg` (`DragFloat2Cfg`); for methods
  `<V type><Method>Cfg` (`DrawListAddRectCfg`). A family whose functions have the same
  defaulted parameters shares one struct named after the family (`DragFloatCfg` for
  `drag_float` and `drag_float2/3/4`, `PopCfg` for `pop_style_color` and
  `pop_style_var`). Reuse an existing struct (`WindowCfg`, `TreeCfg`, `PopupCfg`,
  `PopupContextCfg`, `HoveredCfg`, `ComboCfg`, ...) only when its fields are exactly the
  defaulted parameters, with the same defaults.

## Parameters

- **Required** C++ parameters (no default) are positional, in C++ order. Parameters
  **with a C++ default** go into a trailing `@[params]` option struct, with the same
  default: `float v_speed = 1.0f` → `speed f32 = 1`, `ImVec2(0,0)` → `Vec2` (zero),
  `NULL` string → `''`, `"%.3f"` → `format string = '%.3f'`, `FLT_MAX` →
  `max_f32` (from `math`), `sizeof(float)` → `4`, flags `0` → the enum's zero value.
  Field names are the snake_case C++ parameter names without `p_`/`out_` and
  without a redundant type prefix (`v_speed` → `speed`, `v_min` → `min`). Exception:
  a `bool* p_open` that may be NULL becomes a separate `_closable` function rather
  than an option (`show_demo_window()` and `show_demo_window_closable(open)`). Never
  pass a constant for a defaulted parameter: `IsKeyPressed(key, repeat = true)` is
  `is_key_pressed(key, cfg IsKeyPressedCfg{repeat bool = true})`, not a call with
  `true`. `make test` checks this rule (see [The defaults check](#the-defaults-check)).
- **Numbers**: C `int` is `int` in V signatures (V's `int` is 64-bit here; convert with
  `i32()`, and for `int*` copy through an `i32` temporary, as `slider_int` does),
  `unsigned int` is `u32`, `float` `f32`, `double` `f64`, `ImU32` colours `u32`,
  `ImGuiID` `u32`, `ImS64`/`ImU64` `i64`/`u64` (the raw layer declares their pointers
  as `voidptr`).
- **Vectors and colours**: `ImVec2` is `Vec2`, `ImVec4` and RGBA colours are `Vec4`
  (convert with `.c()` and `Vec2.from_c()`); packed colours are `u32` (`Vec4.u32()`).
- **Out and in-out parameters**: a value Dear ImGui reads and writes during the call is
  `&T` (`checkbox(label, v &bool)`, `slider_float(label, v &f32, ...)`), N components
  are `&[N]f32` / `&[N]int` (`drag_float3(label, v &[3]f32)`), an RGBA colour is `&Vec4`
  (`float col[4]` has its layout). A V-owned object that may grow is `mut`
  (`input_text(label, mut buf TextBuffer)`). Pure outputs are return values; several
  outputs are a multi-return or a small struct (`color_convert_rgb_to_hsv(r, g, b) (f32, f32, f32)`).
- **Arrays**: inputs are slices (`[]f32` for plot values, `[]string` for items); build
  the C array inside the wrapper. Outputs that Dear ImGui fills are returned as V arrays.
- **Strings**: V strings go to C without copying:
  - labels and ids: `cstr(s)`. V strings are NUL-terminated (literals, concatenations
    and slices are copies with a trailing 0), and Dear ImGui reads them only during
    the call;
  - optional strings where C++ uses NULL for "none": `opt_cstr(s)` (`''` is NULL);
  - text to draw: a `(begin, end)` pair `cstr(s), cend(s)` where the C++ API has one,
    else the argument of the constant format `c'%.*s', i32(s.len), s.str`;
  - returned `const char*`: `vstring(p)` (a copy; `''` for NULL);
  - **lifetime**: if Dear ImGui keeps the pointer after the call (ini file name, log
    file name, font names, payload type, ...), the wrapper must keep it valid: keep the
    V string referenced from V memory (Dear ImGui's heap is not scanned by V's garbage
    collector; `set_ini_filename` keeps a copy in a module-level map per context) or
    copy it into Dear ImGui's heap (`C.igMemAlloc`) and free it when it is replaced,
    and say so in the doc comment. Never leave it to the caller.
- **Never pass a V string as a printf format.** For a printf-style function, wrap it
  with the constant format `c'%.*s'` (then the function itself is wrapped, like
  `label_text`), or wrap its unformatted equivalent and list the printf and `va_list`
  functions as raw-only `printf:<fn>` / `va_list:<fn>` (like `text`). Numeric display
  formats (`format` of sliders and drags) are printf formats applied to one number;
  document them as such ("never from untrusted input").
- **Callbacks**: only top-level V functions (or V functions stored in a struct) with a
  C-compatible signature: C types only, `voidptr` user data, no closures (a V closure
  is not a C function pointer and crashes when called from C). Declare the type
  (`pub type ComboGetter = fn (user_data voidptr, idx i32) &char`) and pass it as
  `voidptr(cb)` to the raw function. A callback must not panic or unwind into C++.

## Struct types

Three patterns, chosen by who creates and frees the C++ object:

1. **Owned by Dear ImGui and handed out as a pointer** (`ImDrawList`, `ImGuiIO`,
   `ImGuiStyle`, `ImFont`, `ImFontAtlas`, `ImFontBaked`, `ImGuiViewport`, `ImGuiPayload`,
   `ImGuiInputTextCallbackData`, `ImDrawData`, `ImDrawCmd`, `ImGuiPlatformIO`,
   `ImTextureData`, the state storage): methods directly on the C type, which the
   functions returning them already return (`io()`, `style()`, `add_font_file()`):

   ```v
   // add_line draws a line from p1 to p2 (ImDrawList::AddLine).
   pub fn (dl &C.ImDrawList) add_line(p1 Vec2, p2 Vec2, col u32, cfg DrawListAddLineCfg) {
   	C.ImDrawList_AddLine(dl, p1.c(), p2.c(), col, cfg.thickness)
   }
   // usage: imgui.window_draw_list().add_line(a, b, imgui.rgba(255, 0, 0, 255).u32())
   ```

   Use a `&C.T` receiver; `mut x C.T` only to write fields from V. Their constructors and
   destructors are raw-only `owned`, unless V code can also create the type (pattern 2:
   `DrawList`, `FontAtlas`, `Style`, `Storage` hold the same C type, and its methods
   work on `raw()`).
2. **Created and freed by V code** (`ImGuiTextFilter`, `ImGuiListClipper`,
   `ImDrawListSplitter`, `ImGuiSelectionBasicStorage`, `ImGuiSelectionExternalStorage`,
   `ImFontGlyphRangesBuilder`, `ImGuiTextBuffer`, a V-created `ImGuiStorage`,
   `ImFontAtlas`, `ImDrawList` or `ImGuiStyle`): a V struct holding the pointer, created by `T.new(...)` (the cimgui constructor), freed by
   `free()` (the destructor; safe to call twice), with `raw()` for raw calls. This is
   `ListClipper`:

   A method that changes the object takes a `mut` receiver, one that only reads it a
   `&T` receiver, so that an immutable value cannot be changed through it:

   ```v
   pub struct TextFilter {
   mut:
   	ptr &C.ImGuiTextFilter
   }
   pub fn TextFilter.new(cfg TextFilterNewCfg) TextFilter { ... C.ImGuiTextFilter_ImGuiTextFilter(...) }
   pub fn (f &TextFilter) raw() &C.ImGuiTextFilter { return f.ptr }
   pub fn (f &TextFilter) pass_filter(text string) bool { ... }
   pub fn (mut f TextFilter) free() { if f.ptr != unsafe { nil } { C.ImGuiTextFilter_destroy(f.ptr) f.ptr = unsafe { nil } } }
   ```
3. **Plain values** (`ImVec2`, `ImVec4`, `ImColor`, `ImTextureRef`, `ImGuiStoragePair`,
   `ImGuiTextRange`, `ImGuiWindowClass`, `ImGuiPlatformImeData`, ...): a V struct with
   the same fields (`Vec2`, `Vec4`) or the C struct literal, with `.c()` / `T.from_c()`
   conversions where a V type exists. Their constructors and destructors are raw-only
   `literal`; useful operations become V functions (`Vec4.u32()`, `hex()`).

## Doc comments

Every public declaration (`pub fn`, `pub struct`, `pub enum`, `pub type`, `pub const`)
has a doc comment that starts with its name; `tests/repo_test.v` checks it. A function's
says what it does, the units and ranges that are not obvious, and what the return value
means: `// drag_float2 edits two floats by dragging; returns true when a value changed.`
Mention the Dear ImGui function when the V name is not its snake_case. An option
struct's says whose options it holds: `// DragFloatCfg holds the options of
drag_float() and drag_float2/3/4().` Option struct fields have a trailing comment when
the name is not enough.

## Raw-only functions

A public function may stay without a wrapper only for one of these reasons, given in
`coverage/raw_only/<group>.txt` as `cimgui_name  reason` (one per line, `#` comments):

| reason | when |
|---|---|
| `printf:<fn>` | variadic with a format string; `<fn>` (a wrapper) draws the same text unformatted |
| `va_list:<fn>` | takes a `va_list` (V cannot make one); `<fn>` does the same |
| `overload:<fn>` | another overload of the same C++ function is wrapped by `<fn>`, which does everything this one does |
| `template` | a C++ template (`ImVector<T>`) that cimgui does not instantiate in C |
| `owned` | constructor or destructor of a struct that only Dear ImGui creates and frees |
| `literal` | constructor or destructor of a value type V creates as a struct literal |
| `backend` | only for platform or renderer backends, which the host or C++ code provides |
| `deprecated` | kept by Dear ImGui for old code only |
| `other:<text>` | anything else, explained in `<text>` |

The tool checks them: `<fn>` must be a wrapper (and for `overload:` one that wraps
another overload of the same C++ function), `printf` must be variadic, `va_list` must
take one, `template` must be a template, `owned`/`literal` a constructor or destructor.
A function that is listed and also wrapped is an error. Prefer a wrapper: raw-only is
for functions that cannot or should not be called from V code.

## The defaults check

`tools/coverage` checks the rule of [Parameters](#parameters) for every C++ parameter
with a default (cimgui's and cimplot's `definitions.json` record the defaults). For
every call `C.<public function>(...)` in a hand-written file of `imgui` or
`imgui.plot`, it reads the argument of each defaulted parameter and follows it to what
the pub fn passes: a parameter of a private helper is followed to the arguments of
every call of the helper (up to the pub fns that call it), a local variable to its
declaration (`x := cfg.flags`; a `mut` variable that is changed anywhere after it,
also in a one-line `if` or match arm, with `++` or as a `mut` argument, counts as
computed). Then the argument is

- an **option** when it is a field of an `@[params]` struct parameter, maybe converted
  (`cfg.flags`, `cstr(cfg.format)`, `opt_cstr(cfg.id)`, `cfg.size.c()`,
  `i32(cfg.count)`, `opt_ptr(cfg.min, mut tmp)`, `voidptr(cfg.callback)`, and the
  module's helpers of `conv_helpers` in `tools/coverage/defaults.v`:
  `c_window_class(cfg.window_class)` (none is NULL), `tick_labels(cfg.labels, n)`
  (`[]` is NULL), `plot_offset(cfg.values_offset, n)` (0 is 0), and
  `cfg.flags | .callback_resize`, which compares `cfg.flags`), and the field's V
  default is the C++ default. A cast is a V type or a C type that the module declares
  (`C.ImVec2_c(x)`); any other `C.Name(x)` is a call, so its result is computed. Both are compared as values: `0`, `0.0f`,
  `false` and the zero value of a V field; `NULL`/`nullptr` and `nil`, `none` or `''`
  passed through `opt_cstr` (but `cstr('')` is `""`, not NULL); `"%.3f"` and
  `'%.3f'`; `FLT_MAX` and `max_f32`; `ImVec2(0,0)`, `ImVec4(1,1,1,1)`,
  `ImPlotPoint(1,1)` and `Vec2{}`, `Vec4{1, 1, 1, 1}`, `Point{1, 1}` (named fields
  in the struct's order, the others at their defaults: `Vec2{x: -flt_min}` is
  `ImVec2(-FLT_MIN,0)`); integers exactly (`0xFFFFFFFF` is `IM_COL32_WHITE`,
  `0xFFFFF000` is not), floats up to f32 rounding; `-FLT_MIN` and
  the module constant `flt_min`; enum and flag values (`ImGuiCond_Once`, `0` for a flag
  set) and the V enum value (`.once`, the enum's first value when there is no
  default); `IMPLOT_AUTO` and `axis_auto`/`colormap_auto`. A default-constructed C++
  struct (`ImPlotSpec()`) may also come from a method of the struct the option struct
  embeds (`cfg.item_spec(n, u32(cfg.flags))`: `Spec{}` is `ImPlotSpec()`, which
  `tests/plot_test.v` checks); its `flags` argument goes into `ImPlotSpec::Flags`, so
  it must itself be an option whose default is 0 (the item kind's flags, not a
  literal);
- accepted by a **rule**: `cend(s)` for a `*_end` string end whose default is NULL (V
  strings carry their length), and `&x` (also `voidptr(&x)`) of a local variable for an
  `out`/`out_*` pointer whose default is NULL (the wrapper returns the value);
- otherwise a **violation**: a parameter of the pub fn (`positional`), a literal or
  constant (`constant`, even when it is the C++ default), anything else (`computed`),
  or an option whose default differs (`wrong default`).

`make coverage` lists every argument that is not an option in the Defaults sections of
COVERAGE.md; `v run tools/coverage . --defaults` prints all of them, options included,
with what the check traced.

Fix a violation: make the parameter an option with the C++ default (convert in the
wrapper: `opt_ptr` turns a `?T` option into a pointer that is NULL for none,
`opt_cstr` a string into one that is NULL for `''`). Only an intended exception goes
into `coverage/defaults_allow.txt`, one per line, with a reason:

```
# cimgui_name  param  pub_fn  reason
igBegin        p_open  begin  no close button: begin_closable takes `open`
```

`pub_fn` is the wrapper's name as COVERAGE.md shows it (`begin`, `ListClipper.new`,
`C.ImDrawList.add_text`). `*` in `cimgui_name` or `pub_fn` matches any text (the
per-type instances of an ImPlot template: `ImPlot_PlotHistogram_*`; one reason for a
family: `igShow*Window p_open show_*_window`). Intended exceptions are:

- a function without `p_open` and its `_closable` twin (the exception of
  [Parameters](#parameters));
- a function that combines several calls and whose name says what it passes
  (`text_colored` pops the one colour it pushed, `set_next_window_fullscreen` places the
  window every frame); the single-call wrapper has the option;
- an option the wrapper converts with a helper the check cannot see through (the
  `FontConfig` of `add_font_*`; a new helper whose conversion is simple belongs in
  `conv_helpers` instead), or adjusts for safety or for a known bug, said in the
  reason;
- arguments the wrapper needs for its own work (the resize callback of `input_text`).

The check fails on a line that allows nothing (stale: the wrapper was fixed, renamed or
removed), on an unknown function, on a parameter without a C++ default, on a reason of
fewer than three words and on a duplicate.

## Tests

- Use `imgui.testing` (see README): `testing.Harness.new()`, `h.frame(ui)`, input
  helpers (`click_item`, `drag`, `press`, `type_text`, ...), `h.record(name)` and the
  layout checks `h.overlaps()` / `h.clipped()`.
- Every new `pub fn` is called by a test with an assertion about its effect (a value
  changed, an item was laid out at the expected size, a callback ran), not only
  called. Read-only queries are compared with what the test set up.
- Tests must pass headless (no display). Host features (OpenGL textures, platform
  windows) also get a case in `tests/host_test.v`, which skips without a display.
- Keep closures' state behind a reference (`mut p := &Probe{}`, `fn [mut p] (mut h testing.Harness) {...}`).
- A wrapper that refuses an argument Dear ImGui would assert on returns none or false
  where its signature allows, and panics with a message otherwise. A test process
  cannot survive a panic: run the misuse in a copy of the test binary, selected by an
  environment variable that `testsuite_begin()` checks, and assert its exit code and
  message (`tests/drawing_panics_test.v`, `tests/io_input_panics_test.v`,
  `tests/trees_lists_panics_test.v`; for `imgui.plot`, see below).
- A wrapper whose C++ function writes through a position, count or size it does not
  check (`ImDrawList::PrimWriteVtx`, `ImGuiInputTextCallbackData::InsertChars`,
  `ImGuiTextBuffer::resize`) checks it, so that safe V code cannot write outside a
  buffer.
- A string that Dear ImGui keeps after the call (see Strings) gets a test that runs
  `gc_collect()` and allocates before it reads the string back
  (`test_set_ini_filename_keeps_its_own_copy`).
- Tests that need a system font get it from `testing.system_font()`, which fails
  instead of skipping when `VIMGUI_REQUIRE_FONTS=1` (CI); prefer Dear ImGui's own fonts
  in `build/cimgui/imgui/misc/fonts`.

## ImPlot (`imgui.plot`)

The same rules apply to module `imgui.plot`, with these differences:

- Code goes into `plot/*.v` (module `plot`, one file per area as above); the generated
  raw binding is `plot/gen_*.v`. Tests go into `tests/plot_*_test.v` and call wrappers
  as `plot.name(...)`, `plot.Type.name(...)` or `value.method(...)`.
- Every ImPlot function (`implot.h`, as cimplot lists it) belongs to group `plot`
  (thresholds in `coverage/groups/plot.txt`, raw-only entries in
  `coverage/raw_only/plot.txt`) unless another group's file lists it.
- Names drop `ImPlot` instead of `ImGui`: types (`ImPlotPoint` -> `Point`), enums
  (`ImPlotAxisFlags_` -> `plot.AxisFlags`, `ImAxis_` -> `plot.Axis`) and functions
  (`ImPlot::BeginPlot` -> `plot.begin_plot`).
- The per-type instances of a template (`ImPlot_PlotLine_FloatPtrInt`, `_doublePtrInt`,
  `_S32PtrInt`, ...) are overloads of one C++ function. A generic V function that calls
  the instance of its element type (`$if T is f32 { C.ImPlot_PlotLine_FloatPtrInt(...) }`)
  wraps every instance it names; instances left out are raw-only `overload:<fn>`.
- ImPlot needs its own context (`plot.create_context()`) next to Dear ImGui's.
- Item functions (`PlotLine`, ...) keep `plot_` (`plot.plot_line`). Overloads that take
  `(values, ...)` get the plain name, those that take `(xs, ys, ...)` the suffix `_xy`
  (`plot_line_xy`); other data shapes are named after what they take
  (`plot_shaded_between`: two lines, `plot_error_bars_neg_pos`). The `G` (getter)
  functions keep it (`plot_line_g`), and cimplot's `G_LJ` variants are raw-only
  `overload:`. `PlotHistogram2D` is `plot_histogram_2d`. Overloads on `double` get
  `_f64` (`plot_to_pixels_f64`), like `_Float` -> `_f32`.
- The other overload suffixes of `imgui.plot`:

  | cimplot overload | V |
  |---|---|
  | `Annotation_Bool`, `TagX_Bool`, `TagY_Bool` (the value, formatted like the axis) | plain name (`annotation`, `tag_x`, `tag_y`) |
  | `Annotation_Str`, `TagX_Str`, `TagY_Str` (printf-style) | `_text` (`annotation_text`, `tag_x_text`, `tag_y_text`): called with the constant format `"%.*s"`; their `V` variants are raw-only `va_list:` |
  | `SetupAxisTicks_doublePtr` (tick values) | plain name (`setup_axis_ticks`) |
  | `SetupAxisTicks_double` (min, max and a count) | `_range` (`setup_axis_ticks_range`) |
  | `SetupAxisFormat_Str`, `PlotPieChart_*Str` (a format string) | plain name (`setup_axis_format`, `plot_pie_chart`) |
  | `SetupAxisFormat_PlotFormatter`, `PlotPieChart_*PlotFormatter` (an `ImPlotFormatter`) | `_formatter` (`setup_axis_format_formatter`, `plot_pie_chart_formatter`) |
  | `SetupAxisScale_PlotScale` (a built-in scale) | plain name (`setup_axis_scale`) |
  | `SetupAxisScale_PlotTransform` (two `ImPlotTransform`s) | `_transform` (`setup_axis_scale_transform`) |
  | `PushColormap_PlotColormap` | plain name (`push_colormap`) |
  | `PushColormap_Str` (a colormap name) | `_by_name` (`push_colormap_by_name`), as for window names |
  | `_Vec4`, `_U32`, `_Int` (`PushStyleColor`, `ItemIcon`, `PushStyleVar`, ...) | as in the table above |
- The option struct of an item function embeds `Spec` (`ImPlotSpec`: style, offset,
  stride, `item_flags`) and adds the C++ function's defaulted parameters and a `flags`
  field of the item's own flags enum (`LineFlags`, `BarsFlags`, ...), which is combined
  with `Spec.item_flags`. Pass the spec with `cfg.item_spec(n, u32(cfg.flags))`, which
  checks that its per-point arrays cover the `n` points; compute `n` with
  `item_count()`, so that a stride never makes ImPlot read past a slice. Some items
  hand their Spec on to an inner item over other data (`PlotHistogram` draws its bins
  with `PlotBars`, `PlotBarGroups` calls `PlotBars` at `&values[i * group_count]`
  for each item): check what that inner call reads too, or give ImPlot contiguous data
  (`plot_histogram` gathers strided values first).
- A NULL format string does not always mean "no labels": `PlotPieChart` passes it to
  `snprintf`. Test the `''` of every optional format.
- Argument checks that panic cannot be tested in a test process: add a case to
  `tests/plot_checks/main.v` (a program run once per case) and to
  `tests/plot_checks_test.v`, which checks its exit code and panic message.
- Callbacks (`Getter`, `Formatter`, `Transform`) go to C through `fn_ptr(f)`: V drops a
  `voidptr(f)` cast, and gcc rejects `plot.Point` as the return type of an
  `ImPlotGetter`.
- `plot/items.v` repeats one dispatch per element type in every function; keep its
  branches in the same order (`f32`, `f64`, `i8`, `u8`, `i16`, `u16`, `i32`, `u32`,
  `i64`, `u64`, `int`) and add a type to all of them, and to `tests/plot_items_test.v`.

## Style

- `v fmt -w` every V file you write (the generated `gen_*` files come formatted from the
  generator; never edit them, change `tools/gen` and run `make gen`).
- gcc must not warn about this module's code (`make test-strict` checks it).
- The code must work with both [supported V versions](README.md#supported-v-versions)
  (the pinned one and master) without version checks; where one is unavoidable, use
  `$if` with a comment that says which V needs it.
- Commit messages: imperative, one logical change per commit.

## Releases

A release is an annotated tag `v<version>` on a commit of `main` whose `v.mod` has that
version; [`release.yml`](.github/workflows/release.yml) publishes the prebuilt packages
for it. v0.1.0 was made this way:

1. Set `version` in `v.mod` to the new version. Leave README.md's install commands at
   the current release for now: the new tag does not exist yet, and `git clone
   --branch` with it would fail.
2. Push to `main` and wait until CI (`ci.yml`) and the Release dry run (`release.yml`,
   which builds and tests the three packages on every push) are green for that commit.
3. Tag that commit and push the tag:
   `git tag -a vX.Y.Z <commit> -m 'v-imgui X.Y.Z'` and `git push origin vX.Y.Z`.
4. `release.yml` runs for the tag: it fails unless the tag is `v` and the version in
   `v.mod`, builds and tests the packages again, attests their build provenance and
   creates the GitHub release with the three packages and `SHA256SUMS`. CI runs for the
   tag too.
5. Once the release is published, point README.md at it and push that to `main`:
   `grep -nF 'v<previous version>' README.md` finds every mention. Change the
   "The current release is ..." sentence of Install (its link and the `--branch`
   it names), the install commands (`git clone --branch`, `v install ...@`) and the
   CI example's `ref:`; Next steps tells the history and may name the old release as
   well as the new one. README.md is not part of the source fingerprint, so this
   commit still uses the new release's packages.

Which commits use a release's packages follows from `scripts/prebuilt.sh install`: it
downloads the packages of the version in `v.mod` (from
`https://github.com/MartenH/v-imgui/releases/download/v<version>`) and uses one only
when its source fingerprint, the SHA-256 of `native.mk`, `scripts/fetch_*.sh` and every
file of `c/`, is that of the checkout.

- A change that touches none of these files (V code, tests, docs) keeps using the
  packages of the current release.
- A change to one of them (a compiler flag, a pin, a file of `c/`, including the ones
  `make gen` writes there) without a new version makes the packages of the version in
  `v.mod` mismatch: `make` builds from source on that commit and every later one
  (`VIMGUI_PREBUILT=1` fails) until a release of a new version publishes packages that
  match. Release soon after such a change, with a version bump.
- A new version in `v.mod` has no packages until its tag is pushed and `release.yml`
  has published them; until then `make` cannot fetch them and builds from source.
