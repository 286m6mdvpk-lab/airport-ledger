import 'dart:async';
import 'dart:io';

import 'package:airport_ledger/models/task.dart';
import 'package:airport_ledger/services/offline_vision_engine.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('parses and normalizes the exact 11 fields from the local channel', () async {
    final Directory directory = await Directory.systemTemp.createTemp(
      'offline_engine_',
    );
    addTearDown(() => directory.delete(recursive: true));
    final File image = File('${directory.path}/form.jpg');
    await image.writeAsBytes(<int>[1, 2, 3]);
    const MethodChannel channel = MethodChannel('offline_test_success');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (MethodCall call) async {
        if (call.method == 'isModelAvailable') {
          return true;
        }
        return <String, dynamic>{
          'fields': <String, dynamic>{
            'airline': '南方航空',
            'flightDate': '2026/1/7',
            'flightNo': 'cz1234',
            'aircraftNo': 'b5678',
            'gate': '562A',
            'baggageCount': 3,
            'staffCount': 2,
            'securityStaff': <String>['张三', '李四'],
            'groundStaff': '',
            'carrierRep': '葛慧',
            'remark': '',
          },
          'confidence': 0.93,
          'minimumConfidence': 0.81,
        };
      },
    );
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
    final OfflineVisionEngine engine = OfflineVisionEngine(channel: channel);
    addTearDown(engine.close);

    expect(await engine.isModelAvailable(), isTrue);
    final result = await engine.recognizeImage(image.path);

    expect(result.isRecognized, isTrue);
    expect(result.provider, 'offline');
    expect(result.confidence, 0.93);
    expect(result.minimumConfidence, 0.81);
    expect(result.fields.flightDate, '2026.01.07');
    expect(result.fields.flightNo, 'CZ1234');
    expect(result.fields.aircraftNo, 'B-5678');
    expect(result.fields.securityStaff, <String>['张三', '李四']);
  });

  test('missing native model returns pending instead of throwing', () async {
    final Directory directory = await Directory.systemTemp.createTemp(
      'offline_engine_missing_',
    );
    addTearDown(() => directory.delete(recursive: true));
    final File image = File('${directory.path}/form.jpg');
    await image.writeAsBytes(<int>[1, 2, 3]);
    const MethodChannel channel = MethodChannel('offline_test_missing');
    final OfflineVisionEngine engine = OfflineVisionEngine(channel: channel);
    addTearDown(engine.close);

    expect(await engine.isModelAvailable(), isFalse);
    final result = await engine.recognizeImage(image.path);

    expect(result.recognitionStatus, RecognitionStatus.pending);
    expect(result.message, contains('尚未打包'));
  });

  test('offline inference respects the timeout and returns pending', () async {
    final Directory directory = await Directory.systemTemp.createTemp(
      'offline_engine_timeout_',
    );
    addTearDown(() => directory.delete(recursive: true));
    final File image = File('${directory.path}/form.jpg');
    await image.writeAsBytes(<int>[1, 2, 3]);
    const MethodChannel channel = MethodChannel('offline_test_timeout');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (MethodCall call) async {
        await Completer<void>().future;
        return null;
      },
    );
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
    final OfflineVisionEngine engine = OfflineVisionEngine(
      channel: channel,
      timeout: const Duration(milliseconds: 20),
    );
    addTearDown(engine.close);

    final result = await engine.recognizeImage(image.path);

    expect(result.recognitionStatus, RecognitionStatus.pending);
    expect(result.message, contains('超时'));
  });
}
