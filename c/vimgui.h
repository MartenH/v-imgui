// vimgui.h - the C view of Dear ImGui that the V module compiles against.
// It is cimgui.h (+ the GLFW/OpenGL 3 part of cimgui_impl.h) in plain C mode, with
// the shared configuration from vimgui_config.h, plus the generated bit-field
// accessors.
#ifndef VIMGUI_H
#define VIMGUI_H

#include "vimgui_config.h"

#ifndef CIMGUI_DEFINE_ENUMS_AND_STRUCTS
#define CIMGUI_DEFINE_ENUMS_AND_STRUCTS
#endif
#ifndef CIMGUI_USE_GLFW
#define CIMGUI_USE_GLFW
#endif
#ifndef CIMGUI_USE_OPENGL3
#define CIMGUI_USE_OPENGL3
#endif

#include "cimgui.h"
#include "cimgui_impl.h"
#include "vimgui_bitfields.h"

#endif // VIMGUI_H
