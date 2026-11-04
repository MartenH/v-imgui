# Third-party notices

v-imgui itself is MIT licensed (see `LICENSE`). This repository vendors no
third-party code. `make` downloads the following into `build/` and compiles them into
`build/libvimgui.a` (Dear ImGui, cimgui) and `build/libvimplot.a` (ImPlot, cimplot).
Programs that use the module link `libvimgui.a` statically, and programs that import
`imgui.plot` also `libvimplot.a`.

| component | version | licence | copyright |
|-----------|---------|---------|-----------|
| [Dear ImGui](https://github.com/ocornut/imgui) | 1.92.8 docking (`b61e563`) | MIT | Omar Cornut |
| [cimgui](https://github.com/cimgui/cimgui) | `053280d` | MIT | Stephan Dilly |
| stb_truetype, stb_rect_pack, stb_textedit (inside Dear ImGui) | as shipped with Dear ImGui | MIT or public domain | Sean Barrett |
| [ImPlot](https://github.com/epezent/implot) | 1.1 WIP (`1351ab2`) | MIT | Evan Pezent |
| [cimplot](https://github.com/cimgui/cimplot) | `999ce3e` | MIT | Victor Bombí |

The host's image loading (`app.load_texture`, `host_textures.c.v`) uses V's `stbi`
module, which compiles [stb_image](https://github.com/nothings/stb) (MIT or public
domain, Sean Barrett) from V's own `thirdparty/` directory into programs that use it.

The generated files (`gen_*.v`, `c/vimgui_layout.cpp`, `c/vimgui_bitfields.h`,
`tests/gen_*_test.v`) are derived from cimgui's description of the Dear ImGui API, and
`plot/gen_*.v`, `c/vimplot_*` and `tests/gen_plot_*_test.v` from cimplot's description
of the ImPlot API.

Programs that use the module also link these system libraries dynamically:

| component | licence |
|-----------|---------|
| [FreeType](https://freetype.org) | FreeType License (FTL) or GPLv2, at your choice |
| [GLFW](https://www.glfw.org) | zlib |
| OpenGL (Mesa or the GPU vendor's driver) | the driver's licence |

When you distribute a program built with v-imgui, include the MIT notices of Dear ImGui
and cimgui (`build/cimgui/imgui/LICENSE.txt`, `build/cimgui/LICENSE`), and if it imports
`imgui.plot`, those of ImPlot and cimplot (`build/cimplot/implot/LICENSE`,
`build/cimplot/LICENSE`). Include FreeType's
notice too if you ship its library, as the FTL requires.
