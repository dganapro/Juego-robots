# Multijugador (N1) · Cooperativo en línea, gratis

Hasta **4 jugadores** contra la horda. Sin servidores pagados: uno de ustedes es el
**anfitrión** y su PC simula toda la partida; los demás se conectan a él.

> Solo en la **versión de PC** (Windows). En el navegador (horda/horda-beta) no está
> disponible: Godot no trae ENet en la web. El juego web sigue funcionando igual.

## 1. Conseguir el juego

- Descarga `EscuadronGaviota.exe` desde **GitHub → Actions → «Build Windows»** (artefacto)
  o desde **Releases** cuando haya una versión etiquetada (`v…`).
- O expórtalo tú desde Godot 4.7.2: *Proyecto → Exportar → Windows*.

Todos deben usar **la misma versión** del .exe.

## 2. Conectarse entre casas (sin abrir puertos): Tailscale

1. Cada uno instala **Tailscale** (gratis, plan Personal): https://tailscale.com/download
2. El anfitrión crea la red e **invita** a los demás (Admin console → *Share* / *Invite users*),
   o todos entran con la misma cuenta si prefieren.
3. El anfitrión mira su IP de Tailscale (empieza con `100.`), por ejemplo `100.101.102.103`.

Alternativa igual de gratis: **Radmin VPN** (crea una red, comparte nombre y clave; la IP empieza con `26.`).

En la misma casa/red local no hace falta nada: usen la IP local del anfitrión (`192.168.x.x`).

## 3. Jugar

**Anfitrión**
1. Abre el juego → `Esc` (pausa) → **Multijugador** → **Crear partida (anfitrión)**.
2. La primera vez Windows pregunta por el firewall: permite **redes privadas**.
3. Pasa tu IP a tus amigos.

**Invitados**
1. Abre el juego → `Esc` → **Multijugador** → escribe la IP → **Unirse**.
2. Elige tu mecha en el hangar y a pelear.

Atajo por línea de comandos (útil para un acceso directo):
```
EscuadronGaviota.exe -- --host
EscuadronGaviota.exe -- --join=100.101.102.103
```

Puerto: **UDP 24680**.

## Cómo funciona (para el equipo)

| Pieza | Qué hace |
|---|---|
| `autoloads/NetSession.gd` | Crear/unirse/salir (ENet), espacios J1..J4, estado para el menú, atajos `--host` / `--join=IP` |
| `scripts/net/NetGame.gd` | Partida en red: mechas de invitados en el anfitrión, instantáneas, títeres en el cliente, disparos visuales, mejoras y chasis |
| `scripts/net/NetInput.gd` | Entrada remota (`MechaInput`): botones con contador de pulsaciones (no se pierden toques), mover, cámara |
| `scripts/net/NetCodec.gd` | Instantánea binaria (~20/s): mechas, horda (36 zombis), botín y oleada en < 1,3 KB |

- **Autoridad del anfitrión**: daño, IA, oleadas, botín y mejoras ocurren solo en su PC.
- **Cliente = títeres**: su mecha y la horda siguen las instantáneas con corrección suave;
  los disparos se repiten como efecto sin daño.
- **En línea no hay pausa ni hit-stop** (no se puede congelar a los demás).
- Pruebas: grupo `red` del TestRunner (`GODOT_TEST_ONLY=red`) y `tools/net_smoke.sh`
  (anfitrión + 3 invitados reales en localhost).

## Límites conocidos del MVP (siguientes etapas)

- Sin predicción en el cliente: con más de ~120 ms de ping el propio mecha se siente con retraso.
- Si el anfitrión se va, se termina la partida (sin migración de anfitrión).
- Invitado en pantalla táctil: fijar blanco tocando al enemigo y purgar tocando la Temperatura aún no viajan (con teclado/mando sí).
- Efectos sin réplica todavía: ondas de corte de la espada, rastros de fuego y números de daño en el cliente.
- Siguiente paso posible sin costo: relé de **Epic Online Services** (invitar por código, sin VPN).
