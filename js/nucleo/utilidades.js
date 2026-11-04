/**
 * Utilidades matemáticas (lerp, clamp, ss, pick), vectores y detección táctil.
 * Script clásico: comparte el ámbito global con los demás archivos de js/ (ver README).
 */
if (!window.THREE) {
  document.getElementById('card').innerHTML =
    '<h1>Sin 3D</h1><p>No se pudo cargar el motor 3D. Revisa tu conexión y recarga la página.</p>';
  throw new Error('THREE no cargó');
}
const PI = Math.PI,
  V = (x = 0, y = 0, z = 0) => new THREE.Vector3(x, y, z);
const lerp = (a, b, t) => a + (b - a) * t,
  clamp = (v, a, b) => Math.max(a, Math.min(b, v));
const ss = (a, b, x) => {
  const t = clamp((x - a) / (b - a), 0, 1);
  return t * t * (3 - 2 * t);
};
const pick = (a) => a[Math.floor(Math.random() * a.length)];
let TOUCH =
  matchMedia('(pointer: coarse)').matches ||
  (navigator.maxTouchPoints > 0 && matchMedia('(hover: none)').matches);
if (TOUCH) document.body.classList.add('touch');
const stage = document.getElementById('stage');
