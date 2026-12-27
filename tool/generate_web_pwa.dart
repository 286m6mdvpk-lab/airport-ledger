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
  _removeUnusedNativeModels(webRoot);
  _removeUnusedCanvasKitVariants(webRoot);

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

void _removeUnusedNativeModels(Directory webRoot) {
  // PP-OCRv5 ONNX files are bundled for Android/iOS. Flutter Web calls the
  // configured HTTP OCR endpoint, so shipping the 40+ MB native models in the
  // Pages artifact only slows deployment and first-load caching.
  final Directory models = Directory(
    '${webRoot.path.replaceAll('\\', '/')}/assets/assets/models',
  );
  if (models.existsSync()) {
    models.deleteSync(recursive: true);
  }
}

void _removeUnusedCanvasKitVariants(Directory webRoot) {
  final Directory canvasKit = Directory(
    '${webRoot.path.replaceAll('\\', '/')}/canvaskit',
  );
  if (!canvasKit.existsSync()) {
    return;
  }
  const Set<String> keep = <String>{
    'canvaskit.js',
    'canvaskit.wasm',
    'chromium/canvaskit.js',
    'chromium/canvaskit.wasm',
  };
  for (final FileSystemEntity entity in canvasKit.listSync()) {
    final String relative = entity.path
        .substring(canvasKit.path.length)
        .replaceAll('\\', '/')
        .replaceFirst(RegExp(r'^/+'), '');
    if (entity is File && keep.contains(relative)) {
      continue;
    }
    if (entity is Directory && relative == 'chromium') {
      for (final FileSystemEntity child in entity.listSync()) {
        final String childRelative = '$relative/${child.uri.pathSegments.last}';
        if (child is File && keep.contains(childRelative)) {
          continue;
        }
        if (child is Directory) {
          child.deleteSync(recursive: true);
        } else if (child is File) {
          child.deleteSync();
        }
      }
      continue;
    }
    if (entity is Directory) {
      entity.deleteSync(recursive: true);
    } else if (entity is File) {
      entity.deleteSync();
    }
  }
}

bool _shouldPrecache(String path) {
  final String normalized = path.toLowerCase();
  if (normalized == 'flutter_service_worker.js') {
    return false;
  }
  // The entrypoint and large PDF font are cached after the UI becomes usable,
  // so slow first-time downloads never block service-worker activation.
  if (normalized == 'main.dart.js' || normalized.endsWith('/notosanssc-vf.ttf')) {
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
  const isRuntimeCdn = /\\/cdn_runtime\\/main\\.dart\\.js\$/.test(url.pathname);
  if (url.origin !== self.location.origin) {
    if (!isCanvasKit && !isRuntimeCdn) {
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
  final String mainJsCdn = Platform.environment['MAIN_JS_CDN_URL']?.trim() ?? '';
  final File bootstrapFile = File('build/web/flutter_bootstrap.js');
  String bootstrap = bootstrapFile.readAsStringSync();
  const String canvasNeedle = 'let f=U(t,i);';
  const String canvasPatched = 'let f=window.__ledgerCanvasKitBaseUrl||U(t,i);';
  if (bootstrap.contains(canvasNeedle)) {
    bootstrap = bootstrap.replaceFirst(canvasNeedle, canvasPatched);
  } else if (!bootstrap.contains(canvasPatched)) {
    throw StateError(
      'Flutter bootstrap format changed; cannot configure CanvasKit fallback.',
    );
  }
  const String mainNeedle = 'let d=e.mainJsPath??"main.dart.js",u=w(a,d);';
  const String mainPatched =
      'let d=window.__ledgerMainJsUrl||(e.mainJsPath??"main.dart.js"),u=w(a,d);';
  if (bootstrap.contains(mainNeedle)) {
    bootstrap = bootstrap.replaceFirst(mainNeedle, mainPatched);
  } else if (!bootstrap.contains(mainPatched)) {
    throw StateError(
      'Flutter bootstrap main entry format changed; cannot configure CDN.',
    );
  }
  bootstrapFile.writeAsStringSync(bootstrap);

  final File indexFile = File('build/web/index.html');
  String index = indexFile.readAsStringSync();
  const String bootstrapTag = '<script src="flutter_bootstrap.js" async></script>';
  if (!index.contains(bootstrapTag) &&
      !index.contains('// airport-ledger-boot-configured') &&
      !index.contains('bootFlutter()')) {
    throw StateError('index.html bootstrap tag is missing.');
  }
  final String bootScript =
      '''
  <script>
    // airport-ledger-boot-configured
    (async function bootFlutter() {
      const loading = document.querySelector('#loading');
      if (loading) {
        loading.textContent = '正在加载离线渲染组件（首次约 10–20 秒）…';
      }
      const cdnBase = ${jsonEncode(cdnBase)};
      const mainCdn = ${jsonEncode(mainJsCdn)};
      let canvasKitBase = 'canvaskit/';
      let mainJsUrl = 'main.dart.js';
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
      if (mainCdn) {
        const controller = new AbortController();
        const timer = setTimeout(() => controller.abort(), 3500);
        try {
          const probe = await fetch(mainCdn, {
            method: 'HEAD',
            cache: 'no-store',
            signal: controller.signal
          });
          if (probe.ok) {
            mainJsUrl = mainCdn;
          }
        } catch (_) {
          // Fall back to main.dart.js hosted by this site.
        } finally {
          clearTimeout(timer);
        }
      }
      window.__ledgerCanvasKitBaseUrl = canvasKitBase;
      window.__ledgerMainJsUrl = mainJsUrl;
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
            .filter((url) =>
              /canvaskit\\.(js|wasm)(?:\\?|\$)/.test(url) ||
              /main\\.dart\\.js(?:\\?|\$)/.test(url)
            );
          urls.push(new URL(
            'assets/assets/fonts/NotoSansSC-VF.ttf',
            document.baseURI
          ).href);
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
  if (index.contains(bootstrapTag)) {
    index = index.replaceFirst(bootstrapTag, bootScript);
  }
  indexFile.writeAsStringSync(index);
}
