# Jugar en línea · cooperativo gratis de hasta 4

Con un **código de sala**, desde la **app de Windows** o el **navegador** (se pueden mezclar), en
la misma red o cada uno en su casa. Sin VPN y sin abrir puertos.

## 1. Jugar

**Quien crea la sala** (conviene el PC más potente: simula toda la partida)
1. En el hangar: **JUGAR EN LÍNEA** → **Crear sala**. También en `Esc` → *Jugar en línea*.
2. Pasa el código de 6 cifras. En la web, «Copiar enlace de invitación» trae el código incluido.
3. Elige tu mecha y entra: los demás se pueden sumar aunque ya hayas empezado.

**Los demás**: **JUGAR EN LÍNEA** → escriben el código → **Entrar** → eligen mecha.

En Windows, usa el instalador `EscuadronGaviota-Setup.exe`. Con el `.zip`, descomprime **toda** la carpeta: `libwebrtc_native…dll` debe quedar junto al `.exe`.
Si Windows pregunta por el firewall, permite el juego.

## 2. Versiones

Todos necesitan la misma versión. La web se actualiza sola al recargar. La app no: cuando hay
una Release más nueva muestra «HAY VERSIÓN NUEVA» con el botón para descargarla.

## 3. Si no conecta

- «No se logró la conexión directa»: alguna red la bloquea (datos móviles, empresa). Prueben otro WiFi.
- El navegador del anfitrión debe quedar a la vista: si se minimiza, frena la partida de todos.
- Plan B, solo PC: misma pantalla, «Sin sala, por IP». Sirve la IP local (`192.168.x.x`) o la de
  Tailscale/Radmin VPN. Puerto **UDP 24680**. Atajos: `-- --host` y `-- --join=IP`.
- Al ser conexión directa, los equipos de una misma sala conocen la IP de los otros: jueguen con conocidos.

## Cómo funciona (para el equipo)

| Pieza | Qué hace |
|---|---|
| `autoloads/NetSession.gd` | Crear/unirse/salir (ENet), espacios J1..J4, estado para el menú, atajos `--host` / `--join=IP` |
| `scripts/net/RoomLink.gd` | Sala con código: pide la sala, intercambia los datos de conexión y arma el WebRTC |
| `tools/online/salas.sql` | Funciones del servidor de salas (Supabase `gaviota-salas`). Solo presenta a los jugadores; la partida no pasa por ahí |
| `addons/webrtc/` | Extensión oficial webrtc-native 1.2.0 (la web ya trae WebRTC) |
| `addons/build_id/` | Al exportar graba la huella del código: solo se unen versiones iguales |
| `scripts/net/NetGame.gd` | Partida en red: mechas de invitados en el anfitrión, instantáneas, títeres en el cliente, disparos visuales, mejoras y chasis |
| `scripts/net/NetInput.gd` | Entrada remota (`MechaInput`): botones con contador de pulsaciones (no se pierden toques), mover, cámara |
| `scripts/net/NetCodec.gd` | Instantánea binaria (~20/s): mechas, horda (36 zombis), botín y oleada en < 1,3 KB |

- **Autoridad del anfitrión**: daño, IA, oleadas, botín y mejoras ocurren solo en su PC.
- **Cliente = títeres**: su mecha y la horda siguen las instantáneas con corrección suave;
  los disparos se repiten como efecto sin daño.
- **En línea no hay pausa ni hit-stop** (no se puede congelar a los demás).
- Pruebas: grupo `red` del TestRunner (`GODOT_TEST_ONLY=red`) y `tools/net_smoke.sh`
  (anfitrión + 3 invitados reales en localhost) y `tools/online/smoke_salas.sh` (lo mismo con sala).

## Límites conocidos del MVP (siguientes etapas)

- Sin predicción en el cliente: con más de ~120 ms de ping el propio mecha se siente con retraso.
- Si el anfitrión se va, se termina la partida (sin migración de anfitrión).
- Invitado en pantalla táctil: fijar blanco tocando al enemigo y purgar tocando la Temperatura aún no viajan (con teclado/mando sí).
- Efectos sin réplica todavía: ondas de corte de la espada, rastros de fuego y números de daño en el cliente.
- Sin servidor intermedio (TURN): las redes que bloquean la conexión directa no pueden entrar.
- Coloso y escuadra aliada siguen siendo solo sin red.
