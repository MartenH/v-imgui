# Third-party notices

v-imgui itself is MIT licensed (see `LICENSE`). This repository vendors no
third-party code. `make` downloads the following into `build/` and compiles them into
`build/libvimgui.a`, and programs that use the module link that library statically.

| component | version | licence | copyright |
|-----------|---------|---------|-----------|
| [Dear ImGui](https://github.com/ocornut/imgui) | 1.92.8 docking (`b61e563`) | MIT | Omar Cornut |
| [cimgui](https://github.com/cimgui/cimgui) | `053280d` | MIT | Stephan Dilly |
| stb_truetype, stb_rect_pack, stb_textedit (inside Dear ImGui) | as shipped with Dear ImGui | MIT or public domain | Sean Barrett |

The generated files (`gen_*.v`, `c/vimgui_layout.cpp`, `c/vimgui_bitfields.h`,
`tests/gen_*_test.v`) are derived from cimgui's description of the Dear ImGui API.

Programs that use the module also link these system libraries dynamically:

| component | licence |
|-----------|---------|
| [FreeType](https://freetype.org) | FreeType License (FTL) or GPLv2, at your choice |
| [GLFW](https://www.glfw.org) | zlib |
| OpenGL (Mesa or the GPU vendor's driver) | the driver's licence |

When you distribute a program built with v-imgui, include the MIT notices of Dear ImGui
and cimgui (`build/cimgui/imgui/LICENSE.txt`, `build/cimgui/LICENSE`). Include FreeType's
notice too if you ship its library, as the FTL requires.
