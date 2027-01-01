import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import 'friday_models.dart';
import 'friday_platform_service.dart';

FridayPlatformService createFridayPlatformService({required bool preview}) {
  if (Platform.isIOS) {
    return FridayMethodChannelPlatformService();
  }
  return const FridayNoopPlatformService();
}

class FridayMethodChannelPlatformService implements FridayPlatformService {
  FridayMethodChannelPlatformService({
    MethodChannel? methodChannel,
    EventChannel? eventChannel,
  }) : _method = methodChannel ?? const MethodChannel('airport_ledger/friday'),
       _event = eventChannel ?? const EventChannel('airport_ledger/friday_events');

  final MethodChannel _method;
  final EventChannel _event;

  @override
  Stream<FridayPlatformEvent> get events {
    return _event.receiveBroadcastStream().map((Object? raw) {
      final Map<dynamic, dynamic> map = raw is Map<dynamic, dynamic>
          ? raw
          : const <dynamic, dynamic>{};
      return FridayPlatformEvent(
        type: map['type']?.toString() ?? 'event',
        text: map['text']?.toString(),
        level: (map['level'] as num?)?.toDouble(),
        message: map['message']?.toString(),
      );
    });
  }

  @override
  Future<bool> appIsForeground() async {
    return (await _method.invokeMethod<bool>('appIsForeground')) ?? false;
  }

  @override
  Future<bool> createCalendarEvent({
    required String title,
    required DateTime start,
    required DateTime end,
  }) async {
    return (await _method.invokeMethod<bool>('createCalendarEvent', <String, dynamic>{
          'title': title,
          'startMillis': start.millisecondsSinceEpoch,
          'endMillis': end.millisecondsSinceEpoch,
        })) ??
        false;
  }

  @override
  Future<Map<String, double>?> currentLocation() async {
    final Map<dynamic, dynamic>? result = await _method.invokeMapMethod<dynamic, dynamic>(
      'currentLocation',
    );
    if (result == null) return null;
    final double? latitude = (result['latitude'] as num?)?.toDouble();
    final double? longitude = (result['longitude'] as num?)?.toDouble();
    if (latitude == null || longitude == null) return null;
    return <String, double>{
      'latitude': latitude,
      'longitude': longitude,
    };
  }

  @override
  Future<void> dispose() async {
    await stopMonitoring();
  }

  @override
  Future<bool> musicCommand(String command, {String? query}) async {
    return (await _method.invokeMethod<bool>('musicCommand', <String, dynamic>{
          'command': command,
          'query': query ?? '',
        })) ??
        false;
  }

  @override
  Future<Map<String, bool>> permissionStatus() async {
    final Map<dynamic, dynamic>? result = await _method.invokeMapMethod<dynamic, dynamic>(
      'permissionStatus',
    );
    if (result == null) return const <String, bool>{};
    return result.map(
      (dynamic key, dynamic value) => MapEntry<String, bool>(key.toString(), value == true),
    );
  }

  @override
  Future<List<FridayCalendarEvent>> readTodayEvents() async {
    final List<dynamic>? result = await _method.invokeListMethod<dynamic>(
      'readTodayEvents',
    );
    return (result ?? const <dynamic>[])
        .whereType<Map<dynamic, dynamic>>()
        .map((Map<dynamic, dynamic> item) {
          return FridayCalendarEvent(
            title: item['title']?.toString() ?? '',
            start: DateTime.fromMillisecondsSinceEpoch(
              (item['startMillis'] as num?)?.toInt() ?? 0,
            ),
            end: DateTime.fromMillisecondsSinceEpoch(
              (item['endMillis'] as num?)?.toInt() ?? 0,
            ),
          );
        })
        .toList(growable: false);
  }

  @override
  Future<bool> requestPermission(String permission) async {
    return (await _method.invokeMethod<bool>(
          'requestPermission',
          <String, dynamic>{'permission': permission},
        )) ??
        false;
  }

  @override
  Future<void> speak(
    String text, {
    required FridayVoiceStyle style,
  }) async {
    await _method.invokeMethod<void>('speak', <String, dynamic>{
      'text': text,
      'style': style.name,
    });
  }

  @override
  Future<bool> playBase64Audio({
    required String audioBase64,
    required String mimeType,
  }) async {
    return (await _method.invokeMethod<bool>(
          'playBase64Audio',
          <String, dynamic>{
            'audioBase64': audioBase64,
            'mimeType': mimeType,
          },
        )) ??
        false;
  }

  @override
  Future<String> speakPreview({
    required String text,
    required FridayVoiceStyle style,
  }) async {
    await speak(text, style: style);
    return '已使用 iOS 本地管家风声音试听';
  }

  @override
  Future<bool> startManualListening() async {
    return (await _method.invokeMethod<bool>('startManualListening')) ?? false;
  }

  @override
  Future<bool> startMonitoring({
    required double sensitivity,
    FridayInputSource inputSource = FridayInputSource.automatic,
    FridayOutputSource outputSource = FridayOutputSource.automatic,
  }) async {
    return (await _method.invokeMethod<bool>(
          'startMonitoring',
          <String, dynamic>{
            'sensitivity': sensitivity,
            'inputSource': inputSource.name,
            'outputSource': outputSource.name,
          },
        )) ??
        false;
  }

  @override
  Future<void> stopMonitoring() async {
    await _method.invokeMethod<void>('stopMonitoring');
  }

  @override
  Future<void> stopSpeaking() async {
    await _method.invokeMethod<void>('stopSpeaking');
  }

  @override
  Future<Map<String, bool>> watchStatus() async {
    final Map<dynamic, dynamic>? result = await _method.invokeMapMethod<dynamic, dynamic>(
      'watchStatus',
    );
    if (result == null) return const <String, bool>{};
    return result.map(
      (dynamic key, dynamic value) => MapEntry<String, bool>(key.toString(), value == true),
    );
  }

  @override
  Future<void> sendWatchMessage(Map<String, dynamic> message) async {
    await _method.invokeMethod<void>('sendWatchMessage', message);
  }

  @override
  Future<bool> openAppSettings() async {
    return (await _method.invokeMethod<bool>('openAppSettings')) ?? false;
  }
}
