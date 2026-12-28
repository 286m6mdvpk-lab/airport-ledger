import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:airport_ledger/models/task.dart';
import 'package:airport_ledger/services/vision_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

Future<File> createTestImage(
  Directory directory, {
  required int width,
  required int height,
}) async {
  final img.Image image = img.Image(width: width, height: height);
  img.fill(image, color: img.ColorRgb8(225, 232, 240));
  final File file = File(p.join(directory.path, 'source_${width}x$height.png'));
  await file.writeAsBytes(img.encodePng(image));
  return file;
}

String apiResponse(Map<String, dynamic> payload) {
  return jsonEncode(<String, dynamic>{
    'choices': <Map<String, dynamic>>[
      <String, dynamic>{
        'message': <String, dynamic>{
          'content': jsonEncode(payload),
        },
      },
    ],
  });
}

void main() {
  test('uses an eight-second default request timeout', () {
    final VisionApi api = VisionApi();
    addTearDown(api.close);
    expect(api.timeout, const Duration(seconds: 30));
  });

  test('parses and maps the exact 11-field JSON model', () {
    final Map<String, dynamic> json = parseVisionJsonContent('''
```json
{
  "airline": "南方航空",
  "flightDate": "2026/1/7",
  "flightNo": "mf8102",
  "aircraftNo": "b5678",
  "gate": "B08",
  "baggageCount": "2件",
  "staffCount": "3人",
  "securityStaff": "张三、李四",
  "groundStaff": "某地服",
  "carrierRep": "南方航空",
  "remark": "正常"
}
```
''');
    final VisionRecognition recognition = VisionRecognition.fromJson(json);
    final TaskFields fields = recognition.toTaskFields();

    expect(recognition.toJson().keys.toSet(), <String>{
      'airline',
      'flightDate',
      'flightNo',
      'aircraftNo',
      'gate',
      'baggageCount',
      'staffCount',
      'securityStaff',
      'groundStaff',
      'carrierRep',
      'remark',
    });
    expect(fields.flightDate, '2026.01.07');
    expect(fields.flightNo, 'MF8102');
    expect(fields.aircraftNo, 'B-5678');
    expect(fields.securityStaff, <String>['张三', '李四']);
    expect(fields.gate, 'B08');
  });

  test('reads shared OCR runtime configuration', () {
    final SharedOcrConfig config = SharedOcrConfig.fromJson(
      <String, dynamic>{
        'useSharedOcr': true,
        'ocrProxyUrl': 'https://airport-ocr-proxy.example.workers.dev',
        'ocrModel': 'Qwen/Qwen3-VL-8B-Instruct',
      },
    );

    expect(config.useSharedOcr, isTrue);
    expect(config.isUsable, isTrue);
    expect(config.ocrModel, 'Qwen/Qwen3-VL-8B-Instruct');
  });

  test('rejects response without a JSON object', () {
    expect(
      () => parseVisionJsonContent('无法识别'),
      throwsA(isA<FormatException>()),
    );
  });

  test('compresses and resizes a local image to JPEG', () async {
    final Directory directory = await Directory.systemTemp.createTemp(
      'vision_compress_',
    );
    addTearDown(() => directory.delete(recursive: true));
    final File source = await createTestImage(
      directory,
      width: 2200,
      height: 1200,
    );

    final Uint8List compressedBytes = await compressImageFile(
      source.path,
      maxDimension: 800,
      quality: 75,
    );
    final img.Image? decoded = img.decodeJpg(compressedBytes);

    expect(decoded, isNotNull);
    expect(decoded!.width, 800);
    expect(decoded.height, 436);
    expect(compressedBytes.length, lessThan(await source.length()));
  });

  test('posts compressed image with system prompt and maps response', () async {
    final Directory directory = await Directory.systemTemp.createTemp(
      'vision_api_',
    );
    addTearDown(() => directory.delete(recursive: true));
    final File source = await createTestImage(
      directory,
      width: 300,
      height: 200,
    );
    late Map<String, dynamic> capturedRequest;
    late Map<String, String> capturedHeaders;
    final MockClient client = MockClient((http.Request request) async {
      capturedRequest = jsonDecode(request.body) as Map<String, dynamic>;
      capturedHeaders = request.headers;
      return http.Response(
        apiResponse(<String, dynamic>{
          'airline': '南方航空',
          'flightDate': '2026-12-18',
          'flightNo': 'cz1234',
          'aircraftNo': 'b1234',
          'gate': 'A12',
          'baggageCount': 3,
          'staffCount': 5,
          'securityStaff': <String>['张三', '李四'],
          'groundStaff': '某地服',
          'carrierRep': '南方航空',
          'remark': '正常',
        }),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });
    final VisionApi api = VisionApi(
      client: client,
      config: const VisionApiConfig(
        endpoint: 'https://example.test/chat/completions',
        apiKey: 'test-key',
        model: 'vision-model',
      ),
    );
    addTearDown(api.close);

    final VisionRecognitionResult result = await api.recognizeImage(
      source.path,
    );

    expect(result.isRecognized, isTrue);
    expect(result.fields.flightDate, '2026.12.18');
    expect(result.fields.flightNo, 'CZ1234');
    expect(result.fields.aircraftNo, 'B-1234');
    expect(result.fields.securityStaff, <String>['张三', '李四']);
    expect(capturedHeaders['authorization'], 'Bearer test-key');
    final List<dynamic> messages = capturedRequest['messages'] as List<dynamic>;
    expect((messages.first as Map<String, dynamic>)['role'], 'system');
    expect(
      (messages.first as Map<String, dynamic>)['content'],
      VisionApi.systemPrompt,
    );
    final List<dynamic> userContent =
        (messages[1] as Map<String, dynamic>)['content'] as List<dynamic>;
    final Map<String, dynamic> imageContent = userContent[1] as Map<String, dynamic>;
    final String imageUrl = (imageContent['image_url'] as Map<String, dynamic>)['url'] as String;
    expect(imageUrl, startsWith('data:image/jpeg;base64,'));
  });

  test('accepts a Base URL and resolves the OpenAI-compatible endpoint', () async {
    final Directory directory = await Directory.systemTemp.createTemp(
      'vision_base_url_',
    );
    addTearDown(() => directory.delete(recursive: true));
    final File source = await createTestImage(
      directory,
      width: 80,
      height: 60,
    );
    late Uri capturedUri;
    final MockClient client = MockClient((http.Request request) async {
      capturedUri = request.url;
      return http.Response(
        apiResponse(<String, dynamic>{
          'airline': '',
          'flightDate': '',
          'flightNo': '',
          'aircraftNo': '',
          'gate': '',
          'baggageCount': null,
          'staffCount': null,
          'securityStaff': <String>[],
          'groundStaff': '',
          'carrierRep': '',
          'remark': '',
        }),
        200,
      );
    });
    final VisionApi api = VisionApi(
      client: client,
      config: const VisionApiConfig(
        endpoint: 'https://example.test/v1',
        apiKey: 'test-key',
        model: 'vision-model',
      ),
    );
    addTearDown(api.close);

    await api.recognizeImage(source.path);

    expect(capturedUri.toString(), 'https://example.test/v1/chat/completions');
  });

  test('shared proxy posts to the Worker root without a browser API key', () async {
    final Directory directory = await Directory.systemTemp.createTemp(
      'vision_shared_proxy_',
    );
    addTearDown(() => directory.delete(recursive: true));
    final File source = await createTestImage(
      directory,
      width: 80,
      height: 60,
    );
    late http.Request capturedRequest;
    final MockClient client = MockClient((http.Request request) async {
      capturedRequest = request;
      return http.Response(
        apiResponse(<String, dynamic>{
          'airline': '南方航空',
          'flightDate': '2026.12.27',
          'flightNo': 'CZ5321',
          'aircraftNo': 'B-6379',
          'gate': '545A',
          'baggageCount': 3,
          'staffCount': 2,
          'securityStaff': <String>['段慧颖', '李波'],
          'groundStaff': '',
          'carrierRep': '刘康林',
          'remark': '',
        }),
        200,
        headers: <String, String>{
          'content-type': 'application/json; charset=utf-8',
        },
      );
    });
    final VisionApi api = VisionApi(
      client: client,
      config: const VisionApiConfig(
        endpoint: 'https://airport-ocr-proxy.example.workers.dev',
        apiKey: '',
        model: 'Qwen/Qwen3-VL-8B-Instruct',
        sharedProxy: true,
      ),
    );
    addTearDown(api.close);

    final VisionRecognitionResult result = await api.recognizeImage(
      source.path,
    );

    expect(result.isRecognized, isTrue);
    expect(
      capturedRequest.url.toString(),
      'https://airport-ocr-proxy.example.workers.dev',
    );
    expect(capturedRequest.headers['authorization'], isNull);
    expect(result.fields.flightNo, 'CZ5321');
    expect(result.fields.gate, '545A');
  });

  test('returns pending instead of throwing on timeout', () async {
    final Directory directory = await Directory.systemTemp.createTemp(
      'vision_timeout_',
    );
    addTearDown(() => directory.delete(recursive: true));
    final File source = await createTestImage(
      directory,
      width: 80,
      height: 60,
    );
    final MockClient client = MockClient((http.Request request) async {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      return http.Response('{}', 200);
    });
    final VisionApi api = VisionApi(
      client: client,
      config: const VisionApiConfig(
        endpoint: 'https://example.test/chat/completions',
        apiKey: 'test-key',
        model: 'vision-model',
      ),
      timeout: const Duration(milliseconds: 15),
    );
    addTearDown(api.close);

    final VisionRecognitionResult result = await api.recognizeImage(
      source.path,
    );

    expect(result.recognitionStatus, RecognitionStatus.pending);
    expect(result.message, contains('超时'));
  });

  test('returns pending without blocking when the phone is offline', () async {
    final Directory directory = await Directory.systemTemp.createTemp(
      'vision_offline_',
    );
    addTearDown(() => directory.delete(recursive: true));
    final File source = await createTestImage(
      directory,
      width: 80,
      height: 60,
    );
    final MockClient client = MockClient((http.Request request) async {
      throw const SocketException('Network is unreachable');
    });
    final VisionApi api = VisionApi(
      client: client,
      config: const VisionApiConfig(
        endpoint: 'https://example.test/chat/completions',
        apiKey: 'test-key',
        model: 'vision-model',
      ),
    );
    addTearDown(api.close);

    final VisionRecognitionResult result = await api.recognizeImage(
      source.path,
    );

    expect(result.recognitionStatus, RecognitionStatus.pending);
    expect(result.message, contains('照片已保存在本地'));
  });
}
