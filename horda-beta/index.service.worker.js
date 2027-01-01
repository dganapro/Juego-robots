// La beta se retiró. En los equipos que la tenían instalada, este archivo reemplaza al anterior,
// borra SOLO la caché de la beta y se da de baja. No toca la caché de horda/.
const BETA_PREFIX = 'Escuadron Gaviota BETA-sw-cache-';

self.addEventListener('install', () => self.skipWaiting());

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches
      .keys()
      .then((names) => Promise.all(names.filter((n) => n.startsWith(BETA_PREFIX)).map((n) => caches.delete(n))))
      .then(() => self.registration.unregister()),
  );
});
