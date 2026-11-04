# v-imgui

[Dear ImGui](https://github.com/ocornut/imgui) (docking branch) and
[ImPlot](https://github.com/epezent/implot) for V.

Status: just started. Nothing works yet.

The plan:

- **The whole API, generated.** The binding is generated from
  [cimgui](https://github.com/cimgui/cimgui)'s JSON description of a pinned ImGui.
  - It declares the real C types (`struct C.ImGuiIO`) and functions (`fn C.igButton`).
    V therefore uses the C compiler's layout of every struct, and gcc checks every
    call against `cimgui.h`.
  - Upgrading ImGui means regenerating, not editing a hand-written copy.
- **An idiomatic layer** on top: V strings, option structs with ImGui's defaults, and
  stable names in place of cimgui's overload suffixes. It grows with what its users
  need.
- **A host:** a GLFW + OpenGL 3 window with an event-driven loop (low idle CPU), a
  thread-safe `wake()`, and FreeType fonts.

Linux is the supported platform. Windows (mingw) builds are kept working for users
that ship on Windows.

The module is named `imgui`, so clone it as `imgui` into a module path:

```sh
git clone https://github.com/MartenH/v-imgui ~/.vmodules/imgui
```

## License

MIT. Dear ImGui, cimgui, ImPlot and cimplot are MIT licensed too. The licences of
vendored or downloaded third-party code will be listed in `THIRD_PARTY_NOTICES.md`.
