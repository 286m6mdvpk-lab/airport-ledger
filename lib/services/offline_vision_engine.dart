import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import 'vision_api.dart';

/// Flutter boundary for the bundled on-device ONNX/TFLite form recognizer.
///
/// Native Android/iOS code only needs to implement this channel:
/// - `isModelAvailable` -> bool
/// - `recognizeImage` with `{path, timeoutMs}` -> Map containing either
///   `fields` (the exact 11-field JSON object) or `message`.
class OfflineVisionEngine extends VisionApi {
  OfflineVisionEngine({
    MethodChannel? channel,
    super.timeout = const Duration(seconds: 8),
  }) : _channel = channel ?? const MethodChannel('airport_ledger/local_ocr');

  final MethodChannel _channel;

  Future<bool> isModelAvailable() async {
    try {
      return await _channel.invokeMethod<bool>('isModelAvailable') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<VisionRecognitionResult> recognizeImage(String imagePath) async {
    if (!await File(imagePath).exists()) {
      return VisionRecognitionResult.pending('本地签单照片不存在，请重新拍摄或选择');
    }
    try {
      final Object? response = await _channel
          .invokeMethod<Object?>(
            'recognizeImage',
            <String, Object>{
              'path': imagePath,
              'timeoutMs': timeout.inMilliseconds,
            },
          )
          .timeout(timeout);
      if (response is! Map<dynamic, dynamic>) {
        return VisionRecognitionResult.pending(
          '离线模型没有返回有效识别结果，请人工填写',
        );
      }
      final Map<String, dynamic> result = Map<String, dynamic>.from(response);
      final Object? rawFields = result['fields'];
      if (rawFields is! Map<dynamic, dynamic>) {
        return VisionRecognitionResult.pending(
          _message(result['message']) ?? '离线模型尚未识别出签单字段，请人工填写',
        );
      }
      final VisionRecognition recognition = VisionRecognition.fromJson(
        Map<String, dynamic>.from(rawFields),
      );
      final Object? confidenceValue = result['confidence'];
      final double? confidence = confidenceValue is num ? confidenceValue.toDouble() : null;
      final Object? minimumConfidenceValue = result['minimumConfidence'];
      final double? minimumConfidence = minimumConfidenceValue is num
          ? minimumConfidenceValue.toDouble()
          : confidence;
      return VisionRecognitionResult.recognized(
        recognition.toTaskFields(),
        provider: 'offline',
        confidence: confidence,
        minimumConfidence: minimumConfidence,
      );
    } on TimeoutException {
      return VisionRecognitionResult.pending(
        '离线识别超时 8 秒，请稍后重试或人工填写',
      );
    } on MissingPluginException {
      return VisionRecognitionResult.pending(
        '离线识别模型尚未打包到当前 App',
      );
    } on PlatformException catch (error) {
      return VisionRecognitionResult.pending(
        '离线识别失败：${error.message ?? error.code}',
      );
    } on FormatException {
      return VisionRecognitionResult.pending(
        '离线模型返回字段格式无效，请人工填写',
      );
    } catch (_) {
      return VisionRecognitionResult.pending(
        '离线识别暂时不可用，照片已保存在本地',
      );
    }
  }

  String? _message(Object? value) {
    final String text = value?.toString().trim() ?? '';
    return text.isEmpty ? null : text;
  }
}
