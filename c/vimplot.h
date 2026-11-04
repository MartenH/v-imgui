// vimplot.h - the C view of ImPlot that module imgui.plot compiles against.
// It is vimgui.h (Dear ImGui, see there) followed by cimplot.h in plain C mode, plus the
// generated field accessors and the redirects of the functions that use a narrow enum
// (vimplot_narrow.h) or return a pointer to const (vimplot_unconst.h).
// ImPlot is built with the same Dear ImGui configuration (vimgui_config.h) as the rest.
#ifndef VIMPLOT_H
#define VIMPLOT_H

#include "vimgui.h"
#include "cimplot.h"
#include "vimplot_bitfields.h"
#include "vimplot_narrow.h"

// Last: its macros rename the const-returning functions declared above.
#include "vimplot_unconst.h"

#endif // VIMPLOT_H
