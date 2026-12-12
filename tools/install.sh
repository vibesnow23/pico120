#!/system/bin/sh
# Установщик модуля pico120. Запускать на устройстве под root:
#   adb push module /data/local/tmp/pico120_mod
#   adb push tools/install.sh /data/local/tmp/install_pico120.sh
#   adb shell su -c "sh /data/local/tmp/install_pico120.sh"
set -u

SRC=${1:-/data/local/tmp/pico120_mod}
# если adb push положил каталог внутрь (…/pico120_mod/module)
if [ ! -f "$SRC/module.prop" ] && [ -f "$SRC/module/module.prop" ]; then
  SRC="$SRC/module"
fi
DST=/data/adb/modules/pico120
DATA=/data/adb/pico120
RULE=/data/misc/user/0/etc/pxrconfig/rule/PXRDisplayRuleValueFile.txt
ORIG=/data/local/tmp/PXRDisplayRuleValueFile.orig

[ -d "$SRC" ] || { echo "нет $SRC — сначала adb push module"; exit 1; }
[ -d /data/misc/user/0/etc/pxrconfig/rule ] || echo "внимание: нет каталога rule (не user 0?)"

mkdir -p "$DST/preset" "$DST/bin" "$DST/webroot" "$DATA" /data/adb/service.d

cp -f "$SRC/module.prop"    "$DST/module.prop"
cp -f "$SRC/service.sh"     "$DST/service.sh"
cp -f "$SRC/uninstall.sh"   "$DST/uninstall.sh"
cp -f "$SRC/README.md"      "$DST/README.md"
cp -f "$SRC/bin/daemon.sh"  "$DST/bin/daemon.sh"
cp -f "$SRC/bin/ctl.sh"     "$DST/bin/ctl.sh"
cp -f "$SRC/bin/ratepatch"  "$DST/bin/ratepatch"
cp -f "$SRC/webroot/index.html" "$DST/webroot/index.html"
cp -f "$SRC/preset/"*.txt   "$DST/preset/"
cp -f "$SRC/service.d.sh"   /data/adb/service.d/pico120.sh

# Сохраняем именно стоковый rule-файл этого устройства (если он ещё не 120).
if [ -f "$RULE" ]; then
  [ -f "$ORIG" ] || cp -f "$RULE" "$ORIG"
  CUR=$(md5sum "$RULE" | cut -d' ' -f1)
  P120=$(md5sum "$SRC/preset/rule_120.txt" | cut -d' ' -f1)
  if [ "$CUR" != "$P120" ]; then
    cp -f "$RULE" "$DST/preset/rule_stock.txt"
    echo "сохранил стоковый rule-файл устройства"
  fi
fi

chmod 0755 "$DST/service.sh" "$DST/uninstall.sh" "$DST/bin/daemon.sh" \
           "$DST/bin/ctl.sh" "$DST/bin/ratepatch" /data/adb/service.d/pico120.sh
chmod 0644 "$DST/module.prop" "$DST/README.md" "$DST/webroot/index.html" "$DST/preset/"*.txt
chown -R root:root "$DST" "$DATA" /data/adb/service.d/pico120.sh

[ -f "$DATA/mode" ] || echo 120 > "$DATA/mode"
[ -f "$DATA/tth" ]  || echo safe > "$DATA/tth"
[ -f "$DATA/gpu" ]  || echo 599000000 > "$DATA/gpu"

OLD=$(cat "$DATA/daemon.pid" 2>/dev/null)
[ -n "${OLD:-}" ] && kill "$OLD" 2>/dev/null
sleep 1
rm -f "$DATA/daemon.pid" "$DATA/policy_mode"
nohup sh "$DST/service.sh" >/dev/null 2>&1 &
sleep 4

echo "--- статус ---"
cat "$DATA/status.txt" 2>/dev/null
echo
echo "Готово. Открой KernelSU → Модули → PICO 4 Ultra 120 Hz → Открыть."
echo "Если панель не 120 — перезагрузи рантайм из WebUI."
