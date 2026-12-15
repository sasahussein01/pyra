/*
 * tkprobe.c - the smallest possible wish.
 *
 * This is the native entry point SDL runs on its own thread. It does what wish
 * does: create an interpreter, run Tcl's init, run Tk's init, build a window,
 * then hand control to Tk's event loop. The window it draws is Tk's, not the
 * app's.
 *
 * Tk_MainEx is deliberately not used: it lives in tkMain.c, which is part of
 * the wish binary and is not compiled into libtk.so. Tk_Init and Tk_MainLoop
 * are, so the loop below does that part by hand.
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

/*
 * Tcl panics by writing to stderr, which on Android goes nowhere. Take the
 * message and put it in logcat before dying, so the reason is visible.
 */
static void
probe_panic(const char *format, ...)
{
    char buffer[1024];
    va_list args;

    va_start(args, format);
    vsnprintf(buffer, sizeof(buffer), format, args);
    va_end(args);
    LOG("TCL PANIC: %s", buffer);
    abort();
}

static const char *probe_script =
    "wm title . {Tk on Android}\n"
    /* the SDL surface is the whole screen: fill it, and scale text for a phone */
    "set w [winfo screenwidth .]\n"
    "set h [winfo screenheight .]\n"
    "wm geometry . ${w}x${h}+0+0\n"
    "tk scaling 2.5\n"
    "frame .f -padx 24 -pady 24\n"
    "pack .f -fill both -expand 1\n"
    "label .f.l -text {real Tk, drawn by Tk} -font {Helvetica 16}\n"
    "pack .f.l -pady 8\n"
    "label .f.v -text \"tcl [info patchlevel] / tk [package provide Tk]\"\n"
    "pack .f.v -pady 4\n"
    "button .f.b -text Close -command exit\n"
    "pack .f.b -pady 12\n"
    "update idletasks\n"
    "puts \"tkprobe: window mapped, [winfo width .]x[winfo height .]\"\n"
    "flush stdout\n";

int
SDL_main(int argc, char *argv[])
{
    Tcl_Interp *interp;

    (void) argc;
    (void) argv;

    /* Tk's SDL backend expects a display name, as the X11 one does. */
    putenv("DISPLAY=:0.0");

    LOG("tkprobe starting");
    Tcl_SetPanicProc(probe_panic);
    Tcl_FindExecutable("wish");
    interp = Tcl_CreateInterp();
    Tcl_SetVar(interp, "argv0", "wish", TCL_GLOBAL_ONLY);
    Tcl_SetVar(interp, "argv", "", TCL_GLOBAL_ONLY);
    Tcl_SetVar(interp, "argc", "0", TCL_GLOBAL_ONLY);
    Tcl_SetVar(interp, "tcl_interactive", "0", TCL_GLOBAL_ONLY);

    if (Tcl_Init(interp) != TCL_OK) {
	LOG("Tcl_Init failed: %s", Tcl_GetStringResult(interp));
	return 1;
    }
    LOG("tcl %s up", Tcl_GetVar(interp, "tcl_patchLevel", TCL_GLOBAL_ONLY));

    if (Tk_Init(interp) != TCL_OK) {
	LOG("Tk_Init failed: %s", Tcl_GetStringResult(interp));
	return 1;
    }
    Tcl_StaticPackage(interp, "Tk", Tk_Init, Tk_SafeInit);
    LOG("tk %s up, library %s", Tcl_GetVar(interp, "tk_version", TCL_GLOBAL_ONLY),
	Tcl_GetVar(interp, "tk_library", TCL_GLOBAL_ONLY));

    if (Tcl_Eval(interp, probe_script) != TCL_OK) {
	LOG("script failed: %s", Tcl_GetStringResult(interp));
	return 1;
    }
    LOG("script ok: %s", Tcl_GetStringResult(interp));

    Tk_MainLoop();
    LOG("tkprobe returned from the event loop");
    return 0;
}
