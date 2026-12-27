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

self.addEventListener('fetch', (event) => {
  const request = event.request;
  if (request.method !== 'GET') {
    return;
  }
  const url = new URL(request.url);
  if (url.origin !== self.location.origin) {
    // OCR and other configured HTTP APIs are never intercepted.
    return;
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
