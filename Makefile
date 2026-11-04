# v-imgui native build, code generation and tests.
#
#   make          fetch the pinned cimgui + Dear ImGui and cimplot + ImPlot, and build
#                 build/libvimgui.a (Dear ImGui) and build/libvimplot.a (ImPlot)
#   make gen      regenerate the raw bindings from cimgui's and cimplot's JSON (deterministic)
#   make test     run the V tests (strict binding check, coverage, no V warnings, headless frames,
#                 host smoke test)
#   make coverage measure the public API coverage and write COVERAGE.md (deterministic)
#   make examples build the examples into build/
#   make fmt-check  check that the hand-written V files are formatted (v fmt -verify)
#   make clean    remove build/ objects and the library (keeps the cimgui checkout)
#
# Every C++ file (ImPlot's included) is compiled with the same flags, and the Dear ImGui
# configuration lives in c/vimgui_config.h only: imgui aborts at startup when
# translation units disagree about it ("Mismatched struct layout").
#
# ImPlot is a second library, build/libvimplot.a, that only module imgui.plot links:
# a program that does not import imgui.plot links nothing of it.

V        ?= v
VFLAGS   ?= -cc gcc
CXX      ?= g++
BUILD    := build
CIMGUI   := $(BUILD)/cimgui
IMGUI    := $(CIMGUI)/imgui
OBJ      := $(BUILD)/obj
LIB      := $(BUILD)/libvimgui.a
CIMPLOT  := $(BUILD)/cimplot
IMPLOT   := $(CIMPLOT)/implot
PLOT_LIB := $(BUILD)/libvimplot.a

FT_CFLAGS := $(shell pkg-config --cflags freetype2 2>/dev/null || echo -I/usr/include/freetype2)
GLFW_CFLAGS := $(shell pkg-config --cflags glfw3 2>/dev/null)

CPPFLAGS := -Ic -I$(CIMGUI) -I$(IMGUI) -I$(IMGUI)/backends -I$(CIMPLOT) -I$(IMPLOT) \
	-DIMGUI_USER_CONFIG='"vimgui_config.h"' $(FT_CFLAGS) $(GLFW_CFLAGS)
CXXFLAGS ?= -O2
CXXFLAGS += -fPIC -fno-threadsafe-statics -fno-exceptions -fno-rtti

# Dear ImGui core, the FreeType font loader, the cimgui C API and the backends.
IMGUI_SRC := $(IMGUI)/imgui.cpp $(IMGUI)/imgui_draw.cpp $(IMGUI)/imgui_tables.cpp \
	$(IMGUI)/imgui_widgets.cpp $(IMGUI)/imgui_demo.cpp \
	$(IMGUI)/misc/freetype/imgui_freetype.cpp
CIMGUI_SRC_FILES := $(CIMGUI)/cimgui.cpp
BACKEND_SRC := $(IMGUI)/backends/imgui_impl_glfw.cpp $(IMGUI)/backends/imgui_impl_opengl3.cpp \
	$(IMGUI)/backends/imgui_impl_null.cpp
VIMGUI_SRC := c/vimgui_layout.cpp c/vimgui_narrow.cpp c/vimgui_host.cpp
SRC := $(IMGUI_SRC) $(CIMGUI_SRC_FILES) $(BACKEND_SRC) $(VIMGUI_SRC)
OBJS := $(addprefix $(OBJ)/,$(notdir $(SRC:.cpp=.o)))

# ImPlot, the cimplot C API and the generated helpers of module imgui.plot (same flags).
PLOT_SRC := $(CIMPLOT)/cimplot.cpp $(IMPLOT)/implot.cpp $(IMPLOT)/implot_items.cpp \
	$(IMPLOT)/implot_demo.cpp c/vimplot_layout.cpp c/vimplot_narrow.cpp
PLOT_OBJS := $(addprefix $(OBJ)/,$(notdir $(PLOT_SRC:.cpp=.o)))

vpath %.cpp $(IMGUI) $(IMGUI)/misc/freetype $(IMGUI)/backends $(CIMGUI) $(CIMPLOT) $(IMPLOT) c

.PHONY: all fetch gen coverage test test-strict examples fmt-check fmt-files clean distclean

all: $(LIB) $(PLOT_LIB)

fetch: $(CIMGUI)/.fetched $(CIMPLOT)/.fetched

$(CIMGUI)/.fetched: scripts/fetch_cimgui.sh
	./scripts/fetch_cimgui.sh
	touch $@

$(CIMPLOT)/.fetched: scripts/fetch_cimplot.sh
	./scripts/fetch_cimplot.sh
	touch $@

$(SRC): | $(CIMGUI)/.fetched
$(PLOT_SRC): | $(CIMGUI)/.fetched $(CIMPLOT)/.fetched

$(OBJ)/%.o: %.cpp c/vimgui_config.h $(CIMGUI)/.fetched | $(OBJ)
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) -c $< -o $@

$(PLOT_OBJS): $(CIMPLOT)/.fetched

$(OBJ):
	mkdir -p $@

$(LIB): $(OBJS)
	rm -f $@
	ar rcs $@ $(OBJS)
	@echo "built $@"

$(PLOT_LIB): $(PLOT_OBJS)
	rm -f $@
	ar rcs $@ $(PLOT_OBJS)
	@echo "built $@"

# V runs with a private module path whose only entry is this checkout (as `imgui`),
# so the tests and examples use this copy even if another one is in ~/.vmodules.
VMODS    := $(BUILD)/vmodules
VENV     := VMODULES=$(abspath $(VMODS)) V_MACOS_V3_NO_FALLBACK=1
STRICT_CFLAGS := -Werror=incompatible-pointer-types -Werror=int-conversion
# C functions that come from this module or the binding tests, for check_c_warnings.sh:
# imgui__* and plot__* (functions and methods of imgui and imgui.plot: V names a
# submodule's functions after its last part), static methods (V hex-encodes their
# names; 696d6775692e is "imgui.", 706c6f742e "plot.") and the functions of
# tests/gen_binding_test.v and tests/gen_plot_binding_test.v.
OWN_C_FUNCS := ^(imgui__|plot__|__v3_internal_symbol_static_(696d6775692e|706c6f742e)|call_every_|read_fields_|read_every_field|v_scalar_types|test_)

$(VMODS)/imgui:
	mkdir -p $(VMODS)
	ln -sfn $(CURDIR) $@

# Regenerate the raw bindings (gen_*.v, c/vimgui_bitfields.h, c/vimgui_narrow.{h,cpp},
# c/vimgui_unconst.h, c/vimgui_layout.cpp, c/vimgui_typecheck.h, tests/gen_*_test.v)
# from build/cimgui/generator/output/*.json, and the ImPlot ones (plot/gen_*.v,
# c/vimplot_*, tests/gen_plot_*_test.v) from build/cimplot/generator/output/*.json.
# Files whose content is unchanged are not rewritten (tests/gen_tool_test.v checks this).
gen: $(CIMGUI)/.fetched $(CIMPLOT)/.fetched
	V_MACOS_V3_NO_FALLBACK=1 $(V) $(VFLAGS) run tools/gen .

# Which public Dear ImGui functions the idiomatic layer wraps, which are raw-only (with a
# reason) and which are missing, which wrappers the tests call, and whether every C++
# parameter with a default is an option with that default: writes COVERAGE.md (only
# when it changed) and fails when coverage/ is invalid, a group is over its thresholds
# or an argument breaks the defaults rule without an entry in
# coverage/defaults_allow.txt. See CONTRIBUTING.md; tests/coverage_test.v checks the
# committed report.
coverage: $(CIMGUI)/.fetched $(CIMPLOT)/.fetched
	V_MACOS_V3_NO_FALLBACK=1 $(V) $(VFLAGS) run tools/coverage .

# The strict binding check: every generated declaration is used with typed arguments
# and compiled by gcc with -Wall -Wextra and pointer/integer mismatches as errors; the
# scalar types (which C converts silently) are compared with c/vimgui_typecheck.h
# (c/vimplot_typecheck.h for ImPlot).
# Then all of the module (-no-skip-unused, through the demo) is compiled the same way,
# and imgui.plot through examples/plot and, for every element type of its generic plot
# items, tests/plot_items_test.v.
# gcc must not warn about anything in this module's code or headers (V's own runtime
# has warnings of its own, so -Werror cannot be used for the rest).
test-strict: $(LIB) $(PLOT_LIB) $(VMODS)/imgui
	$(VENV) $(V) $(VFLAGS) -gc none -cstrict -show-c-output -cflags '$(STRICT_CFLAGS)' \
		test tests/gen_binding_test.v > $(BUILD)/strict-binding.log 2>&1 \
		|| { cat $(BUILD)/strict-binding.log; exit 1; }
	@tail -n 1 $(BUILD)/strict-binding.log
	./scripts/check_c_warnings.sh $(BUILD)/strict-binding.log '$(OWN_C_FUNCS)'
	$(VENV) $(V) $(VFLAGS) -gc none -cstrict -show-c-output -cflags '$(STRICT_CFLAGS)' \
		test tests/gen_plot_binding_test.v > $(BUILD)/strict-plot-binding.log 2>&1 \
		|| { cat $(BUILD)/strict-plot-binding.log; exit 1; }
	@tail -n 1 $(BUILD)/strict-plot-binding.log
	./scripts/check_c_warnings.sh $(BUILD)/strict-plot-binding.log '$(OWN_C_FUNCS)'
	$(VENV) $(V) $(VFLAGS) -cstrict -no-skip-unused -show-c-output \
		-cflags '-Wincompatible-pointer-types -Wint-conversion' -o $(BUILD)/demo-strict examples/demo \
		> $(BUILD)/strict-module.log 2>&1 || { cat $(BUILD)/strict-module.log; exit 1; }
	./scripts/check_c_warnings.sh $(BUILD)/strict-module.log '$(OWN_C_FUNCS)'
	$(VENV) $(V) $(VFLAGS) -cstrict -no-skip-unused -show-c-output \
		-cflags '-Wincompatible-pointer-types -Wint-conversion' -o $(BUILD)/plot-strict examples/plot \
		> $(BUILD)/strict-plot.log 2>&1 || { cat $(BUILD)/strict-plot.log; exit 1; }
	./scripts/check_c_warnings.sh $(BUILD)/strict-plot.log '$(OWN_C_FUNCS)'
	$(VENV) $(V) $(VFLAGS) -gc none -cstrict -show-c-output -cflags '$(STRICT_CFLAGS)' \
		test tests/plot_items_test.v > $(BUILD)/strict-plot-items.log 2>&1 \
		|| { cat $(BUILD)/strict-plot-items.log; exit 1; }
	./scripts/check_c_warnings.sh $(BUILD)/strict-plot-items.log '$(OWN_C_FUNCS)'

test: test-strict
	$(VENV) $(V) $(VFLAGS) test $(filter-out tests/gen_binding_test.v tests/gen_plot_binding_test.v,$(wildcard tests/*_test.v)) \
		tools/coverage/coverage_test.v tools/coverage/defaults_test.v

examples: $(LIB) $(PLOT_LIB) $(VMODS)/imgui
	$(VENV) $(V) $(VFLAGS) -o $(BUILD)/hello examples/hello
	$(VENV) $(V) $(VFLAGS) -o $(BUILD)/demo examples/demo
	$(VENV) $(V) $(VFLAGS) -o $(BUILD)/plot examples/plot

# The generated files are formatted by tools/gen already: they are the ones that start
# with the generator's header ("// Code generated by tools/gen ... DO NOT EDIT."). A file
# that only contains the marker elsewhere (tools/gen/main.v writes it) is checked.
fmt-check:
	$(V) fmt -verify $$($(MAKE) -s --no-print-directory fmt-files)

# The V files fmt-check checks, one per line (tests/repo_test.v checks the selection).
fmt-files:
	@for f in $$(git ls-files '*.v'); do \
		head -n 1 "$$f" | grep -q '^// Code generated by tools/gen ' || echo "$$f"; done

clean:
	rm -rf $(OBJ) $(LIB) $(PLOT_LIB) $(BUILD)/hello $(BUILD)/demo $(BUILD)/plot $(BUILD)/demo-strict \
		$(BUILD)/plot-strict $(BUILD)/strict-*.log

distclean:
	rm -rf $(BUILD)
