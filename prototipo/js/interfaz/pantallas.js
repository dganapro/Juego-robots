/**
 * Pantallas: menú, selección de piloto, pausa, fin de partida.
 * Script clásico: comparte el ámbito global con los demás archivos de js/ (ver README).
 */
// ---------- pantallas ----------
const controlsHTML = () =>
  TOUCH
    ? `<ul><li>Pulgar izquierdo en cualquier parte de la izquierda: joystick. Empújalo al máximo para turbo.</li><li>Arrastra en la mitad derecha para apuntar. IZQ y DER disparan cada brazo.</li><li>MODO, HAB., ESPADA, BLANCO, MISIL, TURBO y SUBIR sobre los botones de disparo.</li></ul>`
    : `<ul class="keys"><li><kbd>Ratón</kbd> apuntar</li><li><kbd>Clic izq.</kbd> brazo izquierdo</li><li><kbd>Clic der.</kbd> brazo derecho</li><li><kbd>Tab</kbd> cambiar blanco</li><li><kbd>V</kbd> espada</li><li><kbd>E</kbd> habilidad</li><li><kbd>F</kbd> misiles</li><li><kbd>Shift</kbd> turbo</li><li><kbd>G</kbd>/<kbd>H</kbd> tomar arma</li><li><kbd>R</kbd> recargar</li><li><kbd>WASD</kbd> moverte</li><li><kbd>Espacio</kbd> subir/saltar</li><li><kbd>1</kbd><kbd>2</kbd><kbd>3</kbd>/<kbd>Q</kbd> modo</li><li><kbd>Esc</kbd> pausa</li></ul>`;
function showCard(html, btn, fn) {
  $('card').innerHTML = html + `<button id="go">${btn}</button>`;
  $('overlay').hidden = false;
  $('go').onclick = fn;
  $('card').scrollTop = 0;
  $('go').focus({ preventScroll: true });
}
const GV_TXT = `<p>Pilotea el GV‑3 con un arma en cada brazo. Fija blancos, cambia de forma en pleno combate y arranca las armas de los enemigos caídos.</p>
  <ul><li><b>1 · CAZA</b> Vuelo rápido. <i>Barrena:</i> giro evasivo, inmune.</li>
  <li><b>2 · GUARDIÁN</b> Flota libre y recarga misiles al doble. <i>Escudo:</i> devuelve disparos.</li>
  <li><b>3 · ROBOT</b> Camina, salta, resiste. <i>Cañón de riel:</i> rayo que atraviesa todo.</li>
  <li><b>COLOSO</b> Cada 4 oleadas. Destruye sus 4 módulos de armas para exponer el núcleo.</li></ul>`;
const SR_TXT = `<p>Humanoide de combate cercano. Su núcleo alimenta tres perfiles tácticos. Si el núcleo llega a cero, queda vulnerable mientras se enfría.</p>
  <ul><li><b>1 · ESTÁNDAR</b> Equilibrado y recarga el núcleo. <i>Ráfaga de pulso:</i> 12 disparos dirigidos.</li>
  <li><b>2 · ASALTO</b> Doble velocidad, blanco más pequeño y el brazo izquierdo corta con la espada. Gasta núcleo rápido. <i>Esquiva relámpago:</i> salto lateral inmune.</li>
  <li><b>3 · BLINDAJE</b> Lento, con escudo frontal que absorbe disparos y los devuelve en ráfagas. <i>Descarga estática:</i> onda que daña y borra proyectiles.</li></ul>`;
const TT_TXT = `<p>Transporte blindado que se reconfigura en combate. Sin armas en los brazos salvo en vuelo: cada forma pelea a su manera.</p>
  <ul><li><b>1 · VEHÍCULO</b> Velocidad al 300 %, atropella a los enemigos comunes sin recibir daño. La parrilla se abre y revela un <i>cañón de plasma</i> que atraviesa varios blancos y rompe el blindaje del Coloso. Frenar fuerte (S) provoca un <i>derrape</i> con onda expansiva.</li>
  <li><b>2 · GUARDIÁN</b> Espada de alta frecuencia (clic izq.) y escudo geométrico (mantén clic der.) que absorbe todo el daño frontal y lo acumula. Al soltarlo, lanza una <i>onda de tajo</i> que barre la pantalla.</li>
  <li><b>3 · VUELO</b> Alas de energía y propulsores dorsales. <i>Dash estelar</i> (E) en cualquier dirección sin enfriamiento y una estela de fuego que quema a quien la cruce.</li></ul>`;
const T1_TXT = `<p>Coloso de asalto naval de casco pesado. No se transforma: su núcleo de plasma alimenta tres habilidades que se activan con <i>1, 2 y 3</i> (o eligiendo con Q y lanzando con E).</p>
  <ul><li><b>1 · CARGA NAVAL</b> Embiste al 300 % de velocidad, inmune a choques con enemigos comunes. Al chocar o cancelar (1 otra vez) suelta una onda de frenado.</li>
  <li><b>2 · CAÑÓN DE TORMENTA</b> Los antebrazos se despliegan como cañones de doble tubo y el mecha corre al 400 % de velocidad mientras lanza 10 pulsos en cono que disuelven escudos y borran proyectiles.</li>
  <li><b>3 · SOBRECARGA</b> Requiere 70 % de núcleo. El núcleo gira al 300 %, es invulnerable de frente y lanza un tajo de 360° que barre la pantalla. Luego queda 3 s sobrecalentado y vulnerable.</li></ul>`;
function showMenu() {
  const sr = CH === 1;
  showCard(
    `<p class="tag">Sector 7 · Ciudad en ruinas</p><h1>Escuadrón Gaviota</h1>
  <div class="chars"><button class="ch${CH === 0 ? ' on' : ''}" data-c="0"><b>GV‑3 GAVIOTA</b><small>Transformable · caza, guardián, robot</small></button><button class="ch${sr ? ' on' : ''}" data-c="1"><b>SR‑5 CENTELLA</b><small>Humanoide · perfiles tácticos</small></button><button class="ch${CH === 2 ? ' on' : ''}" data-c="2"><b>TITÁN‑V</b><small>Vehículo · guardián · vuelo</small></button><button class="ch${CH === 3 ? ' on' : ''}" data-c="3"><b>TITÁN‑01</b><small>Coloso naval · núcleo de plasma</small></button></div>
  ${[GV_TXT, SR_TXT, TT_TXT, T1_TXT].at(CH)}<h2>Controles</h2>${controlsHTML()}${document.fullscreenEnabled ? '<button id="fs" class="ghost">Pantalla completa</button>' : ''}`,
    'Despegar',
    startGame,
  );
  const f = $('fs');
  if (f) f.onclick = () => goFull(true);
  document.querySelectorAll('.card .ch').forEach(
    (b) =>
      (b.onclick = () => {
        if (+b.dataset.c !== CH) {
          setChar(+b.dataset.c);
          showT = 0;
        }
        showMenu();
      }),
  );
}
function showPause() {
  showCard(
    `<p class="tag">Misión en pausa</p><h1>Pausa</h1><p>Oleada ${wave} · ${score.toLocaleString('es-CL')} puntos</p>`,
    'Continuar',
    resume,
  );
}
function showOver() {
  $('hud').hidden = true;
  $('touch').hidden = true;
  showCard(
    `<p class="tag">Señal perdida · Oleada ${wave}</p><h1>Fin de misión</h1><p>Puntaje: <b>${score.toLocaleString('es-CL')}</b><br>Mejor marca: <b>${best.toLocaleString('es-CL')}</b></p>`,
    'Relanzar',
    startGame,
  );
}
function lockMouse() {
  if (!TOUCH) {
    try {
      const r = canvas.requestPointerLock();
      if (r && r.catch) r.catch(() => {});
    } catch (e) {}
  }
}
function goFull(show) {
  if (document.fullscreenElement || !document.fullscreenEnabled) return;
  try {
    const r = document.documentElement.requestFullscreen();
    if (r && r.then)
      r.then(() => {
        try {
          const o = screen.orientation && screen.orientation.lock && screen.orientation.lock('landscape');
          if (o && o.catch) o.catch(() => {});
        } catch (e) {}
      }).catch(() => {
        const f = $('fs');
        if (f && show) f.hidden = true;
      });
  } catch (e) {}
}
let firstRun = true;
function startGame() {
  if (TOUCH) goFull(false);
  reset();
  state = 'play';
  $('overlay').hidden = true;
  $('hud').hidden = false;
  $('touch').hidden = !TOUCH;
  HUD.boot(firstRun ? 1.6 : 0.6);
  firstRun = false;
  lockMouse();
}
function resume() {
  state = 'play';
  $('overlay').hidden = true;
  lockMouse();
}
