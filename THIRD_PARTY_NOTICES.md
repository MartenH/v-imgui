# Third-party notices

v-imgui itself is MIT licensed (see `LICENSE`). This repository vendors no
third-party code. `make native` downloads the following into `build/` and compiles
them into `build/libvimgui.a` (Dear ImGui, cimgui) and `build/libvimplot.a` (ImPlot,
cimplot), and on Windows and macOS also `build/libglfw3.a` (GLFW) and
`build/libfreetype.a` (FreeType). The prebuilt packages of a release
(`vimgui-<version>-<platform>.tar.gz`) contain the same libraries, built from the same
sources, with these licences in their `licenses/` directory. Programs that use the
module link these libraries statically; programs that import `imgui.plot` also
`libvimplot.a`.

| component | version | licence | copyright | in |
|-----------|---------|---------|-----------|----|
| [Dear ImGui](https://github.com/ocornut/imgui) | 1.92.8 docking (`b61e563`) | MIT | Omar Cornut | every platform |
| [cimgui](https://github.com/cimgui/cimgui) | `053280d` | MIT | Stephan Dilly | every platform |
| stb_truetype, stb_rect_pack, stb_textedit (inside Dear ImGui) | as shipped with Dear ImGui | MIT or public domain | Sean Barrett | every platform |
| [ImPlot](https://github.com/epezent/implot) | 1.1 WIP (`1351ab2`) | MIT | Evan Pezent | every platform |
| [cimplot](https://github.com/cimgui/cimplot) | `999ce3e` | MIT | Victor Bombí | every platform |
| [GLFW](https://www.glfw.org) | 3.5.1 (`d9d6f0f`) | zlib | Marcus Geelnard, Camilla Löwy | Windows, macOS |
| [FreeType](https://freetype.org) | 2.14.3 (`0a0221a`) | FreeType License (FTL), chosen from its FTL/GPLv2 dual licence | The FreeType Project | Windows, macOS |
| zlib (FreeType's copy in `src/gzip`, for WOFF fonts) | as shipped with FreeType | zlib | Jean-loup Gailly, Mark Adler | Windows, macOS |

The bundled FreeType is built with FreeType's default options and only the modules
listed in `c/vimgui_ftmodule.h` (TrueType, CFF, Type 1, CID, Type 42, the hinters and
renderers); its BDF and PCF drivers, which carry licences of their own, are not
included.

**FreeType's credit requirement.** The FreeType License requires every program that
contains FreeType to say so in its documentation. A program built with v-imgui on
Windows or macOS contains FreeType; include a credit such as the one the FTL suggests:

> Portions of this software are copyright © 2026 The FreeType Project
> (https://freetype.org). All rights reserved.

The host's image loading (`app.load_texture`, `host_textures.c.v`) uses V's `stbi`
module, which compiles [stb_image](https://github.com/nothings/stb) (MIT or public
domain, Sean Barrett) from V's own `thirdparty/` directory into programs that use it.

The generated files (`gen_*.v`, `c/vimgui_layout.cpp`, `c/vimgui_bitfields.h`,
`tests/gen_*_test.v`) are derived from cimgui's description of the Dear ImGui API, and
`plot/gen_*.v`, `c/vimplot_*` and `tests/gen_plot_*_test.v` from cimplot's description
of the ImPlot API.

On Linux, programs that use the module link these system libraries dynamically:

| component | licence |
|-----------|---------|
| [FreeType](https://freetype.org) | FreeType License (FTL) or GPLv2, at your choice |
| [GLFW](https://www.glfw.org) | zlib |
| OpenGL (Mesa or the GPU vendor's driver) | the driver's licence |

On Windows a program links the C and C++ runtime of MinGW-w64 gcc: libgcc and libstdc++
statically (GPLv3 with the GCC Runtime Library Exception, which allows this for any
program compiled by gcc), the UCRT and the Windows system libraries (`opengl32`, `gdi32`,
...) dynamically. On macOS it links the system's libc++ and frameworks.

When you distribute a program built with v-imgui, include the MIT notices of Dear ImGui
and cimgui (`build/cimgui/imgui/LICENSE.txt`, `build/cimgui/LICENSE`; in a prebuilt
package `licenses/dear-imgui.txt`, `licenses/cimgui.txt`), and if it imports
`imgui.plot`, those of ImPlot and cimplot (`licenses/implot.txt`,
`licenses/cimplot.txt`). On Windows and macOS also include GLFW's notice
(`licenses/glfw.txt`, as the zlib licence asks of source distributions and
appreciates elsewhere) and the FreeType credit above (`licenses/freetype-FTL.txt`). On
Linux include FreeType's notice too if you ship its library.
