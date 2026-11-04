// Package imgui: Dear ImGui (docking branch) for V.
//
// - gen_*.v: the raw binding, generated from cimgui by tools/gen. Every cimgui function
//   is declared as `fn C.igXxx(...)`, every struct as `C.ImGuiXxx`; every enum is a V
//   enum without the `ImGui` prefix (`WindowFlags`, `Col`, `Key`, ...).
// - widgets.v, text.v, ...: the idiomatic layer (V strings, Vec2/Vec4, mut out-params).
// - host.c.v: a GLFW + OpenGL 3 window host with an event-driven frame loop.
//
// The native library (build/libvimgui.a) is built by `make` in the module directory.
module imgui

#flag -I@VMODROOT/c
#flag -I@VMODROOT/build/cimgui
#flag linux @VMODROOT/build/libvimgui.a
#flag linux -lglfw -lGL -lfreetype -lstdc++ -lm
#include "vimgui.h"
