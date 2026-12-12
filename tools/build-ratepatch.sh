#!/bin/sh
# Сборка ratepatch под aarch64 Android.
#   ANDROID_NDK_HOME=/path/to/ndk sh tools/build-ratepatch.sh
set -e

: "${ANDROID_NDK_HOME:?укажи ANDROID_NDK_HOME}"

case "$(uname -s)" in
  Darwin*)              HOST=darwin-x86_64 ;;
  MINGW*|MSYS*|CYGWIN*) HOST=windows-x86_64 ;;
  *)                    HOST=linux-x86_64 ;;
esac

CC="$ANDROID_NDK_HOME/toolchains/llvm/prebuilt/$HOST/bin/aarch64-linux-android21-clang"
[ -x "$CC" ] || { echo "не найден компилятор: $CC"; exit 1; }

"$CC" -O2 -static -o ratepatch src/ratepatch.c
echo "готово: ratepatch"
ls -l ratepatch
