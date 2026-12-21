import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:airport_ledger/models/task.dart';
import 'package:airport_ledger/services/form_ocr_parser.dart';
import 'package:airport_ledger/services/offline_vision_engine.dart';
import 'package:airport_ledger/services/paddle_ocr_backend.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

List<OfflineOcrRegion> sampleRegions() {
  return <OfflineOcrRegion>[
    OfflineOcrRegion(
      text: '南方航空',
      confidence: 0.82,
      points: const <Offset>[Offset(2, 2)],
    ),
    OfflineOcrRegion(
      text: '2026,12.7CZ8985B-32FX',
      confidence: 0.86,
      points: const <Offset>[Offset(2, 4)],
    ),
    OfflineOcrRegion(
      text: '3+142',
      confidence: 0.85,
      points: const <Offset>[Offset(8, 4)],
    ),
    OfflineOcrRegion(
      text: '542',
      confidence: 0.95,
      points: const <Offset>[Offset(5, 4)],
    ),
    OfflineOcrRegion(
      text: '承运方代表签字',
      confidence: 0.95,
      points: const <Offset>[Offset(4, 7)],
    ),
    OfflineOcrRegion(
      text: '葛慧',
      confidence: 0.91,
      points: const <Offset>[Offset(4, 8)],
    ),
  ];
}

class _BackendFake implements OfflineOcrBackend {
  _BackendFake({
    this.results = const <List<OfflineOcrRegion>>[],
    this.initializeError,
    this.hang = false,
  });

  final List<List<OfflineOcrRegion>> results;
  final Object? initializeError;
  final bool hang;
  int initializeCount = 0;
  int recognizeCount = 0;

  @override
  Future<bool> isModelAvailable() async => true;

  @override
  Future<void> initialize() async {
    initializeCount += 1;
    if (initializeError != null) {
      throw initializeError!;
    }
  }

  @override
  Future<List<OfflineOcrRegion>> recognize(
    Uint8List imageBytes, {
    int maxSideLen = 960,
  }) {
    recognizeCount += 1;
    if (hang) {
      return Completer<List<OfflineOcrRegion>>().future;
    }
    if (results.isEmpty) {
      return Future<List<OfflineOcrRegion>>.value(
        const <OfflineOcrRegion>[],
      );
    }
    final int index = (recognizeCount - 1).clamp(0, results.length - 1);
    return Future<List<OfflineOcrRegion>>.value(results[index]);
  }

  @override
  Future<void> dispose() async {}
}

Future<File> createImage(Directory directory) async {
  final img.Image image = img.Image(width: 40, height: 60);
  img.fill(image, color: img.ColorRgb8(220, 230, 240));
  final File file = File('${directory.path}/form.jpg');
  await file.writeAsBytes(img.encodeJpg(image));
  return file;
}

void main() {
  test('recognizes bundled PP-OCRv5 text into normalized task fields', () async {
    final Directory directory = await Directory.systemTemp.createTemp(
      'offline_engine_',
    );
    addTearDown(() => directory.delete(recursive: true));
    final File image = await createImage(directory);
    final _BackendFake backend = _BackendFake(
      results: <List<OfflineOcrRegion>>[sampleRegions()],
    );
    final OfflineVisionEngine engine = OfflineVisionEngine(backend: backend);

    final result = await engine.recognizeImage(image.path);

    expect(result.isRecognized, isTrue);
    expect(result.provider, 'offline');
    expect(result.fields.airline, '中国南方航空');
    expect(result.fields.flightDate, '2026.12.07');
    expect(result.fields.flightNo, 'CZ8985');
    expect(result.fields.aircraftNo, 'B-32FX');
    expect(result.fields.gate, '542');
    expect(result.fields.baggageCount, 4);
    expect(result.fields.staffCount, 2);
    expect(result.fields.carrierRep, '葛慧');
    expect(backend.initializeCount, 1);
    engine.close();
  });

  test('retries rotated photos when the first orientation has no fields', () async {
    final Directory directory = await Directory.systemTemp.createTemp(
      'offline_engine_rotate_',
    );
    addTearDown(() => directory.delete(recursive: true));
    final File image = await createImage(directory);
    final _BackendFake backend = _BackendFake(
      results: <List<OfflineOcrRegion>>[
        const <OfflineOcrRegion>[],
        sampleRegions(),
      ],
    );
    final OfflineVisionEngine engine = OfflineVisionEngine(backend: backend);

    final result = await engine.recognizeImage(image.path);

    expect(result.isRecognized, isTrue);
    expect(result.fields.flightNo, 'CZ8985');
    expect(backend.recognizeCount, 2);
    engine.close();
  });

  test('missing model or invalid image returns pending without throwing', () async {
    final Directory directory = await Directory.systemTemp.createTemp(
      'offline_engine_missing_',
    );
    addTearDown(() => directory.delete(recursive: true));
    final File image = await createImage(directory);
    final OfflineVisionEngine engine = OfflineVisionEngine(
      backend: _BackendFake(
        initializeError: const OfflineOcrException('内置 PP-OCRv5 模型资源缺失'),
      ),
    );

    final result = await engine.recognizeImage(image.path);

    expect(result.recognitionStatus, RecognitionStatus.pending);
    expect(result.message, contains('内置 PP-OCRv5 模型资源缺失'));
    expect(result.provider, 'offline');
  });

  test('normalizes common PP-OCRv5 confusions in a Shenzhen sign form', () {
    final List<OfflineOcrRegion> regions = <OfflineOcrRegion>[
      OfflineOcrRegion(
        text: '澤圳航空',
        confidence: 0.82,
        points: const <Offset>[Offset(2, 2)],
      ),
      OfflineOcrRegion(
        text: '2206.12.7249927',
        confidence: 0.83,
        points: const <Offset>[Offset(2, 4)],
      ),
      OfflineOcrRegion(
        text: '8-5629 5668',
        confidence: 0.92,
        points: const <Offset>[Offset(2, 5)],
      ),
      OfflineOcrRegion(
        text: '服务行李',
        confidence: 0.96,
        points: const <Offset>[Offset(3, 3)],
      ),
      OfflineOcrRegion(
        text: '保障人员人数',
        confidence: 0.96,
        points: const <Offset>[Offset(7, 3)],
      ),
      OfflineOcrRegion(
        text: '2',
        confidence: 0.94,
        points: const <Offset>[Offset(3, 6)],
      ),
      OfflineOcrRegion(
        text: '2',
        confidence: 0.91,
        points: const <Offset>[Offset(7, 6)],
      ),
      OfflineOcrRegion(
        text: '服务方工作人员签字（安检）',
        confidence: 0.98,
        points: const <Offset>[Offset(3, 7)],
      ),
      OfflineOcrRegion(
        text: '（仅限地服公司代理航班）',
        confidence: 0.98,
        points: const <Offset>[Offset(9, 7)],
      ),
      OfflineOcrRegion(
        text: '承运方代表签字',
        confidence: 0.98,
        points: const <Offset>[Offset(6, 7)],
      ),
      OfflineOcrRegion(
        text: '李波',
        confidence: 0.76,
        points: const <Offset>[Offset(3, 8)],
      ),
      OfflineOcrRegion(
        text: '楚浩天',
        confidence: 0.61,
        points: const <Offset>[Offset(3, 9)],
      ),
      OfflineOcrRegion(
        text: '张权',
        confidence: 0.91,
        points: const <Offset>[Offset(6, 9)],
      ),
    ];

    final FormOcrParseResult result = const FormOcrParser().parse(regions);

    expect(result.fields.airline, '深圳航空');
    expect(result.fields.flightDate, '2026.12.07');
    expect(result.fields.flightNo, 'ZH9927');
    expect(result.fields.aircraftNo, 'B-5629');
    expect(result.fields.gate, '566B');
    expect(result.fields.baggageCount, 2);
    expect(result.fields.staffCount, 2);
    expect(result.fields.securityStaff, <String>['李波', '楚浩天']);
    expect(result.fields.carrierRep, '张权');
    expect(result.fields.groundStaff, '');
  });

  test('blank count cells return null and names never borrow another field', () {
    final List<OfflineOcrRegion> regions = <OfflineOcrRegion>[
      OfflineOcrRegion(
        text: '深圳航空',
        confidence: 0.95,
        points: const <Offset>[Offset(2, 2)],
      ),
      OfflineOcrRegion(
        text: '服务行李',
        confidence: 0.95,
        points: const <Offset>[Offset(3, 3)],
      ),
      OfflineOcrRegion(
        text: '保障人员人数',
        confidence: 0.95,
        points: const <Offset>[Offset(7, 3)],
      ),
      OfflineOcrRegion(
        text: '服务方工作人员签字（安检）',
        confidence: 0.98,
        points: const <Offset>[Offset(3, 7)],
      ),
      OfflineOcrRegion(
        text: '（仅限地服公司代理航班）',
        confidence: 0.98,
        points: const <Offset>[Offset(9, 7)],
      ),
      OfflineOcrRegion(
        text: '承运方代表签字',
        confidence: 0.98,
        points: const <Offset>[Offset(6, 7)],
      ),
      OfflineOcrRegion(
        text: '黄冠智',
        confidence: 0.88,
        points: const <Offset>[Offset(3, 8)],
      ),
      OfflineOcrRegion(
        text: '楚浩天',
        confidence: 0.88,
        points: const <Offset>[Offset(3, 9)],
      ),
      OfflineOcrRegion(
        text: '刘康林',
        confidence: 0.88,
        points: const <Offset>[Offset(6, 8)],
      ),
    ];

    final FormOcrParseResult result = const FormOcrParser().parse(regions);
    expect(result.fields.baggageCount, isNull);
    expect(result.fields.staffCount, isNull);
    expect(result.fields.securityStaff, <String>['黄冠智', '楚浩天']);
    expect(result.fields.carrierRep, '刘康林');
    expect(result.fields.groundStaff, '');
  });

  test('regression deep-airline form binds security and carrier independently', () {
    final List<OfflineOcrRegion> regions = <OfflineOcrRegion>[
      OfflineOcrRegion(
        text: '深圳航空',
        confidence: 0.96,
        points: const <Offset>[Offset(2, 2)],
      ),
      OfflineOcrRegion(
        text: '2026.12.19ZH9521B-5778',
        confidence: 0.94,
        points: const <Offset>[Offset(2, 3)],
      ),
      OfflineOcrRegion(
        text: '544',
        confidence: 0.96,
        points: const <Offset>[Offset(4, 4)],
      ),
      OfflineOcrRegion(
        text: '服务行李',
        confidence: 0.98,
        points: const <Offset>[Offset(3, 3)],
      ),
      OfflineOcrRegion(
        text: '保障人员人数',
        confidence: 0.98,
        points: const <Offset>[Offset(8, 3)],
      ),
      OfflineOcrRegion(
        text: '2',
        confidence: 0.97,
        points: const <Offset>[Offset(3, 5)],
      ),
      OfflineOcrRegion(
        text: '2',
        confidence: 0.97,
        points: const <Offset>[Offset(8, 5)],
      ),
      OfflineOcrRegion(
        text: '服务方工作人员签字（安检）',
        confidence: 0.99,
        points: const <Offset>[Offset(3, 7)],
      ),
      OfflineOcrRegion(
        text: '（仅限地服公司代理航班）',
        confidence: 0.99,
        points: const <Offset>[Offset(10, 7)],
      ),
      OfflineOcrRegion(
        text: '承运方代表签字',
        confidence: 0.99,
        points: const <Offset>[Offset(7, 7)],
      ),
      OfflineOcrRegion(
        text: '黄冠智',
        confidence: 0.92,
        points: const <Offset>[Offset(3, 8)],
      ),
      OfflineOcrRegion(
        text: '楚浩天',
        confidence: 0.91,
        points: const <Offset>[Offset(3, 9)],
      ),
      OfflineOcrRegion(
        text: '刘康林',
        confidence: 0.93,
        points: const <Offset>[Offset(7, 8)],
      ),
    ];

    final FormOcrParseResult result = const FormOcrParser().parse(regions);
    expect(result.fields.airline, '深圳航空');
    expect(result.fields.flightDate, '2026.12.19');
    expect(result.fields.flightNo, 'ZH9521');
    expect(result.fields.aircraftNo, 'B-5778');
    expect(result.fields.gate, '544');
    expect(result.fields.baggageCount, 2);
    expect(result.fields.staffCount, 2);
    expect(result.fields.securityStaff, <String>['黄冠智', '楚浩天']);
    expect(result.fields.carrierRep, '刘康林');
    expect(result.fields.groundStaff, '');
  });

  test('offline inference times out without blocking the ledger flow', () async {
    final Directory directory = await Directory.systemTemp.createTemp(
      'offline_engine_timeout_',
    );
    addTearDown(() => directory.delete(recursive: true));
    final File image = await createImage(directory);
    final OfflineVisionEngine engine = OfflineVisionEngine(
      backend: _BackendFake(hang: true),
      timeout: const Duration(milliseconds: 20),
    );

    final result = await engine.recognizeImage(image.path);

    expect(result.recognitionStatus, RecognitionStatus.pending);
    expect(result.message, contains('超时'));
  });
}
