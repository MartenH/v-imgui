# v-imgui native build, code generation and tests.
#
#   make          fetch the pinned cimgui + Dear ImGui and build build/libvimgui.a
#   make gen      regenerate the raw binding from cimgui's JSON (deterministic)
#   make test     run the V tests (strict binding check, headless frames, host smoke test)
#   make examples build the examples into build/
#   make clean    remove build/ objects and the library (keeps the cimgui checkout)
#
# Every C++ file is compiled with the same flags, and the Dear ImGui configuration
# lives in c/vimgui_config.h only: imgui aborts at startup when translation units
# disagree about it ("Mismatched struct layout").

V        ?= v
VFLAGS   ?= -cc gcc
CXX      ?= g++
BUILD    := build
CIMGUI   := $(BUILD)/cimgui
IMGUI    := $(CIMGUI)/imgui
OBJ      := $(BUILD)/obj
LIB      := $(BUILD)/libvimgui.a

FT_CFLAGS := $(shell pkg-config --cflags freetype2 2>/dev/null || echo -I/usr/include/freetype2)
GLFW_CFLAGS := $(shell pkg-config --cflags glfw3 2>/dev/null)

CPPFLAGS := -Ic -I$(CIMGUI) -I$(IMGUI) -I$(IMGUI)/backends \
	-DIMGUI_USER_CONFIG='"vimgui_config.h"' $(FT_CFLAGS) $(GLFW_CFLAGS)
CXXFLAGS ?= -O2
CXXFLAGS += -fPIC -fno-threadsafe-statics -fno-exceptions -fno-rtti

# Dear ImGui core, the FreeType font loader, the cimgui C API and the backends.
# Adding cimplot later means adding its sources here (same CPPFLAGS).
IMGUI_SRC := $(IMGUI)/imgui.cpp $(IMGUI)/imgui_draw.cpp $(IMGUI)/imgui_tables.cpp \
	$(IMGUI)/imgui_widgets.cpp $(IMGUI)/imgui_demo.cpp \
	$(IMGUI)/misc/freetype/imgui_freetype.cpp
CIMGUI_SRC_FILES := $(CIMGUI)/cimgui.cpp
BACKEND_SRC := $(IMGUI)/backends/imgui_impl_glfw.cpp $(IMGUI)/backends/imgui_impl_opengl3.cpp \
	$(IMGUI)/backends/imgui_impl_null.cpp
VIMGUI_SRC := c/vimgui_layout.cpp c/vimgui_narrow.cpp c/vimgui_host.cpp
SRC := $(IMGUI_SRC) $(CIMGUI_SRC_FILES) $(BACKEND_SRC) $(VIMGUI_SRC)
OBJS := $(addprefix $(OBJ)/,$(notdir $(SRC:.cpp=.o)))

vpath %.cpp $(IMGUI) $(IMGUI)/misc/freetype $(IMGUI)/backends $(CIMGUI) c

.PHONY: all fetch gen test test-strict examples clean distclean

all: $(LIB)

fetch: $(CIMGUI)/.fetched

$(CIMGUI)/.fetched: scripts/fetch_cimgui.sh
	./scripts/fetch_cimgui.sh
	touch $@

$(SRC): | $(CIMGUI)/.fetched

$(OBJ)/%.o: %.cpp c/vimgui_config.h $(CIMGUI)/.fetched | $(OBJ)
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) -c $< -o $@

$(OBJ):
	mkdir -p $@

$(LIB): $(OBJS)
	rm -f $@
	ar rcs $@ $(OBJS)
	@echo "built $@"

# V runs with a private module path whose only entry is this checkout (as `imgui`),
# so the tests and examples use this copy even if another one is in ~/.vmodules.
VMODS    := $(BUILD)/vmodules
VENV     := VMODULES=$(abspath $(VMODS)) V_MACOS_V3_NO_FALLBACK=1
STRICT_CFLAGS := -Werror=incompatible-pointer-types -Werror=int-conversion

$(VMODS)/imgui:
	mkdir -p $(VMODS)
	ln -sfn $(CURDIR) $@

# Regenerate the raw binding (gen_*.v, c/vimgui_bitfields.h, c/vimgui_narrow.{h,cpp},
# c/vimgui_unconst.h, c/vimgui_layout.cpp, c/vimgui_typecheck.h, tests/gen_*_test.v)
# from build/cimgui/generator/output/*.json. Files whose content is unchanged are not
# rewritten (tests/gen_tool_test.v checks this).
gen: $(CIMGUI)/.fetched
	V_MACOS_V3_NO_FALLBACK=1 $(V) $(VFLAGS) run tools/gen .

# The strict binding check: every generated declaration is used with typed arguments
# and compiled by gcc with -Wall -Wextra and pointer/integer mismatches as errors; the
# scalar types (which C converts silently) are compared with c/vimgui_typecheck.h.
test-strict: $(LIB) $(VMODS)/imgui
	$(VENV) $(V) $(VFLAGS) -gc none -cstrict -cflags '$(STRICT_CFLAGS)' test tests/gen_binding_test.v

test: test-strict
	$(VENV) $(V) $(VFLAGS) test $(filter-out tests/gen_binding_test.v,$(wildcard tests/*_test.v))

examples: $(LIB) $(VMODS)/imgui
	$(VENV) $(V) $(VFLAGS) -o $(BUILD)/hello examples/hello
	$(VENV) $(V) $(VFLAGS) -o $(BUILD)/demo examples/demo

clean:
	rm -rf $(OBJ) $(LIB) $(BUILD)/hello $(BUILD)/demo

distclean:
	rm -rf $(BUILD)
