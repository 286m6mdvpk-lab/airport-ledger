import 'friday_platform_service.dart';

FridayPlatformService createFridayPlatformService({required bool preview}) {
  return const FridayNoopPlatformService();
}
