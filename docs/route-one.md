# Route one: real Tcl/Tk inside Pyra

Where this stands, and what the next step is. Written so a later session does
not have to rediscover it.

## What already works (CI job `tcltk-arm64`, workflow `.github/workflows/tcltk.yml`)

Real Tcl and Tk build for `arm64-v8a` from AndroWish's released sources
(Tcl/Tk 8.6.10, SDL2 2.0.6 with their patches, AGG bundled inside `sdl2tk`),
with the runner's NDK, `APP_PLATFORM := android-21`:

| library | size | notes |
| --- | --- | --- |
| `libtcl.so` | 1,917,800 | aarch64 ELF |
| `libtk.so` | 2,312,848 | aarch64 ELF, exports `Tk_Init`, NEEDED libtcl/libSDL2/libfreetype |
| `libSDL2.so` | 927,200 | aarch64 ELF |
| `libfreetype.so` | 821,200 | aarch64 ELF |

Two traps, both solved in the workflow:

- `jni/Android.mk` includes every subdirectory, and SDL2_mixer's bundled
  libmodplug does not compile under a modern NDK (C++17 forbids `register`).
  Tk only needs `freetype`, `SDL2`, `tcl`, `sdl2tk`, so `jni/Android.min.mk`
  includes exactly those four. Each module's own `Android.mk` reassigns
  `LOCAL_PATH`, so the include list must go through a saved `JNI_DIR`.
- `jni/Application64.mk` still declares `APP_PLATFORM := android-9`, which no
  current NDK accepts. `jni/Application.min.mk` overrides it with `android-21`.

Source tarball: <https://androwish.org/download/androwish-8e9d986cd1.tar.gz>
(167 MB). Unpacks to `androwish-8e9d986cd1/`.

## What is left, in order

1. **Tk owns a window.** SDL2 on Android needs its Java side to create the
   surface and pump input. The pieces exist in the AndroWish tree:
   `src/org/libsdl/app/SDLActivity.java` (or the copy under
   `jni/SDL2/android-project/src/...`) and `jni/src/tkAppInit.c` (567 lines,
   defines `main` as `SDL_main`, runs `Tcl_FindExecutable`, `Tcl_Init`,
   `Tk_Init`, then the Tk event loop). Plan: a `TkActivity` in the app that
   extends `SDLActivity`, loads `libtcl.so`, `libtk.so`, `libSDL2.so`,
   `libfreetype.so` from `jniLibs/arm64-v8a`, and hands the SDL native main to
   `tkAppInit`'s entry. Tcl/Tk script libraries (`init.tcl`, `tk.tcl`, and the
   `sdl2tk` library dir) go into assets and are unpacked to the app's files
   dir at first run, with `TCL_LIBRARY` and `TK_LIBRARY` pointed at them.
   This is plumbing with a known shape.

2. **`import tkinter` against real Tk.** CPython's `_tkinter` extension is not
   in Chaquopy's Python 3.12, and Chaquopy's headers are not in the app
   project. Two ways out: build `_tkinter` against Chaquopy's build, or let
   scripts reach Tk through a thin JNI shim instead of the `tkinter` module.
   This is the piece that can fail in a way that is not cheap to fix, and it
   is the difference between a night and a week.

## Evidence to keep

- The `tcltk-arm64` artifact holds `ndk-build.log`, `built-libs.txt`,
  `libtk-symbols.txt` and `tcl-run-arm64.txt` (Tcl 8.6.15 cross-built for
  aarch64 and executed in an arm64 container).
- The route-two layer (`android/app/src/main/python/tkinter/`) stays as it is
  until route one draws a window; it is what the app ships today.

## The app that hosts Tk (workflow `tkapp`, module `tkapp/`)

State as of the first night of this spike:

- `ndk-build` produces `libtcl.so`, `libtk.so`, `libSDL2.so`, `libfreetype.so`
  and our own `libmain.so` for **arm64-v8a and x86_64**. `libmain.so` is
  `tkapp/native/tkprobe.c`, about 90 lines: `Tcl_FindExecutable`,
  `Tcl_CreateInterp`, `Tcl_Init`, `Tk_Init`, a small Tcl script, `Tk_MainLoop`.
  `Tk_MainEx` is **not** in `libtk.so` (it lives in `tkMain.c`, which is part of
  the wish binary), so the loop is driven by hand.
- Tk's library path is compiled in (`-DTK_LIBRARY` in
  `jni/sdl2tk/tk-config.mk`). It is patched at build time to
  `/data/data/com.sasahussein.tkprobe/files/tk8.6`, and `TkActivity` unpacks
  `assets/tcl8.6` and `assets/tk8.6` there and sets `TCL_LIBRARY`/`TK_LIBRARY`
  before SDL starts.
- The APK assembles and installs. On the emulator the libraries load,
  `nativeSetupJNI()` succeeds, and then the activity finishes within 100 ms
  without ever reaching `SDL_main` (no `tkprobe starting` line). AndroWish's
  `SDLActivity` starts the SDL thread only when `mIsSurfaceReady && mHasFocus
  && mIsResumedCalled`; the next thing to look at is why the surface never
  becomes ready in a plain `SDLActivity` subclass. That is the open bug.

Two traps already paid for:

- Upstream SDL 2.0.6's `SDLActivity.java` cannot be used with AndroWish's
  `libSDL2.so`: their native side looks up `showTextInput(IIIII)Z` and friends,
  and the app dies in `nativeSetupJNI` with a `NoSuchMethodError`. Use their
  `src/org/libsdl/app/SDLActivity.java`.
- That file references a `FocusHighlight_API26` helper they do not ship; the
  two call sites are cosmetic API-26 focus tweaks and are stripped at build
  time.

Reference frame: workflow `tkref` installs AndroWish's own released APK
(`https://androwish.org/download/AndroWish64-8e9d986cd1-debug.apk`) on the same
emulator and photographs it. That is their shell, not Pyra: evidence that Tk
draws on Android with these sources, not evidence about our integration.

## It draws

Run 49431453491, commit 43eb35f: the probe app on the emulator shows a Tk
toplevel drawn by Tk itself, title bar "Tk on Android", a Helvetica 22 label,
a "tcl 8.6.10 / tk 8.6.10" label and a Close button. The log:

    tkprobe starting
    tcl 8.6.10 up
    tk 8.6 up, library /data/user/0/com.sasahussein.tkprobe/files/tk8.6
    script ok:

Three things had to be true, and each was a real failure first:

- Tcl panics print to stderr, which goes nowhere on Android, so a crash shows
  up as a bare SIGABRT. `Tcl_SetPanicProc` with a handler that calls
  `__android_log_print` (varargs signature, not `va_list`) makes the reason
  visible.
- Tk's font setup expands `~`, so `HOME` has to be set. Android does not set it
  for apps: `Os.setenv("HOME", filesDir, true)` before SDL starts.
- Maven Central rate-limits the runner (429); `tkapp/settings.gradle` resolves
  through `https://maven-central.storage-download.googleapis.com/maven2`.

Known cosmetic issue: Tk's window is wider than the phone screen, so the label
is clipped. Tk takes its size from `wm geometry`; the SDL backend needs the
screen dimensions, which is the next thing to pass through.

Remaining, in order: fit the window to the screen, move this activity into the
shipping app behind a screen the user can open, then `_tkinter`.

## The decision this creates

Tk now draws inside our own APK, so the question is no longer whether real Tk
can run on the phone. It is how Python reaches it, and there are two paths with
very different costs.

**a. `_tkinter` against Chaquopy's CPython.** The real thing: `import tkinter`
in a script keeps working and every call goes to Tk. Needs the CPython C
extension built against Chaquopy's Python 3.12 headers, which Chaquopy does not
put in the app project, plus the Tcl/Tk libraries linked the way `_tkinter`
expects. This is the week-shaped piece and the one that can fail late.

**b. Drive Tk from the Python layer we already have.** The route-two `tkinter`
layer in `android/app/src/main/python/tkinter/` already turns widget calls into
a JSON tree. Today Flutter draws that tree. Instead, hand it to the Tk activity
and let it evaluate the equivalent Tcl (frame, label, button, pack), so the
widgets on screen are Tk's own. The Python API the user writes does not change
at all. Needs a channel from the Python runtime to the activity, a Tcl-command
generator on the Java side, and event routing back. Days, not a week, and it
degrades gracefully because the Flutter renderer stays as the fallback.

What shipping either one means for the download: the four libraries plus
libmain.so add about 6 MB compressed, and the Tcl/Tk script libraries about
1.5 MB.

Path b is built and shipping: `TkActivity` (SDLActivity) starts Tk, the layer's
JSON goes through `TclRender` to `nativeEval`, and `Settings -> Real Tk window`
picks the renderer. It is off by default, and if Tk fails to start the layer
falls back to Flutter without the script noticing.

Path a is the next step, unchanged: `_tkinter` built against Chaquopy's CPython
3.12 headers, so a script's calls reach Tk directly instead of through the JSON
layer. It stays the week-shaped piece and the one that can fail late.
