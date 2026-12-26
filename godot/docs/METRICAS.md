# Métricas automáticas de partida (Vertical slice · Etapa 1)

Nodo `Main/MatchStats` (`scripts/progression/MatchStats.gd`). Escucha señales que ya existían y no cambia ninguna firma, capa ni pool.

## Qué mide

| Métrica | Fuente (señal) |
|---|---|
| Tiempo total, por oleada, por chasis y por forma (robot / vehículo / guardián) | `_process` + `WaveDirector.wave_started / wave_cleared` |
| Golpes iniciados por tipo (combo, heavy, finisher, launcher, aéreo, carga…) y top 3 | `MeleeSystem.attack_started(label)` (**señal nueva**, emitida en `MeleeAttack._start_swing`) |
| Impactos por tipo | `MeleeSystem.hit_landed` + `last_label` |
| Disparos ráfaga / cañón | `WeaponSystem.fired(heavy)` |
| Muertes (total y por oleada) | `MechaController.died` |
| Daño hecho / recibido | `GameFeelManager.impact_registered` |
| Bajas por tipo de zombi | `WaveDirector.zombie_killed` |
| QuickBoost, Full Burst, transformaciones, habilidad de vehículo | `state_changed`, `mode_changed`, `VehicleAbility.used` |
| Rupturas y mejor cadena | `GameFeelManager.break_registered` |
| Piezas equipadas / recicladas | `Build.part_equipped` |

## Dónde queda

- `user://stats/ultima_partida.json` se reescribe al cerrar cada oleada y al terminar.
- `user://stats/historial.json` guarda las últimas 30 partidas y se añade **una sola vez** por partida.
- La partida se cierra con «Salir» del menú de pausa, al cerrar la ventana (`NOTIFICATION_WM_CLOSE_REQUEST`) o con `finish(motivo)`.
- El resumen legible se imprime en consola y se muestra en **Pausa → Estadísticas**, con el botón «Copiar resumen» (texto + JSON al portapapeles).

Ruta real de `user://`:
- Windows: `%APPDATA%\Godot\app_userdata\<proyecto>\stats\`
- Linux: `~/.local/share/godot/app_userdata/<proyecto>/stats/`
- Web: IndexedDB del navegador. Usa «Copiar resumen» para sacar los datos.

## Pruebas (`tests/test_runner.gd`)

- `_test_match_stats` simula una oleada con 3 ligeros, 1 pesado, ráfaga, boost, 2 transformaciones, 1 baja, 1 muerte y 1 ruptura. Verifica contadores, top de golpes, tiempo de la oleada, el resumen y la página de pausa.
- `_test_stats_persist` verifica que `finish()` escribe el JSON con las claves esperadas, que el historial crece 1→2 y que una partida terminada no se duplica. Usa `user://stats_test/` y lo borra al terminar.

## Cómo usar los datos para balancear

- Si `golpes_top` está dominado por `combo`, el pesado o el remate no recompensan lo suficiente.
- Si el tiempo de una oleada se dispara o las muertes se concentran en una, revisa la curva de esa oleada en `WaveDirector`.
- Si `tiempo_por_forma_s.vehiculo` es casi 0, la transformación no aporta en la horda.

## Medición de uso (Telemetry)
Envía a Supabase (`gaviota-salas`) cada oleada que empieza, cada victoria y el final del tutorial, para saber dónde se queda la gente y si vuelve.

- **Qué viaja**: número al azar del equipo, número de la partida, evento, oleada, nivel, segundos, caídas, robot, tipo de equipo (celular, navegador, app), canal (beta, estable, app), versión y si es en línea. Nada más.
- **Cómo se apaga**: Pausa → Estadísticas. Apagarla borra el número; al encenderla se crea otro.
- **Nunca envía** en el editor, en las pruebas ni en una página servida en local.
- **Activarla**: pegar `tools/online/medicion.sql` en el SQL Editor del proyecto. Hasta entonces el juego recibe un 404 y no vuelve a intentarlo en esa sesión.
- **Leerla** (SQL Editor): `select * from medicion.resumen;`, `medicion.abandono;`, `medicion.por_equipo;`.
