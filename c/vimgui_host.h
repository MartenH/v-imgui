// vimgui_host.h - small C helpers for the GLFW host (host.c.v).
#ifndef VIMGUI_HOST_H
#define VIMGUI_HOST_H

#include <stdatomic.h>
#include <GLFW/glfw3.h>

// Set while GLFW is initialised, so wake() from a worker thread is a no-op after
// shutdown instead of a GLFW "not initialized" error.
static atomic_int vimgui_glfw_alive;

static inline void vimgui_set_glfw_alive(int alive) { atomic_store(&vimgui_glfw_alive, alive); }

static inline void vimgui_wake(void) {
	if (atomic_load(&vimgui_glfw_alive))
		glfwPostEmptyEvent();
}

#endif // VIMGUI_HOST_H
