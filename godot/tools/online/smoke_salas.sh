#!/usr/bin/env bash
# Humo de la sala con código (WebRTC): anfitrión + 3 invitados, uno se va, y un código que no existe.
#   GODOT=/ruta/a/godot tools/online/smoke_salas.sh      (desde godot/)
#   SALAS=https://…supabase.co  usa el servidor real en vez del doble local.
set -u
G="${GODOT:-godot}"; OUT="${OUT:-/tmp/smoke_salas}"; mkdir -p "$OUT"; rm -f "$OUT"/*.log
if [ -z "${SALAS:-}" ]; then
  SALAS=http://127.0.0.1:8099
  python3 tools/online/salas_local.py 8099 & SRV=$!
  trap 'kill $SRV' EXIT
fi
timeout 60 "$G" --headless --path . -- --salas=$SALAS --sala-crear --net-log --net-autostart > "$OUT/host.log" 2>&1 &
HP=$!
for _ in $(seq 40); do
  CODE=$(grep -ao "Sala [0-9]* [0-9]*" "$OUT/host.log" | head -1 | tr -dc 0-9); [ -n "$CODE" ] && break; sleep 0.5
done
echo "código: ${CODE:-ninguno}"
P=()
for i in 1 2 3; do
  dur=40; [ "$i" = 3 ] && dur=22
  timeout $dur "$G" --headless --path . -- --salas=$SALAS --sala=${CODE:-0} --net-log --net-bot > "$OUT/client$i.log" 2>&1 & P+=($!)
  sleep 1
done
timeout 12 "$G" --headless --path . -- --salas=$SALAS --sala=${CODE:0:5}x > "$OUT/corto.log" 2>&1 & P+=($!)
wait $HP "${P[@]}"
fail=0
grep -aq "SCRIPT ERROR" "$OUT"/*.log && { echo "FALLO: errores de script"; grep -ah "SCRIPT ERROR" "$OUT"/*.log | sort | uniq -c | head; fail=1; }
grep -aq "mechas 4" "$OUT/host.log" || { echo "FALLO: el anfitrión nunca tuvo 4 mechas"; fail=1; }
awk '/mechas 4/{f=1} f&&/mechas 3/{ok=1} END{exit !ok}' "$OUT/host.log" || { echo "FALLO: no se retiró al que se fue"; fail=1; }
grep -aq "Escribe las 6 cifras" "$OUT/corto.log" || { echo "FALLO: aceptó un código incompleto"; fail=1; }
for i in 1 2; do
  rec=$(grep -ao "rec [0-9]* (" "$OUT/client$i.log" | tail -1 | grep -o "[0-9]*")
  [ "${rec:-0}" -gt 200 ] || { echo "FALLO: el invitado $i recibió pocas instantáneas (${rec:-0})"; fail=1; }
done
for f in host client1 client2 client3; do echo "--- $f"; grep -a "\[Red\]" "$OUT/$f.log" | tail -n 3; done
[ $fail = 0 ] && echo "HUMO SALAS OK" || exit 1
