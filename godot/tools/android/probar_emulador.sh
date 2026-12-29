#!/usr/bin/env bash
# Instala el .apk en el emulador del CI, entra al Nivel 1 tocando ELEGIR y falla si el juego se cierra o da errores de script.
set -u
PKG=com.ganadev.escuadrongaviota
foto() {   # captura; además va en chico (base64) al registro, para verla sin bajar el artefacto
	adb exec-out screencap -p > "$1.png"; ls -la "$1.png"
	if command -v convert > /dev/null; then echo "CAPTURA $1 $(convert "$1.png" -resize 800x -quality 60 jpg:- | base64 -w0)"; fi
}
vivo() { adb shell pidof $PKG > /dev/null || { echo "EL JUEGO SE CERRÓ ($1)"; adb logcat -d | grep -E "AndroidRuntime|DEBUG|godot" | tail -80; exit 1; }; }

adb install -r "$1" || exit 1
adb shell settings put global hide_error_dialogs 1   # el escritorio del emulador se cuelga y su aviso tapa el juego
adb shell settings put secure immersive_mode_confirmations confirmed   # aviso de pantalla completa de la primera vez
sleep 60   # ese ajuste y el fin del arranque reconfiguran las ventanas: abrir el juego con todo quieto
adb logcat -c
adb shell monkey -p $PKG -c android.intent.category.LAUNCHER 1 > /dev/null
for i in $(seq 12); do sleep 10; vivo "arranque $i"; done
foto hangar
SZ=$(adb shell dumpsys window displays | grep -oE "cur=[0-9]+x[0-9]+" | head -1 | cut -d= -f2)   # ya en horizontal
W=${SZ%x*}; H=${SZ#*x}; echo "pantalla ${W}x${H}"
adb shell input tap $((W * 86 / 100)) $((H * 92 / 100))   # ELEGIR
sleep 60; vivo "partida"; foto partida
adb shell input tap $((W / 2)) $((H / 2)); sleep 3   # cierra la guía de botones
adb shell input swipe $((W * 14 / 100)) $((H * 75 / 100)) $((W * 14 / 100)) $((H * 50 / 100)) 6000   # joystick
adb shell input keyevent KEYCODE_BACK; sleep 8; vivo "botón atrás"; foto atras   # debe verse la pausa
adb shell input keyevent KEYCODE_BACK; sleep 2
sleep 40; vivo "final"; foto final
adb logcat -d -s godot > godot.log; grep -vE "^-----" godot.log | head -40
if grep -q "SCRIPT ERROR" godot.log; then echo "ERRORES DE SCRIPT"; grep -A4 "SCRIPT ERROR" godot.log | head -40; exit 1; fi
N=$(grep -c "linking failed\|failed to compile" godot.log)
if [ "$N" -gt 0 ]; then echo "SHADERS SIN COMPILAR: $N"; exit 1; fi
echo "Android OK"
