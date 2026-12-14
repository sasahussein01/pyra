/*
 * tkprobe.c - the smallest possible wish.
 *
 * This is the native entry point SDL runs on its own thread. It does what
 * wish does: create an interpreter, run Tcl's init, run Tk's init, then hand
 * control to Tk's event loop. The window it draws is Tk's, not the app's.
 *
 * The script below is deliberately tiny and deliberately in Tcl: if it runs,
 * Tcl, Tk, the SDL backend and freetype are all alive at once.
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <android/log.h>

#include "tcl.h"
#include "tk.h"

#define TAG "tkprobe"
#define LOG(...) __android_log_print(ANDROID_LOG_INFO, TAG, __VA_ARGS__)

static const char *probe_script =
    "wm title . {Tk on Android}\n"
    "set f [frame .f -padx 24 -pady 24]\n"
    "pack $f -fill both -expand 1\n"
    "label $f.l -text {real Tk, drawn by Tk} -font {Helvetica 22}\n"
    "pack $f.l -pady 8\n"
    "label $f.v -text \"tcl [info patchlevel] / tk [package provide Tk]\"\n"
    "pack $f.v -pady 4\n"
    "button $f.b -text Close -command exit\n"
    "pack $f.b -pady 12\n"
    "update idletasks\n"
    "puts \"tkprobe: window mapped, [winfo width .]x[winfo height .]\"\n"
    "flush stdout\n";

static int
ProbeAppInit(Tcl_Interp *interp)
{
    if (Tcl_Init(interp) == TCL_ERROR) {
	LOG("Tcl_Init failed: %s", Tcl_GetStringResult(interp));
	return TCL_ERROR;
    }
    LOG("tcl %s up", Tcl_GetVar(interp, "tcl_patchLevel", TCL_GLOBAL_ONLY));
    if (Tk_Init(interp) == TCL_ERROR) {
	LOG("Tk_Init failed: %s", Tcl_GetStringResult(interp));
	return TCL_ERROR;
    }
    Tcl_StaticPackage(interp, "Tk", Tk_Init, Tk_SafeInit);
    LOG("tk %s up", Tcl_GetVar(interp, "tk_version", TCL_GLOBAL_ONLY));
    if (Tcl_Eval(interp, probe_script) == TCL_ERROR) {
	LOG("script failed: %s", Tcl_GetStringResult(interp));
	return TCL_ERROR;
    }
    LOG("script ok: %s", Tcl_GetStringResult(interp));
    return TCL_OK;
}

int
SDL_main(int argc, char *argv[])
{
    char *myargv[2];

    (void) argc;
    (void) argv;
    myargv[0] = "wish";
    myargv[1] = NULL;

    /* Tk's SDL backend expects a display name, as the X11 one does. */
    putenv("DISPLAY=:0.0");

    LOG("tkprobe starting");
    Tk_MainEx(1, myargv, ProbeAppInit, Tcl_CreateInterp());
    LOG("tkprobe returned from the event loop");
    return 0;
}
