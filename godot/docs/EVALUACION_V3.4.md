# Evaluación de la v3.4 · Escuadrón Gaviota (modo Horda)

**Veredicto:** como prototipo técnico, 8/10. Como juego, 4,5/10.
Para que se sienta como Gundam Breaker 4 falta arte, animación y pruebas con jugadores, no más sistemas.

## Fortalezas

| Área | Por qué |
|---|---|
| Arquitectura | Sistemas separados (movimiento, armas, espada, piezas, oleadas, HUD) y datos en `.tres` aparte del código. Agregar un chasis es barato: el IGNIS-01 entró sin romper nada |
| Pruebas | 34 pruebas automáticas que juegan de verdad (combos, transformaciones, ruptura, pausa) |
| Rendimiento | `.pck` de 1,45 MB, sin texturas, efectos y enemigos reutilizados, calidad ajustable; funciona en web y móvil |
| Variedad de mecánicas | 5 chasis con robot y vehículo, árbol de golpes estilo GB4, piezas, ruptura y Full Burst |
| Distribución | Versión web instalable en GitHub Pages (pantalla completa en el celular) |

## Lo que frena (de mayor a menor)

1. **Se ve y se mueve como prototipo.** Los mechas son bloques biselados y la animación es rotar articulaciones por código. La contundencia de GB4 viene de animaciones hechas a mano (anticipación, impacto, recuperación). Es el mayor límite.
2. **Nadie lo ha jugado en serio.** Las pruebas confirman que las mecánicas funcionan, no que sean divertidas. Todos los números de balance son estimaciones sin datos de juego.
3. **Muchos sistemas, poca profundidad.** Se agregaron 5 chasis, 10 formas y 10 habilidades antes de comprobar que el ciclo base (oleada → romper → pieza) engancha. Faltan un jefe, más enemigos, más arenas y progresión entre partidas.
4. **La ruptura es simplificada.** GB4 rompe zonas concretas de enemigos grandes (brazo, cabeza, mochila), cada una con su pieza. Aquí es una barra única por zombi.
5. **Audio a medias.** Efectos provisionales y sin música.
6. **Deuda en el código:**
   - archivos demasiado grandes (HUD 1054 líneas, MechaController 916, Zombie 804);
   - llamadas a funciones y datos internos de otras clases (por ejemplo `hud._open_hangar()`);
   - pruebas que dependen del tiempo (la pausa al impactar ya provocó fallos falsos) y tardan unos 3 minutos.
7. **Proceso:**
   - se sube directo a `main` sin que GitHub corra las pruebas;
   - las escenas se generan por código (`SceneBuilder`), así que una edición en el editor de Godot se pierde al regenerarlas.
8. **Descarga web pesada:** el motor pesa 39,5 MB (unos 9 MB comprimidos).
9. **Móvil sin probar en un equipo real:** unos 15 botones táctiles, probablemente demasiados.

## Próximos pasos, en orden

1. Jugarlo 30 minutos y anotar qué aburre, qué confunde y qué se siente flojo.
2. Hacer el GV-3 completo con modelo y animaciones reales (AnimationPlayer con 8 a 10 animaciones clave) como estándar de calidad, antes de los otros 4 chasis.
3. Un jefe con zonas rompibles.
4. Pasada de audio: impactos con más peso, música de combate y sonido distinto por arma.
5. Mantenimiento:
   - que GitHub corra las pruebas en cada subida;
   - dividir HUD, MechaController y Zombie;
   - pruebas que no dependan del tiempo;
   - decidir si la fuente de verdad son las escenas del editor o el generador por código.

**Recomendación:** congelar sistemas nuevos y dedicar la siguiente etapa a sensación y contenido.
