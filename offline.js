(function () {
  'use strict';

  var DB_NAME = 'smart-school-offline-v1';
  var STORE = 'kv';
  var SNAPSHOT_KEY = 'pendingSnapshot';
  var OPS_KEY = 'pendingOps';
  var LAST_SAVE_KEY = 'lastLocalSave';
  var LAST_SYNC_KEY = 'lastSync';
  var LAST_ERROR_KEY = 'lastError';

  var dbPromise = null;
  var executor = null;
  var syncing = null;
  var pendingSnapshot = null;
  var pendingCount = 0;
  var lastError = '';

  function openDB() {
    if (dbPromise) return dbPromise;
    dbPromise = new Promise(function (resolve, reject) {
      var request = indexedDB.open(DB_NAME, 1);
      request.onupgradeneeded = function () {
        var db = request.result;
        if (!db.objectStoreNames.contains(STORE)) db.createObjectStore(STORE, { keyPath: 'key' });
      };
      request.onsuccess = function () { resolve(request.result); };
      request.onerror = function () { reject(request.error); };
    });
    return dbPromise;
  }

  function requestPromise(request) {
    return new Promise(function (resolve, reject) {
      request.onsuccess = function () { resolve(request.result); };
      request.onerror = function () { reject(request.error); };
    });
  }

  function getItem(key) {
    return openDB().then(function (db) {
      return requestPromise(db.transaction(STORE, 'readonly').objectStore(STORE).get(key));
    }).then(function (record) {
      return record ? record.value : null;
    }).catch(function () { return null; });
  }

  function setItem(key, value) {
    return openDB().then(function (db) {
      return requestPromise(db.transaction(STORE, 'readwrite').objectStore(STORE).put({ key: key, value: value }));
    }).catch(function () {});
  }

  function deleteItem(key) {
    return openDB().then(function (db) {
      return requestPromise(db.transaction(STORE, 'readwrite').objectStore(STORE).delete(key));
    }).catch(function () {});
  }

  function cloneSnapshot(snapshot) {
    if (!snapshot) return null;
    try { return JSON.parse(JSON.stringify(snapshot)); } catch (e) { return snapshot; }
  }

  function queue(snapshot) {
    var copy = cloneSnapshot(snapshot);
    if (!copy) return Promise.resolve(false);
    return Promise.all([
      setItem(SNAPSHOT_KEY, copy),
      setItem(LAST_SAVE_KEY, new Date().toISOString())
    ]).then(function () {
      pendingSnapshot = copy;
      return getItem(OPS_KEY).then(function (ops) {
        pendingCount = (ops || 0) + 1;
        return setItem(OPS_KEY, pendingCount);
      });
    }).then(function () {
      updateBadge();
      registerBackgroundSync();
      if (navigator.onLine) syncNow();
      return true;
    });
  }

  function clearPending() {
    return Promise.all([
      deleteItem(SNAPSHOT_KEY),
      setItem(OPS_KEY, 0),
      setItem(LAST_SYNC_KEY, new Date().toISOString()),
      setItem(LAST_ERROR_KEY, '')
    ]).then(function () {
      pendingSnapshot = null;
      pendingCount = 0;
      lastError = '';
    });
  }

  function refreshStatus() {
    return Promise.all([getItem(SNAPSHOT_KEY), getItem(OPS_KEY), getItem(LAST_ERROR_KEY)]).then(function (values) {
      pendingSnapshot = values[0] || null;
      pendingCount = values[1] || 0;
      lastError = values[2] || '';
      updateBadge();
      return true;
    });
  }

  function syncNow() {
    if (syncing) return syncing;
    var task = refreshStatus().then(function () {
      if (!pendingSnapshot || !executor) return false;
      updateBadge();
      return Promise.resolve(executor(pendingSnapshot)).then(function (result) {
        if (result && (result.ok === false || result.error)) throw new Error(result.error || 'Sync failed');
        return clearPending().then(function () {
          updateBadge();
          return true;
        });
      }).catch(function (error) {
        lastError = String(error && error.message ? error.message : error);
        setItem(LAST_ERROR_KEY, lastError);
        updateBadge();
        return false;
      });
    });
    syncing = task;
    task.then(function () { if (syncing === task) syncing = null; updateBadge(); });
    return task;
  }

  function setExecutor(fn) {
    executor = fn;
    updateBadge();
    if (pendingSnapshot && navigator.onLine) syncNow();
  }

  function registerBackgroundSync() {
    if (!('serviceWorker' in navigator) || !('SyncManager' in window)) return;
    navigator.serviceWorker.ready.then(function (registration) {
      if (registration && registration.sync) return registration.sync.register('smart-school-sync').catch(function () {});
      return null;
    }).catch(function () {});
  }

  function installBadge() {
    if (document.getElementById('ss-offline-badge')) return;
    var style = document.createElement('style');
    style.textContent =
      '#ss-offline-badge{position:fixed;z-index:55;bottom:72px;right:12px;max-width:min(92vw,420px);display:flex;align-items:center;gap:.5rem;background:var(--surface,#fff);color:var(--ink,#1F2A37);border:1px solid var(--line,#D6E2F0);border-radius:14px;padding:.5rem .6rem;box-shadow:0 10px 28px rgba(31,42,55,.18);font-size:.82rem;line-height:1.4}' +
      '#ss-offline-badge button{flex:none;border:0;border-radius:10px;padding:.45rem .7rem;background:var(--brand,#1F5FA8);color:#fff;font-weight:700;cursor:pointer}' +
      '#ss-offline-badge button[disabled]{opacity:.5;cursor:not-allowed}' +
      '#ss-offline-badge .ss-off-dot{flex:none;width:9px;height:9px;border-radius:50%;background:#1E6B3F}' +
      '#ss-offline-badge.offline .ss-off-dot{background:#A3322A}';
    document.head.appendChild(style);

    var badge = document.createElement('div');
    badge.id = 'ss-offline-badge';
    badge.setAttribute('role', 'status');
    badge.innerHTML = '<span class="ss-off-dot" aria-hidden="true"></span><span class="ss-off-msg"></span><button type="button">مزامنة الآن</button>';
    document.body.appendChild(badge);
    badge.querySelector('button').addEventListener('click', function () { syncNow(); });
  }

  function updateBadge() {
    installBadge();
    var badge = document.getElementById('ss-offline-badge');
    if (!badge) return;
    var message = badge.querySelector('.ss-off-msg');
    var button = badge.querySelector('button');
    var online = navigator.onLine;
    var text;
    if (!executor) text = 'الوضع المحلي — البيانات محفوظة على هذا الجهاز';
    else if (!online) text = 'غير متصل — تُحفظ البيانات في الهاتف وتُرفع تلقائيًا';
    else if (syncing) text = 'جارٍ رفع التغييرات المعلقة…';
    else if (pendingCount > 0) text = 'متصل — ' + pendingCount + ' تحديث بانتظار الرفع';
    else if (lastError) text = 'تعذر الرفع مؤقتًا — سيُعاد تلقائيًا عند الاتصال';
    else text = 'متصل — كل البيانات محفوظة';
    message.textContent = text;
    badge.classList.toggle('offline', !online);
    button.disabled = !executor || !online || pendingCount === 0 || !!syncing;
  }

  window.SS_OFFLINE = {
    queue: queue,
    syncNow: syncNow,
    setExecutor: setExecutor,
    refreshStatus: refreshStatus,
    hasPending: function () { return !!pendingSnapshot || pendingCount > 0; },
    get pendingCount() { return pendingCount; }
  };

  window.addEventListener('online', function () { updateBadge(); syncNow(); });
  window.addEventListener('offline', updateBadge);
  document.addEventListener('visibilitychange', function () {
    if (!document.hidden) { refreshStatus(); if (navigator.onLine) syncNow(); }
  });
  window.addEventListener('message', function (event) {
    if (event.data && event.data.type === 'SS_SYNC_REQUEST' && navigator.onLine) syncNow();
  });

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', function () { installBadge(); refreshStatus(); });
  } else {
    installBadge();
    refreshStatus();
  }
})();
