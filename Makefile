# v-imgui native build, code generation and tests.
#
#   make          fetch the pinned cimgui + Dear ImGui and build build/libvimgui.a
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
BACKEND_SRC := $(IMGUI)/backends/imgui_impl_glfw.cpp $(IMGUI)/backends/imgui_impl_opengl3.cpp
VIMGUI_SRC :=
SRC := $(IMGUI_SRC) $(CIMGUI_SRC_FILES) $(BACKEND_SRC) $(VIMGUI_SRC)
OBJS := $(addprefix $(OBJ)/,$(notdir $(SRC:.cpp=.o)))

vpath %.cpp $(IMGUI) $(IMGUI)/misc/freetype $(IMGUI)/backends $(CIMGUI) c

.PHONY: all fetch clean distclean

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

clean:
	rm -rf $(OBJ) $(LIB)

distclean:
	rm -rf $(BUILD)
