'use strict';
/* Smart School — Offline-first PWA service worker */
var VERSION = 'smart-school-1.9.0';
var SHELL_CACHE = VERSION + '-shell';
var RUNTIME_CACHE = VERSION + '-runtime';
var CORE = [
  './',
  './index.html',
  './offline.html',
  './manifest.webmanifest',
  './icon-192.png',
  './icon-512.png',
  './logo.png',
  './favicon.png',
  './favicon.ico',
  './offline.js',
  './supabase-config.js'
];

self.addEventListener('install', function (event) {
  event.waitUntil(
    caches.open(SHELL_CACHE).then(function (cache) {
      var urls = CORE.map(function (url) { return new Request(url, { cache: 'reload' }); });
      return cache.addAll(urls);
    }).then(function () { return self.skipWaiting(); })
  );
});

self.addEventListener('activate', function (event) {
  event.waitUntil(
    caches.keys().then(function (keys) {
      return Promise.all(keys.map(function (key) {
        if (key !== SHELL_CACHE && key !== RUNTIME_CACHE) return caches.delete(key);
        return Promise.resolve(false);
      }));
    }).then(function () { return self.clients.claim(); })
  );
});

function cacheFirst(request) {
  return caches.open(SHELL_CACHE).then(function (cache) {
    return cache.match(request, { ignoreSearch: true }).then(function (cached) {
      if (cached) return cached;
      return fetch(request).then(function (response) {
        if (response && response.ok) cache.put(request, response.clone());
        return response;
      });
    });
  });
}

function staleWhileRevalidate(request, isNavigation) {
  return caches.open(isNavigation ? SHELL_CACHE : RUNTIME_CACHE).then(function (cache) {
    var cacheKey = isNavigation ? './index.html' : request;
    return cache.match(cacheKey, { ignoreSearch: true }).then(function (cached) {
      var network = fetch(request).then(function (response) {
        if (response && response.ok) cache.put(cacheKey, response.clone());
        return response;
      }).catch(function () { return cached; });
      return cached || network;
    });
  });
}

self.addEventListener('fetch', function (event) {
  var request = event.request;
  if (request.method !== 'GET') return;

  if (request.mode === 'navigate') {
    event.respondWith(
      cacheFirst(new Request('./index.html')).then(function (cached) {
        if (cached) {
          staleWhileRevalidate(new Request('./index.html'), true);
          return cached;
        }
        return fetch(request).catch(function () {
          return caches.match('./offline.html');
        });
      })
    );
    return;
  }

  var url;
  try { url = new URL(request.url); } catch (e) { return; }
  var sameOrigin = url.origin === self.location.origin;
  var jsDelivrScript = url.hostname === 'cdn.jsdelivr.net' && (request.destination === 'script' || url.pathname.indexOf('/@supabase/') > -1);
  if (sameOrigin || jsDelivrScript) {
    event.respondWith(staleWhileRevalidate(request, false));
    return;
  }
  /* API calls and other remote services stay network-only. */
});

self.addEventListener('message', function (event) {
  if (event.data && event.data.type === 'SKIP_WAITING') self.skipWaiting();
  if (event.data && event.data.type === 'SS_REGISTER_SYNC' && self.registration.sync) {
    event.waitUntil(self.registration.sync.register('smart-school-sync').catch(function () {}));
  }
});

self.addEventListener('sync', function (event) {
  if (event.tag !== 'smart-school-sync') return;
  event.waitUntil(
    self.clients.matchAll({ type: 'window', includeUncontrolled: true }).then(function (clients) {
      return Promise.all(clients.map(function (client) {
        return client.postMessage({ type: 'SS_SYNC_REQUEST' });
      }));
    })
  );
});

/* ===== Smart School — Web Push ===== */
self.addEventListener('push', function (event) {
  var data = {};
  try { data = event.data ? event.data.json() : {}; } catch (e) { data = { title: 'Smart School', body: (event.data && event.data.text()) || '' }; }
  var title = data.title || 'Smart School';
  var options = {
    body: data.body || '',
    icon: data.icon || './icon-192.png',
    badge: './icon-192.png',
    tag: data.tag || 'smart-school',
    data: { url: data.url || './index.html' }
  };
  event.waitUntil(self.registration.showNotification(title, options));
});

self.addEventListener('notificationclick', function (event) {
  event.notification.close();
  var target = (event.notification.data && event.notification.data.url) || './index.html';
  event.waitUntil(
    self.clients.matchAll({ type: 'window', includeUncontrolled: true }).then(function (clients) {
      for (var i = 0; i < clients.length; i++) {
        var c = clients[i];
        if ('focus' in c && c.url.indexOf(self.location.origin) > -1) { c.focus(); if ('navigate' in c) c.navigate(target); return; }
      }
      return self.clients.openWindow(target);
    })
  );
});

/* v1.2.0: update check via version.json (client fetches it) */
