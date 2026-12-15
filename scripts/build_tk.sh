#!/usr/bin/env bash
# Builds real Tcl/Tk for the app and puts it where Gradle will find it.
#
#   scripts/build_tk.sh "<abis>" <applicationId>
#
# Produces, inside android/app/src/main:
#   jniLibs/<abi>/{libtcl,libtk,libSDL2,libfreetype,libmain}.so
#   assets/tcl8.6, assets/tk8.6        the Tcl and Tk script libraries
#   java/org/libsdl/app/SDLActivity.java  SDL's Java side (AndroWish's, see below)
#
# The sources are AndroWish's released Tcl/Tk 8.6.10 + SDL2 2.0.6 + AGG tree,
# which is the only Tk that draws on Android without X11.
set -euo pipefail

ABIS="${1:-arm64-v8a}"
APPID="${2:-com.sasahussein.pyra}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$ROOT/android/app/src/main"
NDK="${ANDROID_NDK_HOME:-$(ls -d "$ANDROID_HOME"/ndk/* 2>/dev/null | sort -V | tail -1)}"

if [ -z "${NDK:-}" ] || [ ! -x "$NDK/ndk-build" ]; then
  echo "no ndk-build found; set ANDROID_NDK_HOME" >&2
  exit 1
fi

if [ ! -d /tmp/androwish-src ]; then
  echo "fetching AndroWish sources"
  mkdir -p /tmp/androwish-src
  curl -sSL -o /tmp/androwish.tar.gz https://androwish.org/download/androwish-8e9d986cd1.tar.gz
  tar xzf /tmp/androwish.tar.gz -C /tmp/androwish-src
fi
AW="$(ls -d /tmp/androwish-src/androwish* | head -1)"
echo "tree: $AW"
python3 "$ROOT/scripts/black_tk_frame.py" "$AW/jni/sdl2tk/sdl/SdlTkDecframe.c"

# Tk reads its script library from a compiled-in path; make that path the app's
# own files directory, where TkActivity unpacks the assets.
python3 - "$AW/jni/sdl2tk/tk-config.mk" "$APPID" <<'PYEOF'
import re, sys
path, appid = sys.argv[1], sys.argv[2]
text = open(path).read()
value = r'-DTK_LIBRARY="\"/data/data/%s/files/tk8.6\""' % appid
text = re.sub(r'-DTK_LIBRARY=\S+', value, text, count=1)
open(path, "w").write(text)
print([l for l in text.splitlines() if "TK_LIBRARY" in l])
PYEOF
grep -n "TK_LIBRARY" "$AW/jni/sdl2tk/tk-config.mk"

mkdir -p "$AW/jni/tkrenderer"
cp "$ROOT/tkapp/native/tkrenderer.c" "$ROOT/tkapp/native/Android.mk" "$AW/jni/tkrenderer/"

cat > "$AW/jni/Android.pyra.mk" <<'MKEOF'
JNI_DIR := $(call my-dir)
include $(JNI_DIR)/freetype/Android.mk
include $(JNI_DIR)/SDL2/Android.mk
include $(JNI_DIR)/tcl/Android.mk
include $(JNI_DIR)/sdl2tk/Android.mk
include $(JNI_DIR)/tkrenderer/Android.mk
MKEOF

cat > "$AW/jni/Application.pyra.mk" <<'MKEOF'
APP_PLATFORM := android-24
APP_ALLOW_MISSING_DEPS := true
MKEOF

cd "$AW"
"$NDK/ndk-build" NDK_PROJECT_PATH=. \
  APP_BUILD_SCRIPT=./jni/Android.pyra.mk \
  NDK_APPLICATION_MK=./jni/Application.pyra.mk \
  APP_ABI="$ABIS" -j4

for abi in $ABIS; do
  mkdir -p "$APP/jniLibs/$abi"
  cp "$AW"/libs/$abi/*.so "$APP/jniLibs/$abi/"
  ls -la "$APP/jniLibs/$abi"
done

mkdir -p "$APP/assets"
rm -rf "$APP/assets/tcl8.6" "$APP/assets/tk8.6"
cp -r "$AW/jni/tcl/library" "$APP/assets/tcl8.6"
cp -r "$AW/jni/sdl2tk/library" "$APP/assets/tk8.6"

# SDL's Java side must be AndroWish's: their libSDL2 looks up Java methods the
# upstream one does not have, and it references a helper they never ship.
mkdir -p "$APP/java/org/libsdl/app"
cp "$AW/src/org/libsdl/app/SDLActivity.java" "$APP/java/org/libsdl/app/"
sed -i '/FocusHighlight_API26/d' "$APP/java/org/libsdl/app/SDLActivity.java"

du -sh "$APP/assets/tcl8.6" "$APP/assets/tk8.6"
echo "tk libraries in place for: $ABIS"
