import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_paddle_ocr_v5/flutter_paddle_ocr_v5.dart';
import 'package:path_provider/path_provider.dart';

class OfflineOcrRegion {
  const OfflineOcrRegion({
    required this.text,
    required this.confidence,
    required this.points,
  });

  final String text;
  final double confidence;
  final List<Offset> points;

  double get centerX {
    if (points.isEmpty) {
      return 0;
    }
    return points.map((Offset point) => point.dx).reduce((a, b) => a + b) / points.length;
  }

  double get centerY {
    if (points.isEmpty) {
      return 0;
    }
    return points.map((Offset point) => point.dy).reduce((a, b) => a + b) / points.length;
  }
}

abstract interface class OfflineOcrBackend {
  Future<bool> isModelAvailable();

  Future<void> initialize();

  Future<List<OfflineOcrRegion>> recognize(
    Uint8List imageBytes, {
    int maxSideLen = 960,
  });

  Future<void> dispose();
}

class PaddleOcrBackend implements OfflineOcrBackend {
  static const String _detAsset = 'assets/models/pp_ocrv5_det_mobile.onnx';
  static const String _recAsset = 'assets/models/pp_ocrv5_rec_mobile.onnx';
  static const String _dictAsset = 'assets/models/pp_ocrv5_dict.txt';
  static const String _detFileName = 'pp_ocrv5_det_mobile.onnx';
  static const String _recFileName = 'pp_ocrv5_rec_mobile.onnx';
  static const String _dictFileName = 'pp_ocrv5_dict.txt';

  PaddleOcr? _engine;

  @override
  Future<bool> isModelAvailable() async {
    try {
      final AssetManifest manifest = await AssetManifest.loadFromAssetBundle(
        rootBundle,
      );
      final Set<String> assets = manifest.listAssets().toSet();
      return assets.contains(_detAsset) &&
          assets.contains(_recAsset) &&
          assets.contains(_dictAsset);
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> initialize() async {
    if (_engine != null) {
      return;
    }
    if (!await isModelAvailable()) {
      throw const OfflineOcrException('内置 PP-OCRv5 模型资源缺失');
    }
    final Directory support = await getApplicationSupportDirectory();
    final Directory modelDirectory = Directory(
      '${support.path}/paddle_ocr_v5',
    );
    await modelDirectory.create(recursive: true);
    final File det = await _copyAsset(_detAsset, _detFileName, modelDirectory);
    final File rec = await _copyAsset(_recAsset, _recFileName, modelDirectory);
    final File dict = await _copyAsset(
      _dictAsset,
      _dictFileName,
      modelDirectory,
    );
    _engine = await PaddleOcr.create(
      source: ModelSource.filePaths(
        det: det.path,
        rec: rec.path,
        dict: dict.path,
      ),
      cpuThreadNum: 4,
      cpuPower: CpuPower.high,
      useSpaceChar: true,
      useDilation: true,
      detDbThresh: 0.3,
      detDbBoxThresh: 0.5,
      detDbUnclipRatio: 1.6,
    );
  }

  Future<File> _copyAsset(
    String assetPath,
    String fileName,
    Directory targetDirectory,
  ) async {
    final ByteData data = await rootBundle.load(assetPath);
    final Uint8List bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    final File target = File('${targetDirectory.path}/$fileName');
    if (await target.exists() && await target.length() == bytes.length) {
      return target;
    }
    final File temporary = File('${target.path}.tmp');
    await temporary.writeAsBytes(bytes, flush: true);
    if (await target.exists()) {
      await target.delete();
    }
    return temporary.rename(target.path);
  }

  @override
  Future<List<OfflineOcrRegion>> recognize(
    Uint8List imageBytes, {
    int maxSideLen = 960,
  }) async {
    final PaddleOcr? engine = _engine;
    if (engine == null) {
      throw const OfflineOcrException('PP-OCRv5 尚未初始化');
    }
    final List<OcrResult> results = await engine.recognize(
      imageBytes,
      maxSideLen: maxSideLen,
      runDetection: true,
      runClassification: false,
      runRecognition: true,
    );
    return results
        .map(
          (OcrResult result) => OfflineOcrRegion(
            text: result.text,
            confidence: result.confidence,
            points: result.points,
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<void> dispose() async {
    final PaddleOcr? engine = _engine;
    _engine = null;
    await engine?.dispose();
  }
}

class OfflineOcrException implements Exception {
  const OfflineOcrException(this.message);

  final String message;

  @override
  String toString() => message;
}
