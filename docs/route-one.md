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
