LOCAL_PATH := $(call my-dir)

# The native side of real Tk: SDL runs SDL_main from this library on its own
# thread, and that is where Tcl and Tk are initialized and where the app's
# tkinter instructions are evaluated.
include $(CLEAR_VARS)

tcl_path := $(LOCAL_PATH)/../tcl
include $(tcl_path)/tcl-config.mk

tk_path := $(LOCAL_PATH)/../sdl2tk
include $(tk_path)/tk-config.mk

LOCAL_MODULE := main

LOCAL_C_INCLUDES := $(tcl_includes) $(tk_includes)

LOCAL_SRC_FILES := tkrenderer.c

LOCAL_CFLAGS := -O2

LOCAL_SHARED_LIBRARIES := tcl tk SDL2 freetype

LOCAL_LDLIBS := -llog -landroid

include $(BUILD_SHARED_LIBRARY)
