import 'dart:async';

import 'package:airport_ledger/friday/friday_assistant_controller.dart';
import 'package:airport_ledger/friday/friday_cloud_service.dart';
import 'package:airport_ledger/friday/friday_feature.dart';
import 'package:airport_ledger/friday/friday_models.dart';
import 'package:airport_ledger/friday/friday_platform_service.dart';
import 'package:airport_ledger/friday/friday_task_gateway.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Friday is disabled in production web and Android, enabled on iOS/preview', () {
    expect(
      FridayFeature.enabledFor(
        isWeb: true,
        platform: TargetPlatform.android,
        previewEnabled: false,
      ),
      isFalse,
    );
    expect(
      FridayFeature.enabledFor(
        isWeb: false,
        platform: TargetPlatform.android,
        previewEnabled: false,
      ),
      isFalse,
    );
    expect(
      FridayFeature.enabledFor(
        isWeb: false,
        platform: TargetPlatform.iOS,
        previewEnabled: false,
      ),
      isTrue,
    );
    expect(
      FridayFeature.enabledFor(
        isWeb: true,
        platform: TargetPlatform.android,
        previewEnabled: true,
      ),
      isTrue,
    );
  });

  test('notification is captured, confirmed and recorded with cached time', () async {
    final _Harness h = await _Harness.create();
    final DateTime captured = DateTime(2026, 12, 28, 9, 21);

    await h.controller.processTranscript(
      '五两幺有溢出行李',
      passive: true,
      at: captured,
    );

    expect(h.controller.pending?.type, FridayPendingActionType.notification);
    expect(h.controller.lastAssistantText, contains('检测到 521 溢出行李'));

    await h.controller.processTranscript('是', at: captured.add(const Duration(seconds: 1)));

    expect(h.gateway.notifications.single.gateNumber, 521);
    expect(h.gateway.notifications.single.capturedAt, captured);
    expect(h.controller.pending, isNull);
  });

  test('no answer twice cancels and never creates a task', () async {
    final _Harness h = await _Harness.create();
    final DateTime at = DateTime(2026, 12, 28, 9, 21);
    await h.controller.processTranscript('五两幺有溢出行李', passive: true, at: at);
    await h.controller.processTranscript('不', at: at);
    expect(h.controller.pending?.attempt, 2);
    await h.controller.processTranscript('不', at: at);
    expect(h.controller.pending, isNull);
    expect(h.gateway.notifications, isEmpty);
    expect(h.controller.lastAssistantText, '已取消，不记录');
  });

  test('ten second timeout asks once more and then cancels', () async {
    final _Harness h = await _Harness.create();
    final DateTime at = DateTime(2026, 12, 28, 9, 21);
    await h.controller.processTranscript('五两幺有溢出行李', passive: true, at: at);
    await h.controller.handlePendingTimeout();
    expect(h.controller.pending?.attempt, 2);
    await h.controller.handlePendingTimeout();
    expect(h.controller.pending, isNull);
    expect(h.controller.lastAssistantText, '已取消，不记录');
  });

  test('same gate keyword within two minutes is suppressed', () async {
    final _Harness h = await _Harness.create();
    final DateTime at = DateTime(2026, 12, 28, 9, 21);
    await h.controller.processTranscript('五两幺有溢出行李', passive: true, at: at);
    await h.controller.processTranscript('是', at: at);
    final int spokenBefore = h.platform.spoken.length;

    await h.controller.processTranscript(
      '五两幺有溢出行李',
      passive: true,
      at: at.add(const Duration(seconds: 40)),
    );

    expect(h.controller.pending, isNull);
    expect(h.gateway.notifications.length, 1);
    expect(h.platform.spoken.length, spokenBefore);
  });

  test('pending gate can be corrected by voice before confirmation', () async {
    final _Harness h = await _Harness.create();
    final DateTime at = DateTime(2026, 12, 28, 9, 21);
    await h.controller.processTranscript('五两幺有溢出行李', passive: true, at: at);
    await h.controller.processTranscript('不是，是五六拐', at: at);
    expect(h.controller.pending?.gate?.gate, '567');
    await h.controller.processTranscript('是', at: at);
    expect(h.gateway.notifications.single.gateNumber, 567);
  });

  test('strong arrival phrase matches and records without a wake word', () async {
    final _Harness h = await _Harness.create();
    final DateTime at = DateTime(2026, 12, 28, 9, 30);
    await h.controller.processTranscript(
      '调度，五两幺溢出行李已到岗',
      passive: true,
      at: at,
    );
    expect(h.gateway.arrivals.single.gateNumber, 521);
    expect(h.gateway.arrivals.single.capturedAt, at);
    expect(h.controller.lastAssistantText, contains('到岗已记录'));
  });

  test('withdrawal requires confirmation and computes through gateway', () async {
    final _Harness h = await _Harness.create();
    final DateTime at = DateTime(2026, 12, 28, 9, 48);
    await h.controller.processTranscript('五两幺撤岗', passive: true, at: at);
    expect(h.controller.pending?.type, FridayPendingActionType.withdrawal);
    await h.controller.processTranscript('确认', at: at);
    expect(h.gateway.withdrawals.single.gateNumber, 521);
    expect(h.gateway.withdrawals.single.capturedAt, at);
  });

  test('ledger and photo flows confirm and protect locked camera', () async {
    final _Harness h = await _Harness.create(foreground: false);
    final DateTime at = DateTime(2026, 12, 28, 9, 50);

    await h.controller.processTranscript('生成台账', manualActive: true, at: at);
    expect(h.controller.pending?.type, FridayPendingActionType.ledger);
    await h.controller.processTranscript('是', at: at);
    expect(h.gateway.generatedLedgerCount, 1);

    await h.controller.processTranscript('拍照', manualActive: true, at: at);
    expect(h.gateway.cameraOpenCount, 0);
    expect(h.controller.lastAssistantText, contains('解锁'));
  });

  test('active wake, custom name, weather and music commands work', () async {
    final _Harness h = await _Harness.create();
    await h.controller.updateSettings(
      h.controller.settings.copyWith(wakeWord: '星期五', bossName: '队长'),
    );
    final DateTime at = DateTime(2026, 12, 28, 9, 52);

    await h.controller.processTranscript('星期五', at: at);
    expect(h.controller.lastAssistantText, '在，队长');
    await h.controller.processTranscript(
      '今天穿什么',
      at: at.add(const Duration(seconds: 1)),
      manualActive: true,
    );
    expect(h.controller.lastAssistantText, contains('深圳'));
    expect(h.controller.lastAssistantText, contains('建议'));

    await h.controller.processTranscript(
      '星期五，下一首',
      at: at.add(const Duration(seconds: 2)),
    );
    expect(h.platform.musicCommands, contains('next'));
  });

  test('Jarvis-style work briefings, repeat and temporary mute work', () async {
    final _Harness h = await _Harness.create();
    final DateTime at = DateTime(2026, 12, 28, 9, 55);

    await h.controller.processTranscript(
      '今天工作怎么样',
      manualActive: true,
      at: at,
    );
    expect(h.controller.lastAssistantText, contains('今天共 3 单'));
    expect(h.controller.lastAssistantText, contains('1 单已撤岗'));

    await h.controller.processTranscript(
      '还有哪些没撤岗',
      manualActive: true,
      at: at,
    );
    expect(h.controller.lastAssistantText, contains('521、567'));

    final int spokenBeforeMute = h.platform.spoken.length;
    await h.controller.processTranscript(
      '安静',
      manualActive: true,
      at: at,
    );
    await h.controller.processTranscript(
      '现在几点',
      manualActive: true,
      at: at,
    );
    expect(h.platform.spoken.length, spokenBeforeMute);

    await h.controller.processTranscript(
      '恢复声音',
      manualActive: true,
      at: at,
    );
    expect(h.platform.spoken.length, spokenBeforeMute + 1);
  });

  test('daily and technology news briefings can open one numbered item', () async {
    final _Harness h = await _Harness.create();
    final DateTime at = DateTime(2026, 12, 28, 10, 2);

    await h.controller.processTranscript(
      '科技新闻',
      manualActive: true,
      at: at,
    );
    expect(h.controller.lastAssistantText, contains('科技新闻'));
    expect(h.controller.lastAssistantText, contains('第1条'));

    await h.controller.processTranscript(
      '第二条',
      manualActive: true,
      at: at.add(const Duration(seconds: 1)),
    );
    expect(h.controller.lastAssistantText, contains('第二条新闻摘要'));
  });
}

class _Harness {
  _Harness(this.controller, this.gateway, this.platform);

  final FridayAssistantController controller;
  final FakeFridayTaskGateway gateway;
  final FakeFridayPlatformService platform;

  static Future<_Harness> create({bool foreground = true}) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final FakeFridayTaskGateway gateway = FakeFridayTaskGateway();
    final FakeFridayPlatformService platform = FakeFridayPlatformService(
      foreground: foreground,
    );
    final FridayAssistantController controller = FridayAssistantController(
      tasks: gateway,
      platform: platform,
      cloud: FakeFridayCloudService(),
      autoTimers: false,
    );
    await controller.initialize();
    return _Harness(controller, gateway, platform);
  }
}

class FakeFridayTaskGateway implements FridayTaskGateway {
  final List<({int gateNumber, DateTime capturedAt})> notifications =
      <({int gateNumber, DateTime capturedAt})>[];
  final List<({int gateNumber, DateTime capturedAt})> arrivals =
      <({int gateNumber, DateTime capturedAt})>[];
  final List<({int gateNumber, DateTime capturedAt})> withdrawals =
      <({int gateNumber, DateTime capturedAt})>[];
  int generatedLedgerCount = 0;
  int cameraOpenCount = 0;

  @override
  Future<String> copyArrivalSentence() async => '已复制到剪贴板';

  @override
  Future<String> currentTaskSummary() async => '当前任务 521，航班 CZ6551，状态已到岗。';

  @override
  Future<String> generateLedger({int? gateNumber}) async {
    generatedLedgerCount += 1;
    return '已生成台账';
  }

  @override
  Future<bool> hasCameraTarget() async => true;

  @override
  Future<void> openCamera() async {
    cameraOpenCount += 1;
  }

  @override
  Future<FridayArrivalResult> recordArrival({
    required int gateNumber,
    required DateTime capturedAt,
  }) async {
    arrivals.add((gateNumber: gateNumber, capturedAt: capturedAt));
    return const FridayArrivalResult(
      taskId: 'task-1',
      message: '已记录到场时间，短句已复制',
      createdWithoutNotification: false,
    );
  }

  @override
  Future<void> recordNotification({
    required int gateNumber,
    required DateTime capturedAt,
    String? suffix,
  }) async {
    notifications.add((gateNumber: gateNumber, capturedAt: capturedAt));
  }

  @override
  Future<void> recordWithdrawal({
    required int gateNumber,
    required DateTime capturedAt,
  }) async {
    withdrawals.add((gateNumber: gateNumber, capturedAt: capturedAt));
  }

  @override
  Future<FridayWorkSummary> workSummary() async {
    return const FridayWorkSummary(
      total: 3,
      inProgress: 2,
      completed: 1,
      unposted: 1,
      awaitingWithdrawalGates: <String>['521', '567'],
    );
  }
}

class FakeFridayPlatformService implements FridayPlatformService {
  FakeFridayPlatformService({required this.foreground});

  final bool foreground;
  final StreamController<FridayPlatformEvent> _events =
      StreamController<FridayPlatformEvent>.broadcast();
  final List<String> spoken = <String>[];
  final List<String> musicCommands = <String>[];
  bool monitoring = false;

  @override
  Stream<FridayPlatformEvent> get events => _events.stream;

  @override
  Future<bool> appIsForeground() async => foreground;

  @override
  Future<bool> createCalendarEvent({
    required String title,
    required DateTime start,
    required DateTime end,
  }) async => true;

  @override
  Future<Map<String, double>?> currentLocation() async => null;

  @override
  Future<void> dispose() async {
    await _events.close();
  }

  @override
  Future<bool> musicCommand(String command, {String? query}) async {
    musicCommands.add(command);
    return true;
  }

  @override
  Future<Map<String, bool>> permissionStatus() async => const <String, bool>{'microphone': true};

  @override
  Future<List<FridayCalendarEvent>> readTodayEvents() async => const <FridayCalendarEvent>[];

  @override
  Future<bool> requestPermission(String permission) async => true;

  @override
  Future<bool> openAppSettings() async => true;

  @override
  Future<void> speak(
    String text, {
    required FridayVoiceStyle style,
  }) async {
    spoken.add(text);
  }

  @override
  Future<bool> playBase64Audio({
    required String audioBase64,
    required String mimeType,
  }) async => false;

  @override
  Future<String> speakPreview({
    required String text,
    required FridayVoiceStyle style,
  }) async {
    spoken.add(text);
    return '已试听';
  }

  @override
  Future<bool> startManualListening() async => true;

  @override
  Future<bool> startMonitoring({
    required double sensitivity,
    FridayInputSource inputSource = FridayInputSource.automatic,
    FridayOutputSource outputSource = FridayOutputSource.automatic,
  }) async {
    monitoring = true;
    return true;
  }

  @override
  Future<void> stopMonitoring() async {
    monitoring = false;
  }

  @override
  Future<void> stopSpeaking() async {}

  @override
  Future<void> sendWatchMessage(Map<String, dynamic> message) async {}

  @override
  Future<Map<String, bool>> watchStatus() async => const <String, bool>{
    'supported': false,
    'activated': false,
    'reachable': false,
  };
}

class FakeFridayCloudService extends FridayCloudService {
  @override
  Future<String?> chat({
    required String userText,
    FridayWeatherSummary? weather,
  }) async {
    return '年会建议先确认时间地点和负责人。';
  }

  @override
  Future<FridayWeatherSummary> weather(
    String city, {
    double? latitude,
    double? longitude,
  }) async {
    return FridayWeatherSummary(
      city: city,
      temperature: 22,
      apparentTemperature: 22,
      description: '多云',
      rainProbability: 20,
      windSpeed: 10,
    );
  }

  @override
  Future<List<FridayNewsItem>> news({
    String category = 'top',
    int limit = 5,
  }) async {
    return <FridayNewsItem>[
      const FridayNewsItem(
        title: '第一条新闻标题',
        link: 'https://example.com/1',
        source: '测试新闻',
        published: '',
        summary: '第一条新闻摘要',
      ),
      const FridayNewsItem(
        title: '第二条新闻标题',
        link: 'https://example.com/2',
        source: '测试新闻',
        published: '',
        summary: '第二条新闻摘要',
      ),
    ];
  }

  @override
  Future<String?> synthesizeSpeech({
    required String text,
    required FridayVoiceStyle style,
  }) async => null;

  @override
  void close() {}
}
