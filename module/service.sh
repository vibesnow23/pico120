#!/system/bin/sh
# KernelSU late_start service: ждём загрузку и поднимаем демон 120 Гц.
MODDIR=${0%/*}
DATA=/data/adb/pico120
BIN=$MODDIR/bin
LOG=$DATA/daemon.log

mkdir -p "$DATA"

# ждём завершения загрузки
i=0
while [ "$(getprop sys.boot_completed)" != "1" ] && [ $i -lt 120 ]; do
  sleep 2
  i=$((i+1))
done

# ждём появления правила user 0
i=0
while [ ! -d /data/misc/user/0/etc/pxrconfig/rule ] && [ $i -lt 60 ]; do
  sleep 2
  i=$((i+1))
done

# не запускаем второй экземпляр
if [ -f "$DATA/daemon.pid" ]; then
  OLDPID=$(cat "$DATA/daemon.pid" 2>/dev/null)
  if [ -n "$OLDPID" ] && kill -0 "$OLDPID" 2>/dev/null; then
    exit 0
  fi
fi

exec /system/bin/sh "$BIN/daemon.sh" >>"$LOG" 2>&1
