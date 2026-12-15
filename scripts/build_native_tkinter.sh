#!/usr/bin/env bash
# Build CPython's unmodified _tkinter against the exact Android Python used by Pyra.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
abi=${1:?Android ABI required}
case "$abi" in
  arm64-v8a) triple=aarch64-linux-android ;;
  x86_64) triple=x86_64-linux-android ;;
  *) exit 2 ;;
esac
version=3.12.15
ndk=${ANDROID_NDK_HOME:-$(ls -d "$ANDROID_HOME"/ndk/* | sort -V | tail -1)}
toolchain="$ndk/toolchains/llvm/prebuilt/linux-x86_64/bin"
aw=$(ls -d /tmp/androwish-src/androwish* | head -1)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
libs="$root/android/app/src/main/jniLibs/$abi"
path="com/chaquo/python/target/$version-0/target-$version-0-$abi.zip"
source="https://raw.githubusercontent.com/python/cpython/v$version/Modules"
# Maven Central rate-limits shared runners; try each mirror before giving up.
for host in repo.maven.apache.org repo1.maven.org maven-central.storage-download.googleapis.com/maven2; do
  if curl -fSL --retry 5 --retry-all-errors --retry-delay 4 --connect-timeout 20 \
      "https://$host/$path" -o "$work/target.zip"; then break; fi
  echo "target download failed from $host" >&2
done
test -s "$work/target.zip" || { echo "could not download the Python target for $abi" >&2; exit 3; }
unzip -q "$work/target.zip" -d "$work/target"
mkdir -p "$work/clinic"
for file in _tkinter.c tkinter.h clinic/_tkinter.c.h; do
  curl -fSL --retry 5 --retry-all-errors --retry-delay 3 "$source/$file" -o "$work/$file"
done
"$toolchain/${triple}24-clang" -shared -fPIC -O2 -Wl,--no-undefined \
  -Wl,-soname,libpyra_tkinter.so \
  -I"$work/target/include/python3.12" -I"$work/target/include/python3.12/internal" \
  -I"$aw/jni/tcl/generic" -I"$aw/jni/sdl2tk/generic" -I"$aw/jni/sdl2tk/xlib" \
  "$work/_tkinter.c" -L"$work/target/jniLibs/$abi" -L"$libs" \
  -lpython3.12 -ltk -ltcl -o "$libs/libpyra_tkinter.so"
"$toolchain/llvm-readelf" -d "$libs/libpyra_tkinter.so" | grep 'NEEDED'
"$toolchain/llvm-nm" -D --defined-only "$libs/libpyra_tkinter.so" | grep 'PyInit__tkinter'

# Ship the complete version-matched tkinter package, separate from the fallback.
stdlib="$root/android/app/src/main/assets/native-tkinter"
mkdir -p "$stdlib"
curl -fSL --retry 5 --retry-all-errors --retry-delay 3 "https://www.python.org/ftp/python/$version/Python-$version.tgz" -o "$work/python.tgz"
tar -xzf "$work/python.tgz" -C "$stdlib" --strip-components=3 "Python-$version/Lib/tkinter"
