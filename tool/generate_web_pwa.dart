import 'dart:convert';
import 'dart:io';

/// Generates an offline-first service worker after `flutter build web`.
///
/// Current Flutter releases generate a deprecated self-unregistering worker.
/// This generator keeps the same output filename and registration path while
/// precaching the PWA shell, Web SQLite runtime and UI assets.
void main() {
  final Directory webRoot = Directory('build/web');
  if (!webRoot.existsSync()) {
    stderr.writeln('build/web does not exist. Run flutter build web first.');
    exitCode = 2;
    return;
  }

  final String rootPath = webRoot.absolute.path.replaceAll('\\', '/');
  final List<String> files =
      webRoot
          .listSync(recursive: true, followLinks: false)
          .whereType<File>()
          .map((File file) => file.absolute.path.replaceAll('\\', '/'))
          .map((String path) => path.substring(rootPath.length + 1))
          .where(_shouldPrecache)
          .toList()
        ..sort();

  final String buildIdFile = 'build/web/.last_build_id';
  final String buildId = File(buildIdFile).existsSync()
      ? File(buildIdFile).readAsStringSync().trim()
      : '';
  final String buildStamp = DateTime.now().toUtc().millisecondsSinceEpoch.toString();
  final String version = buildId.isEmpty ? buildStamp : '$buildId-$buildStamp';
  final String worker = _workerSource(version, files);
  File('build/web/flutter_service_worker.js').writeAsStringSync(worker);
  _configureHostedCanvasKit();
  stdout.writeln(
    'Generated offline PWA worker with ${files.length} precached files '
    '($version).',
  );
}

bool _shouldPrecache(String path) {
  final String normalized = path.toLowerCase();
  if (normalized == 'flutter_service_worker.js') {
    return false;
  }
  if (normalized.endsWith('.map') ||
      normalized.endsWith('.symbols') ||
      normalized.endsWith('.deps')) {
    return false;
  }
  // CanvasKit has several browser-specific builds. The service worker caches
  // only the variant actually used after startup instead of downloading all
  // variants during installation.
  if (normalized.startsWith('canvaskit/')) {
    return false;
  }
  // Native PP-OCRv5 models are not used by the Web OCR adapter.
  if (normalized.startsWith('assets/assets/models/')) {
    return false;
  }
  return true;
}

String _workerSource(String version, List<String> files) {
  final String safeVersion = Uri.encodeComponent(version);
  return '''
'use strict';
const CACHE_NAME = 'airport-ledger-pwa-$safeVersion';
const PRECACHE_URLS = ${jsonEncode(files)};

self.addEventListener('install', (event) => {
  event.waitUntil((async () => {
    const cache = await caches.open(CACHE_NAME);
    await Promise.all(PRECACHE_URLS.map(async (url) => {
      try {
        await cache.add(new Request(url, { cache: 'reload' }));
      } catch (error) {
        console.warn('PWA precache skipped:', url, error);
      }
    }));
    await self.skipWaiting();
  })());
});

self.addEventListener('activate', (event) => {
  event.waitUntil((async () => {
    const keys = await caches.keys();
    await Promise.all(keys
      .filter((key) => key.startsWith('airport-ledger-pwa-') && key !== CACHE_NAME)
      .map((key) => caches.delete(key)));
    await self.clients.claim();
  })());
});

self.addEventListener('message', (event) => {
  const data = event.data || {};
  if (data.type !== 'cache-resources' || !Array.isArray(data.urls)) {
    return;
  }
  event.waitUntil((async () => {
    const cache = await caches.open(CACHE_NAME);
    await Promise.all(data.urls.map(async (url) => {
      try {
        const response = await fetch(url, { cache: 'reload' });
        if (response.ok) {
          await cache.put(url, response.clone());
        }
      } catch (error) {
        console.warn('PWA runtime cache skipped:', url, error);
      }
    }));
  })());
});

self.addEventListener('fetch', (event) => {
  const request = event.request;
  if (request.method !== 'GET') {
    return;
  }
  const url = new URL(request.url);
  const isCanvasKit = /\\/canvaskit\\.(?:js|wasm)\$/.test(url.pathname);
  if (url.origin !== self.location.origin) {
    if (!isCanvasKit) {
      // OCR and other configured HTTP APIs are never intercepted.
      return;
    }
  }

  if (request.mode === 'navigate') {
    event.respondWith((async () => {
      const cache = await caches.open(CACHE_NAME);
      try {
        const fresh = await fetch(request);
        if (fresh.ok) {
          await cache.put('index.html', fresh.clone());
        }
        return fresh;
      } catch (_) {
        return (await cache.match('index.html')) || Response.error();
      }
    })());
    return;
  }

  event.respondWith((async () => {
    const cache = await caches.open(CACHE_NAME);
    const cached = await cache.match(request);
    if (cached) {
      return cached;
    }
    const response = await fetch(request);
    if (response.ok) {
      await cache.put(request, response.clone());
    }
    return response;
  })());
});
''';
}

void _configureHostedCanvasKit() {
  final String cdnBase = Platform.environment['CANVASKIT_CDN_BASE']?.trim() ?? '';
  final File bootstrapFile = File('build/web/flutter_bootstrap.js');
  String bootstrap = bootstrapFile.readAsStringSync();
  const String canvasNeedle = 'let f=U(t,i);';
  if (!bootstrap.contains(canvasNeedle)) {
    throw StateError(
      'Flutter bootstrap format changed; cannot configure CanvasKit fallback.',
    );
  }
  bootstrap = bootstrap.replaceFirst(
    canvasNeedle,
    'let f=window.__ledgerCanvasKitBaseUrl||U(t,i);',
  );
  bootstrapFile.writeAsStringSync(bootstrap);

  final File indexFile = File('build/web/index.html');
  String index = indexFile.readAsStringSync();
  const String bootstrapTag = '<script src="flutter_bootstrap.js" async></script>';
  if (!index.contains(bootstrapTag)) {
    throw StateError('index.html bootstrap tag is missing.');
  }
  final String bootScript =
      '''
  <script>
    (async function bootFlutter() {
      const loading = document.querySelector('#loading');
      if (loading) {
        loading.textContent = '正在加载离线渲染组件（首次约 10–20 秒）…';
      }
      const cdnBase = ${jsonEncode(cdnBase)};
      let canvasKitBase = 'canvaskit/';
      if (cdnBase) {
        const controller = new AbortController();
        const timer = setTimeout(() => controller.abort(), 3500);
        try {
          const probe = await fetch(cdnBase + 'chromium/canvaskit.js', {
            method: 'HEAD',
            cache: 'no-store',
            signal: controller.signal
          });
          if (probe.ok) {
            canvasKitBase = cdnBase;
          }
        } catch (_) {
          // Fall back to the CanvasKit copy hosted by this site.
          if (loading) {
            loading.textContent = '当前网络较慢，正在从本站加载渲染组件…';
          }
        } finally {
          clearTimeout(timer);
        }
      }
      window.__ledgerCanvasKitBaseUrl = canvasKitBase;
      await new Promise((resolve, reject) => {
        const script = document.createElement('script');
        script.src = 'flutter_bootstrap.js';
        script.async = true;
        script.onload = resolve;
        script.onerror = reject;
        document.body.appendChild(script);
      });

      (async () => {
        for (let i = 0; i < 180 && !window.flutterCanvasKitLoaded; i += 1) {
          await new Promise((resolve) => setTimeout(resolve, 500));
        }
        if (!window.flutterCanvasKitLoaded) {
          return;
        }
        try {
          await window.flutterCanvasKitLoaded;
          for (let i = 0;
               i < 240 && !document.querySelector('flt-glass-pane,flt-scene-host');
               i += 1) {
            await new Promise((resolve) => setTimeout(resolve, 500));
          }
          const urls = performance.getEntriesByType('resource')
            .map((entry) => entry.name)
            .filter((url) => /canvaskit\\.(js|wasm)(?:\\?|\$)/.test(url));
          if (urls.length > 0 && 'serviceWorker' in navigator) {
            const swUrl = new URL('flutter_service_worker.js', document.baseURI).href;
            await navigator.serviceWorker.register(swUrl);
            const registration = await navigator.serviceWorker.ready;
            registration.active?.postMessage({
              type: 'cache-resources',
              urls
            });
          }
        } catch (_) {
          // The app remains usable online when optional offline caching fails.
        }
      })();
    })();
  </script>''';
  index = index.replaceFirst(bootstrapTag, bootScript);
  indexFile.writeAsStringSync(index);
}
