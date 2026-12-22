#!/usr/bin/env bash
# Prueba de humo del multijugador N1 con procesos reales (ENet en localhost):
# 1 anfitrión + 3 invitados (4 jugadores). El 3.er invitado se va antes para
# comprobar que el anfitrión retira su mecha.
#   GODOT=/ruta/a/godot tools/net_smoke.sh      (desde godot/)
set -u
G="${GODOT:-godot}"
OUT="${OUT:-/tmp/net_smoke}"
mkdir -p "$OUT"
timeout 45 "$G" --headless --path . -- --host --net-log --net-autostart > "$OUT/host.log" 2>&1 &
sleep 6
for i in 1 2 3; do
  dur=32; [ "$i" = 3 ] && dur=14
  timeout $dur "$G" --headless --path . -- --join=127.0.0.1 --net-log --net-bot > "$OUT/client$i.log" 2>&1 &
  sleep 1
done
wait
fail=0
grep -q "SCRIPT ERROR" "$OUT"/*.log && { echo "FALLO: hay errores de script"; grep -h "SCRIPT ERROR" "$OUT"/*.log | sort | uniq -c | head; fail=1; }
grep -q "mechas 4" "$OUT/host.log" || { echo "FALLO: el anfitrión nunca tuvo 4 mechas"; fail=1; }
# Tras tener 4 mechas debe volver a 3. No se miran solo las últimas líneas: si los otros
# invitados terminan antes que el anfitrión, al final ya quedan 2 o 1.
awk '/mechas 4/{f=1} f&&/mechas 3/{ok=1} END{exit !ok}' "$OUT/host.log" || { echo "FALLO: el anfitrión no retiró al jugador que se fue"; fail=1; }
for i in 1 2; do
  rec=$(grep -o "rec [0-9]* (" "$OUT/client$i.log" | tail -1 | grep -o "[0-9]*")
  [ "${rec:-0}" -gt 200 ] || { echo "FALLO: el invitado $i recibió pocas instantáneas (${rec:-0})"; fail=1; }
done
echo "--- anfitrión"; grep "\[Red\]" "$OUT/host.log" | tail -n 4
for i in 1 2 3; do echo "--- invitado $i"; grep "\[Red\]" "$OUT/client$i.log" | tail -n 2; done
[ $fail = 0 ] && echo "HUMO OK" || exit 1
