import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'friday_models.dart';
import 'friday_platform_service.dart';

FridayPlatformService createFridayPlatformService({required bool preview}) {
  if (preview) {
    return FridayWebPreviewPlatformService();
  }
  return const FridayNoopPlatformService();
}

class FridayWebPreviewPlatformService implements FridayPlatformService {
  final StreamController<FridayPlatformEvent> _events =
      StreamController<FridayPlatformEvent>.broadcast();
  web.HTMLAudioElement? _cloudAudio;

  @override
  Stream<FridayPlatformEvent> get events => _events.stream;

  @override
  Future<bool> appIsForeground() async => !web.document.hidden;

  @override
  Future<bool> createCalendarEvent({
    required String title,
    required DateTime start,
    required DateTime end,
  }) async {
    _events.add(
      FridayPlatformEvent(
        type: 'calendar_preview',
        text:
            '$title · ${start.month}月${start.day}日 '
            '${start.hour.toString().padLeft(2, '0')}:'
            '${start.minute.toString().padLeft(2, '0')}',
      ),
    );
    return true;
  }

  @override
  Future<Map<String, double>?> currentLocation() async => <String, double>{
    'latitude': 22.5431,
    'longitude': 114.0579,
  };

  @override
  Future<void> dispose() async {
    await _events.close();
    web.window.speechSynthesis.cancel();
  }

  @override
  Future<bool> musicCommand(String command, {String? query}) async {
    return true;
  }

  @override
  Future<Map<String, bool>> permissionStatus() async => const <String, bool>{
    'microphone': true,
    'speech': true,
    'calendar': true,
    'location': true,
    'notifications': true,
  };

  @override
  Future<List<FridayCalendarEvent>> readTodayEvents() async {
    final DateTime now = DateTime.now();
    return <FridayCalendarEvent>[
      FridayCalendarEvent(
        title: '区域二大队四中队交接班',
        start: DateTime(now.year, now.month, now.day, 8),
        end: DateTime(now.year, now.month, now.day, 8, 30),
      ),
      FridayCalendarEvent(
        title: '晚高峰保障复盘',
        start: DateTime(now.year, now.month, now.day, 18),
        end: DateTime(now.year, now.month, now.day, 18, 30),
      ),
    ];
  }

  @override
  Future<bool> requestPermission(String permission) async => true;

  @override
  Future<void> speak(
    String text, {
    required FridayVoiceStyle style,
  }) async {
    await _speakInternal(text, style);
  }

  @override
  Future<bool> playBase64Audio({
    required String audioBase64,
    required String mimeType,
  }) async {
    try {
      _cloudAudio?.pause();
      final web.HTMLAudioElement audio = web.HTMLAudioElement();
      _cloudAudio = audio;
      audio.src = 'data:$mimeType;base64,$audioBase64';
      audio.onplay = ((web.Event _) {
        _events.add(const FridayPlatformEvent(type: 'speech_start'));
      }).toJS;
      audio.onended = ((web.Event _) {
        _events.add(const FridayPlatformEvent(type: 'speech_end'));
      }).toJS;
      audio.onerror = ((web.Event _) {
        _events.add(const FridayPlatformEvent(type: 'speech_end'));
      }).toJS;
      await audio.play().toDart;
      return true;
    } catch (_) {
      _events.add(const FridayPlatformEvent(type: 'speech_end'));
      return false;
    }
  }

  @override
  Future<String> speakPreview({
    required String text,
    required FridayVoiceStyle style,
  }) async {
    final String? voiceName = await _speakInternal(text, style);
    return voiceName == null ? '浏览器不支持语音播放' : '已使用 $voiceName 试听';
  }

  Future<String?> _speakInternal(
    String text,
    FridayVoiceStyle style,
  ) async {
    try {
      final web.SpeechSynthesisUtterance utterance = web.SpeechSynthesisUtterance(text);
      utterance.onstart = ((web.Event _) {
        _events.add(const FridayPlatformEvent(type: 'speech_start'));
      }).toJS;
      utterance.onend = ((web.Event _) {
        _events.add(const FridayPlatformEvent(type: 'speech_end'));
      }).toJS;
      utterance.onerror = ((web.Event _) {
        _events.add(const FridayPlatformEvent(type: 'speech_end'));
      }).toJS;
      final bool chinese = RegExp(r'[\u4e00-\u9fff]').hasMatch(text);
      utterance.lang = chinese ? 'zh-CN' : 'en-GB';
      switch (style) {
        case FridayVoiceStyle.britishButler:
          utterance.rate = chinese ? 0.88 : 0.9;
          utterance.pitch = 0.78;
        case FridayVoiceStyle.calmOperations:
          utterance.rate = 0.94;
          utterance.pitch = 0.86;
        case FridayVoiceStyle.concise:
          utterance.rate = 1.02;
          utterance.pitch = 0.9;
        case FridayVoiceStyle.clearHeroine:
          utterance.rate = 0.98;
          utterance.pitch = 1.12;
        case FridayVoiceStyle.gentleHeroine:
          utterance.rate = 0.94;
          utterance.pitch = 1.05;
      }
      final JSArray<web.SpeechSynthesisVoice> voices = web.window.speechSynthesis.getVoices();
      web.SpeechSynthesisVoice? selected;
      for (final web.SpeechSynthesisVoice voice in voices.toDart) {
        final String name = voice.name.toLowerCase();
        final String lang = voice.lang.toLowerCase();
        if (chinese &&
            lang.startsWith('zh') &&
            (name.contains('yunxi') ||
                name.contains('yunjian') ||
                name.contains('kangkang') ||
                name.contains('male') ||
                name.contains('danny'))) {
          selected = voice;
          break;
        }
        if (!chinese &&
            lang.startsWith('en-gb') &&
            (name.contains('ryan') ||
                name.contains('daniel') ||
                name.contains('george') ||
                name.contains('male'))) {
          selected = voice;
          break;
        }
      }
      selected ??= voices.toDart.cast<web.SpeechSynthesisVoice?>().firstWhere(
        (web.SpeechSynthesisVoice? voice) =>
            voice != null && voice.lang.toLowerCase().startsWith(chinese ? 'zh' : 'en'),
        orElse: () => null,
      );
      if (selected != null) {
        utterance.voice = selected;
      }
      web.window.speechSynthesis.cancel();
      web.window.speechSynthesis.speak(utterance);
      return selected?.name ?? '系统合成语音';
    } catch (_) {
      return null;
    }
  }

  @override
  Future<bool> startManualListening() async {
    _events.add(
      const FridayPlatformEvent(
        type: 'notice',
        message: '电脑预览不直接录音，请在对话页输入或点情景按钮模拟说话',
      ),
    );
    return false;
  }

  @override
  Future<bool> startMonitoring({
    required double sensitivity,
    FridayInputSource inputSource = FridayInputSource.automatic,
    FridayOutputSource outputSource = FridayOutputSource.automatic,
  }) async {
    _events.add(
      const FridayPlatformEvent(
        type: 'state',
        message: 'preview_monitoring',
      ),
    );
    return true;
  }

  @override
  Future<void> stopMonitoring() async {}

  @override
  Future<void> stopSpeaking() async {
    web.window.speechSynthesis.cancel();
    _cloudAudio?.pause();
  }

  @override
  Future<Map<String, bool>> watchStatus() async => const <String, bool>{
    'supported': false,
    'activated': false,
    'reachable': false,
  };

  @override
  Future<void> sendWatchMessage(Map<String, dynamic> message) async {}

  @override
  Future<bool> openAppSettings() async {
    _events.add(
      const FridayPlatformEvent(
        type: 'notice',
        message: '电脑预览：设置入口已打开',
      ),
    );
    return true;
  }
}
