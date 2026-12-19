import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'form_ocr_parser.dart';
import '../models/task.dart';
import 'battery_recognition_service.dart';
import 'paddle_ocr_backend.dart';
import 'vision_api.dart';

/// Fully on-device PP-OCRv5 form recognition.
///
/// The V5 detection and recognition models are bundled in the application.
/// No network request, API key, cloud service, or user configuration is used.
class OfflineVisionEngine extends VisionApi implements BatteryCandidateRecognizer {
  OfflineVisionEngine({
    OfflineOcrBackend? backend,
    this.parser = const FormOcrParser(),
    super.timeout = const Duration(seconds: 8),
  }) : _backend = backend ?? PaddleOcrBackend();

  final OfflineOcrBackend _backend;
  final FormOcrParser parser;
  Future<void>? _initialization;

  Future<bool> isModelAvailable() => _backend.isModelAvailable();

  /// Returns candidate labels only; callers must require explicit confirmation.
  @override
  Future<List<BatteryItem>> recognizeBatteryCandidates(String imagePath) async {
    final File imageFile = File(imagePath);
    if (!await imageFile.exists()) {
      return const <BatteryItem>[];
    }
    try {
      await _ensureInitialized().timeout(timeout);
      final List<OfflineOcrRegion> regions = await _backend
          .recognize(await imageFile.readAsBytes(), maxSideLen: 960)
          .timeout(timeout);
      final Map<String, BatteryItem> candidates = <String, BatteryItem>{};
      for (final OfflineOcrRegion region in regions) {
        final String text = region.text.replaceAll(RegExp(r'\s+'), '');
        for (final String preset in TaskFields.batteryPresets) {
          if (preset == '其他' || !text.contains(preset)) {
            continue;
          }
          final RegExpMatch? quantityMatch = RegExp(
            '(\\d{1,3})(个|块|部|台|件)?$preset',
          ).firstMatch(text);
          candidates[preset] = BatteryItem(
            name: preset,
            quantity: int.tryParse(quantityMatch?.group(1) ?? '') ?? 1,
            unit: quantityMatch?.group(2) ?? '个',
          );
        }
      }
      return candidates.values.toList(growable: false);
    } catch (_) {
      return const <BatteryItem>[];
    }
  }

  Future<void> _ensureInitialized() async {
    final Future<void>? existing = _initialization;
    if (existing != null) {
      return existing;
    }
    final Future<void> next = _backend.initialize();
    _initialization = next;
    try {
      await next;
    } catch (_) {
      if (identical(_initialization, next)) {
        _initialization = null;
      }
      rethrow;
    }
  }

  @override
  Future<VisionRecognitionResult> recognizeImage(String imagePath) async {
    final File imageFile = File(imagePath);
    if (!await imageFile.exists()) {
      return VisionRecognitionResult.pending(
        '本地签单照片不存在，请重新拍摄或选择',
        provider: 'offline',
      );
    }

    try {
      return await _recognizeWithinDeadline(imageFile).timeout(timeout);
    } on TimeoutException {
      return VisionRecognitionResult.pending(
        '离线 PP-OCRv5 识别超时 8 秒，照片已保存在本地',
        provider: 'offline',
      );
    } on OfflineOcrException catch (error) {
      return VisionRecognitionResult.pending(
        error.message,
        provider: 'offline',
      );
    } catch (_) {
      return VisionRecognitionResult.pending(
        '离线 PP-OCRv5 暂时不可用，照片已保存在本地',
        provider: 'offline',
      );
    }
  }

  Future<VisionRecognitionResult> _recognizeWithinDeadline(
    File imageFile,
  ) async {
    final Stopwatch stopwatch = Stopwatch()..start();
    await _ensureInitialized();
    final Uint8List sourceBytes = await imageFile.readAsBytes();
    final img.Image? decodedImage = img.decodeImage(sourceBytes);
    if (decodedImage == null) {
      return VisionRecognitionResult.pending(
        '本地照片无法解码，请重新拍摄或选择',
        provider: 'offline',
      );
    }
    final img.Image decoded = img.bakeOrientation(decodedImage);
    final List<_OrientationVariant> variants = <_OrientationVariant>[
      _OrientationVariant('原图', sourceBytes),
      _OrientationVariant('180°', _rotateJpeg(decoded, 180)),
      _OrientationVariant('顺时针90°', _rotateJpeg(decoded, 90)),
      _OrientationVariant('逆时针90°', _rotateJpeg(decoded, 270)),
    ];

    final Duration reserve = timeout > const Duration(milliseconds: 120)
        ? const Duration(milliseconds: 120)
        : Duration.zero;
    FormOcrParseResult best = parser.parse(const <OfflineOcrRegion>[]);
    for (final _OrientationVariant variant in variants) {
      final Duration remaining = timeout - stopwatch.elapsed - reserve;
      if (remaining <= Duration.zero) {
        throw TimeoutException('PP-OCRv5 总识别时间已用尽', timeout);
      }
      final List<OfflineOcrRegion> regions = await _backend
          .recognize(variant.bytes, maxSideLen: 960)
          .timeout(remaining);
      final FormOcrParseResult parsed = parser.parse(regions);
      if (_score(parsed) > _score(best)) {
        best = parsed;
      }
      if (parsed.anchorCount >= 4 || (parsed.anchorCount >= 3 && parsed.matchedFieldCount >= 7)) {
        break;
      }
    }

    if (!best.isUsable) {
      return VisionRecognitionResult.pending(
        '内置 PP-OCRv5 未识别出关键签单字段，请重拍或人工填写',
        provider: 'offline',
      );
    }
    return VisionRecognitionResult.recognized(
      best.fields,
      provider: 'offline',
      confidence: best.averageConfidence,
      minimumConfidence: best.minimumConfidence,
    );
  }

  Uint8List _rotateJpeg(img.Image source, int angle) {
    final img.Image rotated = img.copyRotate(source, angle: angle);
    return Uint8List.fromList(img.encodeJpg(rotated, quality: 90));
  }

  int _score(FormOcrParseResult result) {
    return result.anchorCount * 10 +
        result.matchedFieldCount * 3 +
        (result.averageConfidence * 10).round();
  }

  @override
  void close() {
    unawaited(_backend.dispose());
    super.close();
  }
}

class _OrientationVariant {
  const _OrientationVariant(this.label, this.bytes);

  final String label;
  final Uint8List bytes;
}
