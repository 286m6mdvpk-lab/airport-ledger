import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/task.dart';
import 'photo_storage.dart';

class VisionApiConfig {
  const VisionApiConfig({
    required this.endpoint,
    required this.apiKey,
    required this.model,
    this.sharedProxy = false,
  });

  factory VisionApiConfig.fromEnvironment() {
    return const VisionApiConfig(
      endpoint: String.fromEnvironment('VISION_API_URL'),
      apiKey: String.fromEnvironment('VISION_API_KEY'),
      model: String.fromEnvironment('VISION_MODEL'),
    );
  }

  final String endpoint;
  final String apiKey;
  final String model;
  final bool sharedProxy;

  bool get isConfigured =>
      endpoint.trim().isNotEmpty &&
      model.trim().isNotEmpty &&
      (sharedProxy || apiKey.trim().isNotEmpty);
}

class SharedOcrConfig {
  const SharedOcrConfig({
    required this.useSharedOcr,
    required this.ocrProxyUrl,
    required this.ocrModel,
  });

  factory SharedOcrConfig.fromJson(Map<String, dynamic> json) {
    return SharedOcrConfig(
      useSharedOcr: json['useSharedOcr'] == true,
      ocrProxyUrl: json['ocrProxyUrl']?.toString().trim() ?? '',
      ocrModel: json['ocrModel']?.toString().trim() ?? '',
    );
  }

  final bool useSharedOcr;
  final String ocrProxyUrl;
  final String ocrModel;

  bool get isUsable =>
      ocrProxyUrl.isNotEmpty && ocrProxyUrl.startsWith('https://') && ocrModel.isNotEmpty;

  static Future<SharedOcrConfig?> load({http.Client? client}) async {
    final http.Client requestClient = client ?? http.Client();
    try {
      final http.Response response = await requestClient
          .get(
            Uri.base
                .resolve('config.json')
                .replace(
                  queryParameters: <String, String>{
                    'v': DateTime.now().millisecondsSinceEpoch.toString(),
                  },
                ),
            headers: const <String, String>{
              'accept': 'application/json',
              'cache-control': 'no-cache',
            },
          )
          .timeout(const Duration(seconds: 3));
      if (response.statusCode != 200) {
        return null;
      }
      final Object? decoded = jsonDecode(response.body);
      if (decoded is! Map<dynamic, dynamic>) {
        return null;
      }
      return SharedOcrConfig.fromJson(Map<String, dynamic>.from(decoded));
    } catch (_) {
      return null;
    } finally {
      if (client == null) {
        requestClient.close();
      }
    }
  }
}

class SharedOcrPreference {
  const SharedOcrPreference._();

  static const String _key = 'web_ocr_use_shared';

  static Future<bool> isEnabled(bool configDefault) async {
    try {
      final SharedPreferences preferences = await SharedPreferences.getInstance();
      return preferences.getBool(_key) ?? configDefault;
    } catch (_) {
      return configDefault;
    }
  }

  static Future<void> setEnabled(bool enabled) async {
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_key, enabled);
  }
}

class VisionApiException implements Exception {
  const VisionApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Manual JSON model for the exact 11 fields requested from the vision model.
class VisionRecognition {
  const VisionRecognition({
    required this.airline,
    required this.flightDate,
    required this.flightNo,
    required this.aircraftNo,
    required this.gate,
    required this.baggageCount,
    required this.staffCount,
    required this.securityStaff,
    required this.groundStaff,
    required this.carrierRep,
    required this.remark,
  });

  factory VisionRecognition.fromJson(Map<String, dynamic> json) {
    return VisionRecognition(
      airline: _asString(json['airline']).trim(),
      flightDate: _asString(json['flightDate']).trim(),
      flightNo: _asString(json['flightNo']).trim(),
      aircraftNo: _asString(json['aircraftNo']).trim(),
      gate: _asString(json['gate']).trim(),
      baggageCount: _asNullableInt(json['baggageCount']),
      staffCount: _asNullableInt(json['staffCount']),
      securityStaff: _asStringList(json['securityStaff']),
      groundStaff: _asString(json['groundStaff']).trim(),
      carrierRep: _asString(json['carrierRep']).trim(),
      remark: _asString(json['remark']).trim(),
    );
  }

  final String airline;
  final String flightDate;
  final String flightNo;
  final String aircraftNo;
  final String gate;
  final int? baggageCount;
  final int? staffCount;
  final List<String> securityStaff;
  final String groundStaff;
  final String carrierRep;
  final String remark;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'airline': airline,
      'flightDate': flightDate,
      'flightNo': flightNo,
      'aircraftNo': aircraftNo,
      'gate': gate,
      'baggageCount': baggageCount,
      'staffCount': staffCount,
      'securityStaff': securityStaff,
      'groundStaff': groundStaff,
      'carrierRep': carrierRep,
      'remark': remark,
    };
  }

  /// Maps model JSON with the field rules defined by the airport-ledger skill.
  TaskFields toTaskFields() {
    final String normalizedFlight = TaskFields.normalizeFlightNo(flightNo);
    final String derivedAirline = TaskFields.airlineFromFlightNo(normalizedFlight);
    return TaskFields(
      airline: derivedAirline.isEmpty ? airline.trim() : derivedAirline,
      flightDate: normalizeFlightDate(flightDate),
      flightNo: normalizedFlight,
      aircraftNo: normalizeAircraftNo(aircraftNo),
      gate: gate.trim(),
      baggageCount: baggageCount,
      staffCount: staffCount,
      securityStaff: securityStaff,
      groundStaff: groundStaff.trim(),
      carrierRep: carrierRep.trim(),
      remark: remark.trim(),
    );
  }
}

class VisionRecognitionResult {
  const VisionRecognitionResult._({
    required this.recognitionStatus,
    required this.fields,
    this.message,
    this.provider,
    this.confidence,
    this.minimumConfidence,
  });

  factory VisionRecognitionResult.recognized(
    TaskFields fields, {
    String? provider,
    double? confidence,
    double? minimumConfidence,
  }) {
    return VisionRecognitionResult._(
      recognitionStatus: RecognitionStatus.recognized,
      fields: fields,
      provider: provider,
      confidence: confidence,
      minimumConfidence: minimumConfidence,
    );
  }

  factory VisionRecognitionResult.pending(
    String message, {
    String? provider,
  }) {
    return VisionRecognitionResult._(
      recognitionStatus: RecognitionStatus.pending,
      fields: const TaskFields(),
      message: message,
      provider: provider,
    );
  }

  final RecognitionStatus recognitionStatus;
  final TaskFields fields;
  final String? message;
  final String? provider;
  final double? confidence;
  final double? minimumConfidence;

  bool get isRecognized => recognitionStatus == RecognitionStatus.recognized;
}

class VisionApi {
  VisionApi({
    http.Client? client,
    VisionApiConfig? config,
    Future<VisionApiConfig> Function()? configProvider,
    this.timeout = const Duration(seconds: 30),
    this.maxImageDimension = 1600,
    this.jpegQuality = 82,
  }) : _client = client ?? http.Client(),
       _config = config,
       _configProvider =
           configProvider ??
           (config == null ? () async => VisionApiConfig.fromEnvironment() : null);

  static const String systemPrompt = '''
你是一个只输出 JSON 的机场登机口行李安检签单识别器。
只能返回一个合法的 JSON 对象，禁止 Markdown、代码块、解释或额外文字。
JSON 必须且只能包含以下 11 个字段：
{
  "airline": "航空公司",
  "flightDate": "航班日期，格式 YYYY.MM.DD",
  "flightNo": "航班号，大写",
  "aircraftNo": "机号，B- 开头，缺少横杠时补横杠",
  "gate": "登机口",
  "baggageCount": null,
  "staffCount": null,
  "securityStaff": ["安检检查人"],
  "groundStaff": "服务方工作人员（地服代理），选填",
  "carrierRep": "承运方",
  "remark": "备注"
}
要求：
1. baggageCount、staffCount 必须是 JSON 数字或 null；空白栏必须返回 null，只有签单明确写 0 或“零”时才返回 0。
2. securityStaff 必须是字符串数组；多人时拆成多个数组元素。
3. flightNo 转大写；aircraftNo 转大写并以 B- 开头。
4. 看不清或签单中没有的字段使用空字符串、空数组或 null，禁止猜测，严禁把空白填成 0。
5. securityStaff 只允许来源“服务方工作人员签字（安检）”，多人按空格、顿号或逗号拆成独立数组元素；禁止返回包含多个姓名的单个字符串。
6. groundStaff 只允许来源“服务方工作人员签字（仅限地服公司代理航班）”；carrierRep 只允许来源“承运方代表签字”。三处签字不得互换、串栏或重复借用。
7. baggageCount、staffCount 必须返回 JSON 数字或 null，不得返回带单位字符串。
''';

  final http.Client _client;
  final VisionApiConfig? _config;
  final Future<VisionApiConfig> Function()? _configProvider;
  final Duration timeout;
  final int maxImageDimension;
  final int jpegQuality;
  Future<SharedOcrConfig?>? _sharedConfigFuture;
  final Map<String, VisionRecognitionResult> _recognitionCache =
      <String, VisionRecognitionResult>{};

  /// Never throws to the UI. All failure paths return a pending result.
  Future<VisionRecognitionResult> recognizeImage(String imagePath) async {
    final Uint8List? sourceBytes = await PhotoStorage.readBytes(imagePath);
    if (sourceBytes == null || sourceBytes.isEmpty) {
      return VisionRecognitionResult.pending('本地签单照片不存在，请重新拍摄或选择');
    }
    return recognizeImageBytes(sourceBytes);
  }

  /// Web and native entry point when photo bytes have already been loaded.
  Future<VisionRecognitionResult> recognizeImageBytes(
    Uint8List sourceBytes,
  ) async {
    final VisionApiConfig config = await _resolveConfig();
    if (!config.isConfigured) {
      return VisionRecognitionResult.pending(
        '未完成视觉模型设置，请检查团队共享识别或手动备用配置',
      );
    }

    try {
      final Uint8List compressed = compressImageBytes(
        sourceBytes,
        maxDimension: maxImageDimension,
        quality: jpegQuality,
      );
      final String cacheKey = _fingerprint(compressed);
      final VisionRecognitionResult? cached = _recognitionCache.remove(cacheKey);
      if (cached != null) {
        _recognitionCache[cacheKey] = cached;
        return cached;
      }
      final String base64Image = base64Encode(compressed);
      final Map<String, dynamic> requestBody = <String, dynamic>{
        'model': config.model,
        'temperature': 0,
        'max_tokens': 400,
        'messages': <Map<String, dynamic>>[
          <String, dynamic>{
            'role': 'system',
            'content': systemPrompt,
          },
          <String, dynamic>{
            'role': 'user',
            'content': <Map<String, dynamic>>[
              <String, dynamic>{
                'type': 'text',
                'text': '读取图片中的签单。严格按 system prompt 返回 JSON，不要输出其他内容。',
              },
              <String, dynamic>{
                'type': 'image_url',
                'image_url': <String, dynamic>{
                  'url': 'data:image/jpeg;base64,$base64Image',
                },
              },
            ],
          },
        ],
      };
      final http.Response response = await _client
          .post(
            _resolveEndpoint(config),
            headers: <String, String>{
              'content-type': 'application/json; charset=UTF-8',
              'accept': 'application/json',
              if (config.apiKey.trim().isNotEmpty)
                'authorization': 'Bearer ${config.apiKey.trim()}',
            },
            body: jsonEncode(requestBody),
          )
          .timeout(timeout);

      if (response.statusCode != 200 && response.statusCode != 201) {
        String detail = '';
        try {
          final Object? decoded = jsonDecode(response.body);
          if (decoded is Map<dynamic, dynamic>) {
            final Object? upstreamError = decoded['error'];
            if (upstreamError is Map<dynamic, dynamic>) {
              detail = upstreamError['message']?.toString() ?? '';
            } else {
              detail = upstreamError?.toString() ?? '';
            }
          }
        } catch (_) {
          // Keep the HTTP status fallback without exposing response bodies.
        }
        return VisionRecognitionResult.pending(
          detail.isEmpty
              ? '视觉识别失败：HTTP ${response.statusCode}'
              : '视觉识别失败：$detail（HTTP ${response.statusCode}）',
        );
      }
      final Map<String, dynamic> responseJson = _decodeResponse(response.body);
      final String content = _extractMessageContent(responseJson);
      final VisionRecognition recognition = VisionRecognition.fromJson(
        parseVisionJsonContent(content),
      );
      final VisionRecognitionResult recognized = VisionRecognitionResult.recognized(
        recognition.toTaskFields(),
      );
      _recognitionCache[cacheKey] = recognized;
      if (_recognitionCache.length > 8) {
        _recognitionCache.remove(_recognitionCache.keys.first);
      }
      return recognized;
    } on TimeoutException {
      return VisionRecognitionResult.pending(
        '视觉识别超时 30 秒，请稍后重试或手动填写',
      );
    } on http.ClientException {
      return VisionRecognitionResult.pending(
        '当前无网络，照片已保存在本地，可联网后重试',
      );
    } on FormatException {
      return VisionRecognitionResult.pending(
        '视觉模型未返回有效 JSON，请稍后重试或手动填写',
      );
    } on VisionApiException catch (error) {
      return VisionRecognitionResult.pending(error.message);
    } catch (error) {
      final String detail = error.toString().toLowerCase();
      if (detail.contains('socketexception') ||
          detail.contains('network is unreachable') ||
          detail.contains('failed host lookup') ||
          detail.contains('connection refused') ||
          detail.contains('clientexception')) {
        return VisionRecognitionResult.pending(
          '当前无网络，照片已保存在本地，可联网后重试',
        );
      }
      return VisionRecognitionResult.pending(
        '视觉识别暂时不可用，请稍后重试或手动填写',
      );
    }
  }

  void close() {
    _client.close();
  }

  Uri _resolveEndpoint(VisionApiConfig config) {
    final Uri uri = Uri.parse(config.endpoint.trim());
    if (config.sharedProxy) {
      return uri;
    }
    final String path = uri.path.replaceAll(RegExp(r'/+$'), '');
    if (path.endsWith('/chat/completions')) {
      return uri;
    }
    final String resolvedPath = path.endsWith('/v1')
        ? '$path/chat/completions'
        : '$path/v1/chat/completions';
    return uri.replace(path: resolvedPath);
  }

  Future<VisionApiConfig> _resolveConfig() async {
    if (_config != null) {
      return _config;
    }
    if (kIsWeb) {
      final SharedOcrConfig? shared = await _loadSharedConfig();
      if (shared != null && shared.isUsable) {
        final bool enabled = await SharedOcrPreference.isEnabled(
          shared.useSharedOcr,
        );
        if (enabled) {
          return VisionApiConfig(
            endpoint: shared.ocrProxyUrl,
            apiKey: '',
            model: shared.ocrModel,
            sharedProxy: true,
          );
        }
      }
    }
    return _configProvider!();
  }

  Future<SharedOcrConfig?> _loadSharedConfig() {
    return _sharedConfigFuture ??= SharedOcrConfig.load(client: _client);
  }

  String _fingerprint(Uint8List bytes) {
    int hash = 0x811C9DC5;
    for (final int value in bytes) {
      hash ^= value;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return '${bytes.length}:${hash.toRadixString(16)}';
  }

  Map<String, dynamic> _decodeResponse(String body) {
    final Object? decoded = jsonDecode(body);
    if (decoded is Map<String, dynamic>) {
      return decoded;
    }
    if (decoded is Map<dynamic, dynamic>) {
      return Map<String, dynamic>.from(decoded);
    }
    throw const FormatException('Response root is not an object');
  }
}

/// Loads and compresses a stored photo before Base64 upload.
Future<Uint8List> compressImageFile(
  String imagePath, {
  int maxDimension = 1600,
  int quality = 82,
}) async {
  final Uint8List? bytes = await PhotoStorage.readBytes(imagePath);
  if (bytes == null || bytes.isEmpty) {
    throw const VisionApiException('本地照片不存在或无法读取');
  }
  return compressImageBytes(
    bytes,
    maxDimension: maxDimension,
    quality: quality,
  );
}

Uint8List compressImageBytes(
  Uint8List sourceBytes, {
  int maxDimension = 1600,
  int quality = 82,
}) {
  img.Image? decoded = img.decodeImage(sourceBytes);
  if (decoded == null) {
    throw const VisionApiException('本地照片无法解码');
  }
  decoded = img.bakeOrientation(decoded);
  final int longestSide = decoded.width > decoded.height ? decoded.width : decoded.height;
  if (longestSide > maxDimension) {
    if (decoded.width >= decoded.height) {
      decoded = img.copyResize(
        decoded,
        width: maxDimension,
        interpolation: img.Interpolation.average,
      );
    } else {
      decoded = img.copyResize(
        decoded,
        height: maxDimension,
        interpolation: img.Interpolation.average,
      );
    }
  }
  return img.encodeJpg(decoded, quality: quality);
}

Map<String, dynamic> parseVisionJsonContent(String content) {
  String value = content.trim();
  if (value.startsWith('```')) {
    value = value
        .replaceFirst(RegExp(r'^```(?:json)?\s*'), '')
        .replaceFirst(RegExp(r'\s*```$'), '')
        .trim();
  }
  final int start = value.indexOf('{');
  final int end = value.lastIndexOf('}');
  if (start < 0 || end <= start) {
    throw const FormatException('No JSON object found');
  }
  final Object? decoded = jsonDecode(value.substring(start, end + 1));
  if (decoded is Map<String, dynamic>) {
    return decoded;
  }
  if (decoded is Map<dynamic, dynamic>) {
    return Map<String, dynamic>.from(decoded);
  }
  throw const FormatException('JSON root is not an object');
}

String _extractMessageContent(Map<String, dynamic> response) {
  final Object? choices = response['choices'];
  if (choices is List<dynamic> && choices.isNotEmpty) {
    final Object? first = choices.first;
    if (first is Map<dynamic, dynamic>) {
      final Object? message = first['message'];
      if (message is Map<dynamic, dynamic>) {
        final Object? content = message['content'];
        if (content is String && content.trim().isNotEmpty) {
          return content;
        }
        if (content is List<dynamic>) {
          final String joined = content
              .whereType<Map<dynamic, dynamic>>()
              .map((Map<dynamic, dynamic> item) => item['text']?.toString() ?? '')
              .join();
          if (joined.trim().isNotEmpty) {
            return joined;
          }
        }
      }
    }
  }
  throw const VisionApiException('视觉模型响应中没有识别内容');
}

String _asString(Object? value) {
  if (value == null) {
    return '';
  }
  return value is String ? value : value.toString();
}

int? _asNullableInt(Object? value) {
  if (value == null) {
    return null;
  }
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  if (value is String) {
    final String trimmed = value.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    if (trimmed == '零') {
      return 0;
    }
    final RegExpMatch? match = RegExp(r'-?\d+').firstMatch(value);
    return int.tryParse(match?.group(0) ?? '');
  }
  return null;
}

List<String> _asStringList(Object? value) {
  if (value is List<dynamic>) {
    return value
        .map((Object? item) => _asString(item).trim())
        .where((String item) => item.isNotEmpty)
        .toList(growable: false);
  }
  if (value is String) {
    return value
        .split(RegExp(r'[、,，;；\n]+'))
        .map((String item) => item.trim())
        .where((String item) => item.isNotEmpty)
        .toList(growable: false);
  }
  return const <String>[];
}
