#!/bin/sh
# Сборка установочного zip для KernelSU.
#   sh tools/package.sh 1.1
set -e
VER=${1:-1.1}
cd "$(dirname "$0")/.."

[ -f module/module.prop ] || { echo "нет module/module.prop"; exit 1; }

OUT="pico120-v$VER.zip"
rm -f "$OUT"
(cd module && zip -r -X "../$OUT" . -x '.DS_Store' >/dev/null)

# module.prop должен быть в корне архива
unzip -l "$OUT" | grep -q ' module.prop$' || { echo "module.prop не в корне zip"; exit 1; }

echo "готово: $OUT"
ls -lh "$OUT"
