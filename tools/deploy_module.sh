#!/system/bin/sh
SRC=/data/local/tmp/pico120_mod
DST=/data/adb/modules/pico120
DATA=/data/adb/pico120
RULE=/data/misc/user/0/etc/pxrconfig/rule/PXRDisplayRuleValueFile.txt
ORIG=/data/local/tmp/PXRDisplayRuleValueFile.orig

mkdir -p "$DST" "$DATA" "$DST/preset" "$DST/bin" "$DST/webroot"

cp -f "$SRC/module.prop" "$DST/module.prop"
cp -f "$SRC/service.sh" "$DST/service.sh"
cp -f "$SRC/uninstall.sh" "$DST/uninstall.sh"
cp -f "$SRC/README.md" "$DST/README.md"
cp -f "$SRC/bin/daemon.sh" "$DST/bin/daemon.sh"
cp -f "$SRC/bin/ctl.sh" "$DST/bin/ctl.sh"
cp -f "$SRC/webroot/index.html" "$DST/webroot/index.html"
cp -f /data/local/tmp/ratepatch "$DST/bin/ratepatch"

# резервный запуск через KernelSU service.d
mkdir -p /data/adb/service.d
cp -f "$SRC/service.d.sh" /data/adb/service.d/pico120.sh
chmod 0755 /data/adb/service.d/pico120.sh

chmod 0755 "$DST/service.sh" "$DST/uninstall.sh" "$DST/bin/daemon.sh" "$DST/bin/ctl.sh" "$DST/bin/ratepatch"
chmod 0644 "$DST/module.prop" "$DST/README.md" "$DST/webroot/index.html"

# ?????????????? (???????????? ?????????? ?? ????????????????????)
cp -f "$RULE" "$DST/preset/rule_120.txt"
cp -f "$ORIG" "$DST/preset/rule_stock.txt"
sed -e 's/"linkageValue": "7.0"/"linkageValue": "9.25"/' \
    -e 's/"linkageValue": "2.6"/"linkageValue": "3.47"/' \
    "$DST/preset/rule_120.txt" > "$DST/preset/rule_120_wide.txt"

chown -R root:root "$DST" "$DATA"
chmod 0755 "$DATA"

echo 120 > "$DATA/mode"
[ -f "$DATA/tth" ] || echo safe > "$DATA/tth"
[ -f "$DATA/gpu" ] || echo 599000000 > "$DATA/gpu"

# ???????????? watcher ???????????? ???? ??????????
OLDW=$(ps -A -o PID,ARGS | grep watch120.sh | grep -v grep | awk '{print $1}')
for p in $OLDW; do kill $p 2>/dev/null; done

# ???????????? ????????????
OLD=$(cat "$DATA/daemon.pid" 2>/dev/null)
[ -n "$OLD" ] && kill "$OLD" 2>/dev/null
rm -f "$DATA/daemon.pid"
nohup sh "$DST/service.sh" >/dev/null 2>&1 &
sleep 4

echo "--- module ---"
ls -l "$DST" "$DST/bin" "$DST/preset"
echo "--- status ---"
cat "$DATA/status.txt" 2>/dev/null
echo "--- pid ---"
cat "$DATA/daemon.pid" 2>/dev/null
