#!/system/bin/sh
# Кнопка «Действие» в KernelSU: переключает 120 Гц <-> Сток.
DATA=/data/adb/pico120
MODE=$(cat "$DATA/mode" 2>/dev/null)

if [ "$MODE" = "120" ]; then
  echo 90 > "$DATA/mode"
  echo "Режим: Сток"
  echo "Rule-файл и политика дисплея — стоковые."
  echo "Панель опустится на 90 только после перезагрузки:"
  echo "в VR компоновщик не отдаёт частоту вниз."
else
  echo 120 > "$DATA/mode"
  echo "Режим: 120 Гц"
  echo "Применяется на ходу, рантайм перезапустится (~15 с)."
fi

echo
echo "Статус (может обновиться через 3 с):"
cat "$DATA/status.txt" 2>/dev/null
