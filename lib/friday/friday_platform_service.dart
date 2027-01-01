import 'dart:async';

import 'friday_models.dart';

class FridayPlatformEvent {
  const FridayPlatformEvent({
    required this.type,
    this.text,
    this.level,
    this.message,
  });

  final String type;
  final String? text;
  final double? level;
  final String? message;
}

abstract class FridayPlatformService {
  Stream<FridayPlatformEvent> get events;

  Future<Map<String, bool>> permissionStatus();

  Future<bool> requestPermission(String permission);

  Future<Map<String, double>?> currentLocation();

  Future<bool> startMonitoring({
    required double sensitivity,
    FridayInputSource inputSource = FridayInputSource.automatic,
    FridayOutputSource outputSource = FridayOutputSource.automatic,
  });

  Future<void> stopMonitoring();

  Future<bool> startManualListening();

  Future<void> speak(
    String text, {
    required FridayVoiceStyle style,
  });

  Future<bool> playBase64Audio({
    required String audioBase64,
    required String mimeType,
  });

  Future<void> stopSpeaking();

  Future<bool> appIsForeground();

  Future<bool> musicCommand(String command, {String? query});

  Future<List<FridayCalendarEvent>> readTodayEvents();

  Future<bool> createCalendarEvent({
    required String title,
    required DateTime start,
    required DateTime end,
  });

  Future<String> speakPreview({
    required String text,
    required FridayVoiceStyle style,
  });

  Future<Map<String, bool>> watchStatus();

  Future<void> sendWatchMessage(Map<String, dynamic> message);

  Future<bool> openAppSettings();

  Future<void> dispose();
}

class FridayNoopPlatformService implements FridayPlatformService {
  const FridayNoopPlatformService();

  @override
  Stream<FridayPlatformEvent> get events => const Stream<FridayPlatformEvent>.empty();

  @override
  Future<bool> appIsForeground() async => true;

  @override
  Future<bool> createCalendarEvent({
    required String title,
    required DateTime start,
    required DateTime end,
  }) async => false;

  @override
  Future<Map<String, double>?> currentLocation() async => null;

  @override
  Future<void> dispose() async {}

  @override
  Future<bool> musicCommand(String command, {String? query}) async => false;

  @override
  Future<Map<String, bool>> permissionStatus() async => const <String, bool>{};

  @override
  Future<List<FridayCalendarEvent>> readTodayEvents() async => const <FridayCalendarEvent>[];

  @override
  Future<bool> requestPermission(String permission) async => false;

  @override
  Future<void> speak(
    String text, {
    required FridayVoiceStyle style,
  }) async {}

  @override
  Future<bool> playBase64Audio({
    required String audioBase64,
    required String mimeType,
  }) async => false;

  @override
  Future<String> speakPreview({
    required String text,
    required FridayVoiceStyle style,
  }) async => '当前运行平台不支持预览声音';

  @override
  Future<bool> startManualListening() async => false;

  @override
  Future<bool> startMonitoring({
    required double sensitivity,
    FridayInputSource inputSource = FridayInputSource.automatic,
    FridayOutputSource outputSource = FridayOutputSource.automatic,
  }) async => false;

  @override
  Future<void> stopMonitoring() async {}

  @override
  Future<void> stopSpeaking() async {}

  @override
  Future<Map<String, bool>> watchStatus() async => const <String, bool>{
    'supported': false,
    'activated': false,
    'reachable': false,
  };

  @override
  Future<void> sendWatchMessage(Map<String, dynamic> message) async {}

  @override
  Future<bool> openAppSettings() async => false;
}
