import 'dart:async';

import 'recognition_preferences.dart';
import 'vision_api.dart';

class RecognitionRouter extends VisionApi {
  RecognitionRouter({
    required this.cloudEngine,
    required this.offlineEngine,
    required this.modeProvider,
    this.totalTimeout = const Duration(seconds: 8),
    this.offlineTimeout = const Duration(seconds: 4),
  }) : super(timeout: totalTimeout);

  final VisionApi cloudEngine;
  final VisionApi offlineEngine;
  final Future<RecognitionMode> Function() modeProvider;
  final Duration totalTimeout;
  final Duration offlineTimeout;

  @override
  Future<VisionRecognitionResult> recognizeImage(String imagePath) async {
    final RecognitionMode mode = await _loadMode();
    return switch (mode) {
      RecognitionMode.cloudOnly => cloudEngine.recognizeImage(imagePath),
      RecognitionMode.offlineOnly => _recognizeOfflineOnly(imagePath),
      RecognitionMode.auto => _recognizeAuto(imagePath),
    };
  }

  Future<RecognitionMode> _loadMode() async {
    try {
      return await modeProvider();
    } catch (_) {
      return RecognitionMode.cloudOnly;
    }
  }

  Future<VisionRecognitionResult> _recognizeOfflineOnly(
    String imagePath,
  ) async {
    try {
      return await offlineEngine.recognizeImage(imagePath).timeout(totalTimeout);
    } on TimeoutException {
      return VisionRecognitionResult.pending(
        '离线识别超时 8 秒，照片已保存在本地',
      );
    } catch (_) {
      return VisionRecognitionResult.pending(
        '离线识别暂时不可用，照片已保存在本地',
      );
    }
  }

  Future<VisionRecognitionResult> _recognizeAuto(String imagePath) async {
    final Stopwatch stopwatch = Stopwatch()..start();
    VisionRecognitionResult offlineResult;
    try {
      offlineResult = await offlineEngine.recognizeImage(imagePath).timeout(offlineTimeout);
      if (offlineResult.isRecognized) {
        return offlineResult;
      }
    } on TimeoutException {
      offlineResult = VisionRecognitionResult.pending(
        '离线模型超时，尝试切换云端识别',
      );
    } catch (_) {
      offlineResult = VisionRecognitionResult.pending(
        '离线模型不可用，尝试切换云端识别',
      );
    }

    final Duration remaining = totalTimeout - stopwatch.elapsed - const Duration(milliseconds: 250);
    if (remaining <= Duration.zero) {
      return VisionRecognitionResult.pending(
        offlineResult.message ?? '离线识别未完成，且已没有云端识别时间',
      );
    }
    try {
      return await cloudEngine.recognizeImage(imagePath).timeout(remaining);
    } on TimeoutException {
      return VisionRecognitionResult.pending(
        '自动识别总等待超过 8 秒，照片已保存在本地',
      );
    } catch (_) {
      return VisionRecognitionResult.pending(
        offlineResult.message ?? '离线与云端识别均暂时不可用',
      );
    }
  }

  @override
  void close() {
    cloudEngine.close();
    offlineEngine.close();
    super.close();
  }
}
