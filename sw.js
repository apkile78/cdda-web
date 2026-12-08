/* CDDA offline PWA + cross-origin isolation service worker. */
const CACHE_NAME = 'cdda-cache-VERSION';
const PRECACHE_FILES = [
  'index.html',
  'cataclysm-tiles.js',
  'cataclysm-tiles.wasm',
  'cataclysm-tiles.data',
  'cataclysm-tiles.data.js',
  'error-overlay.js',
  'manifest.webmanifest',
  'icon.png',
  'icon-192.png'
];
const scopeUrl = new URL(self.registration.scope);
const precacheUrls = PRECACHE_FILES.map(path => new URL(path, scopeUrl).href);

self.addEventListener('install', event => {
  // Fetch sequentially: the game data bundle can be large on ChromeOS devices.
  // A failed download removes the partial cache and rejects installation.
  event.waitUntil((async () => {
    const cache = await caches.open(CACHE_NAME);
    try {
      for (const url of precacheUrls) {
        await cache.add(url);
      }
    } catch (error) {
      await caches.delete(CACHE_NAME);
      throw error;
    }
  })());
});

self.addEventListener('activate', event => {
  event.waitUntil((async () => {
    const names = await caches.keys();
    await Promise.all(names
      .filter(name => name.startsWith('cdda-cache-') && name !== CACHE_NAME)
      .map(name => caches.delete(name)));
    await self.clients.claim();
  })());
});

function withIsolationHeaders(response) {
  if (!response || response.type === 'opaque' || response.status === 0) return response;
  const headers = new Headers(response.headers);
  headers.set('Cross-Origin-Opener-Policy', 'same-origin');
  headers.set('Cross-Origin-Embedder-Policy', 'require-corp');
  headers.set('Cross-Origin-Resource-Policy', 'cross-origin');
  return new Response(response.body, {
    status: response.status,
    statusText: response.statusText,
    headers
  });
}

async function handleRequest(request) {
  const requestUrl = new URL(request.url);
  const isSameOrigin = requestUrl.origin === scopeUrl.origin;

  // Always serve the app shell from the precache for navigations, including
  // project-root navigations and cached responses, then add isolation headers.
  if (request.mode === 'navigate') {
    const shellUrl = new URL('index.html', scopeUrl).href;
    const cachedShell = await caches.match(shellUrl);
    if (cachedShell) return withIsolationHeaders(cachedShell);
    return withIsolationHeaders(await fetch(request));
  }

  if (request.method === 'GET' && isSameOrigin) {
    const cached = await caches.match(request);
    if (cached) return withIsolationHeaders(cached);
  }
  return withIsolationHeaders(await fetch(request));
}

self.addEventListener('fetch', event => {
  const request = event.request;
  if (request.method !== 'GET') return;
  if (request.cache === 'only-if-cached' && request.mode !== 'same-origin') return;
  event.respondWith(handleRequest(request));
});
