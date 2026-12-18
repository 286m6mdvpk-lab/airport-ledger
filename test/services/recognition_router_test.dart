import 'dart:async';

import 'package:airport_ledger/models/task.dart';
import 'package:airport_ledger/services/recognition_preferences.dart';
import 'package:airport_ledger/services/recognition_router.dart';
import 'package:airport_ledger/services/vision_api.dart';
import 'package:flutter_test/flutter_test.dart';

class _EngineFake extends VisionApi {
  _EngineFake({
    this.result,
    this.neverCompletes = false,
  });

  final VisionRecognitionResult? result;
  final bool neverCompletes;
  int calls = 0;

  @override
  Future<VisionRecognitionResult> recognizeImage(String imagePath) {
    calls += 1;
    if (neverCompletes) {
      return Completer<VisionRecognitionResult>().future;
    }
    return Future<VisionRecognitionResult>.value(
      result ??
          VisionRecognitionResult.recognized(
            const TaskFields(gate: '562'),
          ),
    );
  }
}

void main() {
  final VisionRecognitionResult cloudRecognized = VisionRecognitionResult.recognized(
    const TaskFields(gate: '562'),
    provider: 'cloud',
  );
  final VisionRecognitionResult offlineRecognized = VisionRecognitionResult.recognized(
    const TaskFields(gate: '562'),
    provider: 'offline',
  );
  final VisionRecognitionResult pending = VisionRecognitionResult.pending(
    'offline unavailable',
  );

  RecognitionRouter buildRouter({
    required RecognitionMode mode,
    required _EngineFake cloud,
    required _EngineFake offline,
    Duration total = const Duration(seconds: 1),
    Duration offlineTimeout = const Duration(milliseconds: 200),
  }) {
    return RecognitionRouter(
      cloudEngine: cloud,
      offlineEngine: offline,
      modeProvider: () async => mode,
      totalTimeout: total,
      offlineTimeout: offlineTimeout,
    );
  }

  test('offlineOnly never calls the cloud engine', () async {
    final _EngineFake cloud = _EngineFake(result: cloudRecognized);
    final _EngineFake offline = _EngineFake(result: offlineRecognized);
    final RecognitionRouter router = buildRouter(
      mode: RecognitionMode.offlineOnly,
      cloud: cloud,
      offline: offline,
    );

    final result = await router.recognizeImage('/local/form.jpg');

    expect(result.provider, 'offline');
    expect(offline.calls, 1);
    expect(cloud.calls, 0);
  });

  test('cloudOnly calls only the existing cloud engine', () async {
    final _EngineFake cloud = _EngineFake(result: cloudRecognized);
    final _EngineFake offline = _EngineFake(result: offlineRecognized);
    final RecognitionRouter router = buildRouter(
      mode: RecognitionMode.cloudOnly,
      cloud: cloud,
      offline: offline,
    );

    final result = await router.recognizeImage('/local/form.jpg');

    expect(result.provider, 'cloud');
    expect(cloud.calls, 1);
    expect(offline.calls, 0);
  });

  test('auto uses a confident offline result without network fallback', () async {
    final _EngineFake cloud = _EngineFake(result: cloudRecognized);
    final _EngineFake offline = _EngineFake(result: offlineRecognized);
    final RecognitionRouter router = buildRouter(
      mode: RecognitionMode.auto,
      cloud: cloud,
      offline: offline,
    );

    final result = await router.recognizeImage('/local/form.jpg');

    expect(result.provider, 'offline');
    expect(offline.calls, 1);
    expect(cloud.calls, 0);
  });

  test('auto falls back to cloud when the offline model is unavailable', () async {
    final _EngineFake cloud = _EngineFake(result: cloudRecognized);
    final _EngineFake offline = _EngineFake(result: pending);
    final RecognitionRouter router = buildRouter(
      mode: RecognitionMode.auto,
      cloud: cloud,
      offline: offline,
    );

    final result = await router.recognizeImage('/local/form.jpg');

    expect(result.isRecognized, isTrue);
    expect(result.provider, 'cloud');
    expect(offline.calls, 1);
    expect(cloud.calls, 1);
  });

  test('auto bounds a hanging offline engine and still tries cloud', () async {
    final _EngineFake cloud = _EngineFake(result: cloudRecognized);
    final _EngineFake offline = _EngineFake(neverCompletes: true);
    final RecognitionRouter router = buildRouter(
      mode: RecognitionMode.auto,
      cloud: cloud,
      offline: offline,
      total: const Duration(milliseconds: 500),
      offlineTimeout: const Duration(milliseconds: 20),
    );

    final result = await router.recognizeImage('/local/form.jpg');

    expect(result.provider, 'cloud');
    expect(offline.calls, 1);
    expect(cloud.calls, 1);
  });
}
