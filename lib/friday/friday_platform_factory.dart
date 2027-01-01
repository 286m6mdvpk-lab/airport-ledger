import 'friday_platform_service.dart';
import 'friday_platform_stub.dart'
    if (dart.library.js_interop) 'friday_platform_web.dart'
    if (dart.library.io) 'friday_platform_io.dart'
    as platform;

FridayPlatformService createFridayPlatformService({required bool preview}) {
  return platform.createFridayPlatformService(preview: preview);
}
