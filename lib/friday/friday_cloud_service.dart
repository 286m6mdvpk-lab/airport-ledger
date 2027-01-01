import 'dart:convert';

import 'package:http/http.dart' as http;

import 'friday_models.dart';

class FridayCloudService {
  FridayCloudService({
    http.Client? client,
    this.endpoint = 'https://airport-ocr-pages.pages.dev',
  }) : _client = client ?? http.Client();

  final http.Client _client;
  final String endpoint;
  DateTime? _weatherCachedAt;
  FridayWeatherSummary? _weatherCache;
  final Map<String, String> _speechCache = <String, String>{};

  Future<String?> chat({
    required String userText,
    FridayWeatherSummary? weather,
  }) async {
    try {
      final String weatherContext = weather == null
          ? ''
          : '当前天气：${weather.city} ${weather.temperature.toStringAsFixed(1)}°C，'
                '${weather.description}，降雨概率${weather.rainProbability}%。';
      final http.Response response = await _client
          .post(
            Uri.parse('$endpoint/api/friday/chat'),
            headers: const <String, String>{
              'content-type': 'application/json; charset=UTF-8',
              'accept': 'application/json',
            },
            body: jsonEncode(<String, dynamic>{
              'message': userText,
              'context': weatherContext,
            }),
          )
          .timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) return null;
      final Object? decoded = jsonDecode(response.body);
      if (decoded is Map<dynamic, dynamic>) {
        final String text = decoded['text']?.toString().trim() ?? '';
        return text.isEmpty ? null : text;
      }
    } catch (_) {
      // Cloud intelligence is optional; deterministic Friday behavior remains.
    }
    return null;
  }

  Future<FridayWeatherSummary> weather(
    String city, {
    double? latitude,
    double? longitude,
  }) async {
    if (_weatherCache != null &&
        _weatherCachedAt != null &&
        DateTime.now().difference(_weatherCachedAt!) < const Duration(minutes: 15) &&
        _weatherCache!.city == city) {
      return _weatherCache!;
    }
    double? resolvedLatitude = latitude;
    double? resolvedLongitude = longitude;
    if (resolvedLatitude == null || resolvedLongitude == null) {
      final http.Response geoResponse = await _client
          .get(
            Uri.https(
              'geocoding-api.open-meteo.com',
              '/v1/search',
              <String, String>{
                'name': city,
                'count': '1',
                'language': 'zh',
                'format': 'json',
              },
            ),
          )
          .timeout(const Duration(seconds: 8));
      if (geoResponse.statusCode != 200) {
        throw StateError('天气城市查询失败');
      }
      final Map<String, dynamic> geo = Map<String, dynamic>.from(
        jsonDecode(geoResponse.body) as Map<dynamic, dynamic>,
      );
      final List<dynamic> results = geo['results'] as List<dynamic>? ?? const <dynamic>[];
      if (results.isEmpty || results.first is! Map<dynamic, dynamic>) {
        throw StateError('未找到城市 $city');
      }
      final Map<String, dynamic> location = Map<String, dynamic>.from(
        results.first as Map<dynamic, dynamic>,
      );
      resolvedLatitude = (location['latitude'] as num).toDouble();
      resolvedLongitude = (location['longitude'] as num).toDouble();
    }
    final http.Response weatherResponse = await _client
        .get(
          Uri.https('api.open-meteo.com', '/v1/forecast', <String, String>{
            'latitude': resolvedLatitude.toString(),
            'longitude': resolvedLongitude.toString(),
            'current': 'temperature_2m,apparent_temperature,weather_code,wind_speed_10m',
            'daily': 'precipitation_probability_max',
            'forecast_days': '1',
            'timezone': 'auto',
          }),
        )
        .timeout(const Duration(seconds: 8));
    if (weatherResponse.statusCode != 200) {
      throw StateError('天气服务暂时不可用');
    }
    final Map<String, dynamic> decoded = Map<String, dynamic>.from(
      jsonDecode(weatherResponse.body) as Map<dynamic, dynamic>,
    );
    final Map<String, dynamic> current = Map<String, dynamic>.from(
      decoded['current'] as Map<dynamic, dynamic>,
    );
    final Map<String, dynamic> daily = Map<String, dynamic>.from(
      decoded['daily'] as Map<dynamic, dynamic>,
    );
    final List<dynamic> rain =
        daily['precipitation_probability_max'] as List<dynamic>? ?? const <dynamic>[];
    final int weatherCode = (current['weather_code'] as num?)?.toInt() ?? 0;
    final FridayWeatherSummary summary = FridayWeatherSummary(
      city: city,
      temperature: (current['temperature_2m'] as num).toDouble(),
      apparentTemperature: (current['apparent_temperature'] as num).toDouble(),
      description: _weatherDescription(weatherCode),
      rainProbability: (rain.isEmpty ? 0 : (rain.first as num).toInt()),
      windSpeed: (current['wind_speed_10m'] as num).toDouble(),
    );
    _weatherCache = summary;
    _weatherCachedAt = DateTime.now();
    return summary;
  }

  Future<List<FridayNewsItem>> news({
    String category = 'top',
    int limit = 5,
  }) async {
    final http.Response response = await _client
        .get(
          Uri.parse('$endpoint/api/friday/news').replace(
            queryParameters: <String, String>{
              'category': category,
              'limit': limit.toString(),
            },
          ),
        )
        .timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) {
      throw StateError('新闻服务暂时不可用');
    }
    final Map<String, dynamic> decoded = Map<String, dynamic>.from(
      jsonDecode(response.body) as Map<dynamic, dynamic>,
    );
    final List<dynamic> items = decoded['items'] as List<dynamic>? ?? const <dynamic>[];
    return items
        .whereType<Map<dynamic, dynamic>>()
        .map((Map<dynamic, dynamic> raw) {
          final Map<String, dynamic> item = Map<String, dynamic>.from(raw);
          return FridayNewsItem(
            title: item['title']?.toString() ?? '',
            link: item['link']?.toString() ?? '',
            source: item['source']?.toString() ?? '新闻',
            published: item['published']?.toString() ?? '',
            summary: item['summary']?.toString() ?? '',
          );
        })
        .where((FridayNewsItem item) => item.title.isNotEmpty)
        .take(limit)
        .toList(growable: false);
  }

  Future<String?> synthesizeSpeech({
    required String text,
    required FridayVoiceStyle style,
  }) async {
    final String key = '${style.name}\n$text';
    final String? cached = _speechCache[key];
    if (cached != null) return cached;
    try {
      final http.Response response = await _client
          .post(
            Uri.parse('$endpoint/api/friday/tts'),
            headers: const <String, String>{
              'content-type': 'application/json; charset=UTF-8',
              'accept': 'application/json',
            },
            body: jsonEncode(<String, dynamic>{
              'text': text,
              'style': style.name,
            }),
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) return null;
      final Object? decoded = jsonDecode(response.body);
      if (decoded is! Map<dynamic, dynamic>) return null;
      final String audio = decoded['audioBase64']?.toString() ?? '';
      if (audio.isEmpty) return null;
      _speechCache[key] = audio;
      if (_speechCache.length > 48) {
        _speechCache.remove(_speechCache.keys.first);
      }
      return audio;
    } catch (_) {
      return null;
    }
  }

  static String _weatherDescription(int code) {
    if (code == 0) return '晴朗';
    if (code <= 3) return '多云';
    if (code == 45 || code == 48) return '有雾';
    if (code >= 51 && code <= 57) return '毛毛雨';
    if (code >= 61 && code <= 67) return '有雨';
    if (code >= 71 && code <= 77) return '有雪';
    if (code >= 80 && code <= 82) return '阵雨';
    if (code >= 95) return '雷雨';
    return '天气变化';
  }

  void close() {
    _client.close();
  }
}
