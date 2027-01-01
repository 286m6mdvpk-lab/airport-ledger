// ignore_for_file: prefer_initializing_formals

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'friday_cloud_service.dart';
import 'friday_gate_parser.dart';
import 'friday_models.dart';
import 'friday_platform_service.dart';
import 'friday_settings_store.dart';
import 'friday_task_gateway.dart';

class FridayAssistantController extends ChangeNotifier {
  FridayAssistantController({
    required FridayTaskGateway tasks,
    required FridayPlatformService platform,
    FridayCloudService? cloud,
    FridaySettingsStore settingsStore = const FridaySettingsStore(),
    DateTime Function()? clock,
    this.autoTimers = true,
  }) : _tasks = tasks,
       _platform = platform,
       _cloud = cloud ?? FridayCloudService(),
       _settingsStore = settingsStore,
       _clock = clock ?? DateTime.now;

  final FridayTaskGateway _tasks;
  final FridayPlatformService _platform;
  final FridayCloudService _cloud;
  final FridaySettingsStore _settingsStore;
  final DateTime Function() _clock;
  final bool autoTimers;

  FridaySettings _settings = const FridaySettings();
  List<FridayLogEntry> _logs = const <FridayLogEntry>[];
  FridayAssistantState _state = FridayAssistantState.standby;
  FridayPendingAction? _pending;
  String? _lastUserText;
  String? _lastAssistantText;
  double _inputLevel = 0;
  bool _initialized = false;
  bool _working = false;
  bool _temporaryMuted = false;
  StreamSubscription<FridayPlatformEvent>? _platformSubscription;
  Timer? _pendingTimer;
  Timer? _conversationTimer;
  Timer? _dailyTimer;
  DateTime? _conversationUntil;
  final Map<String, DateTime> _lastRadioTrigger = <String, DateTime>{};
  List<FridayNewsItem> _lastNews = const <FridayNewsItem>[];

  FridaySettings get settings => _settings;
  List<FridayLogEntry> get logs => List<FridayLogEntry>.unmodifiable(_logs);
  FridayAssistantState get state => _state;
  FridayPendingAction? get pending => _pending;
  String? get lastUserText => _lastUserText;
  String? get lastAssistantText => _lastAssistantText;
  double get inputLevel => _inputLevel;
  bool get initialized => _initialized;
  bool get working => _working;

  String get stateLabel {
    return switch (_state) {
      FridayAssistantState.standby => 'Friday 待命',
      FridayAssistantState.monitoring => 'Friday 监听中',
      FridayAssistantState.recognizing => 'Friday 识别中',
      FridayAssistantState.conversing => 'Friday 对话中',
      FridayAssistantState.speaking => 'Friday 播报中',
    };
  }

  Future<void> initialize() async {
    if (_initialized) return;
    _settings = await _settingsStore.loadSettings();
    _logs = await _settingsStore.loadLogs();
    _platformSubscription = _platform.events.listen(_onPlatformEvent);
    _initialized = true;
    if (_settings.listeningEnabled) {
      await _startMonitoring();
    }
    _scheduleDailyBriefing();
    notifyListeners();
  }

  void _onPlatformEvent(FridayPlatformEvent event) {
    if (event.type == 'level') {
      _inputLevel = (event.level ?? 0).clamp(0, 1);
      notifyListeners();
      return;
    }
    if (event.type == 'speech_start') {
      _state = FridayAssistantState.speaking;
      notifyListeners();
      return;
    }
    if (event.type == 'speech_end') {
      _state = _settings.listeningEnabled
          ? FridayAssistantState.monitoring
          : FridayAssistantState.standby;
      notifyListeners();
      return;
    }
    if (event.type == 'transcript' || event.type == 'manual_transcript') {
      final String text = event.text?.trim() ?? '';
      if (text.isNotEmpty) {
        unawaited(
          processTranscript(
            text,
            passive: event.type == 'transcript',
            manualActive: event.type == 'manual_transcript',
          ),
        );
      }
      return;
    }
    if (event.type == 'notice' && event.message != null) {
      unawaited(_addLog(FridayLogKind.system, event.message!));
    }
    if (event.type == 'watch_message') {
      final String text = event.text?.trim() ?? '';
      if (text == 'confirm' || text == 'confirm_arrival') {
        unawaited(processTranscript('是', manualActive: true));
      } else if (text == 'cancel') {
        unawaited(processTranscript('不', manualActive: true));
      } else if (text.startsWith('speak:')) {
        unawaited(_speak(text.substring('speak:'.length)));
      }
    }
    if (event.type == 'state' && event.message == 'preview_monitoring') {
      _state = FridayAssistantState.monitoring;
      notifyListeners();
    }
  }

  Future<void> processTranscript(
    String transcript, {
    bool passive = false,
    bool manualActive = false,
    DateTime? at,
  }) async {
    final String text = transcript.trim();
    if (text.isEmpty || _working) return;
    final DateTime now = at ?? _clock();
    await _addLog(FridayLogKind.user, text);
    _lastUserText = text;
    _state = FridayAssistantState.recognizing;
    notifyListeners();
    _working = true;
    try {
      if (_pending != null) {
        await _handleConfirmation(text, now);
        return;
      }
      final String wake = _settings.wakeWord.toLowerCase();
      final String lower = text.toLowerCase();
      final int wakeIndex = wake.isEmpty ? -1 : lower.indexOf(wake);
      if (wakeIndex >= 0) {
        final String remainder = text
            .substring(wakeIndex + _settings.wakeWord.length)
            .replaceFirst(RegExp(r'^[\s,，。.!！:：]+'), '')
            .trim();
        _state = FridayAssistantState.conversing;
        if (remainder.isEmpty) {
          _beginConversationWindow(now);
          await _speak('在，${_settings.bossName}');
        } else {
          _beginConversationWindow(now);
          await _handleActiveCommand(remainder, now);
        }
        return;
      }
      if (manualActive || (_conversationUntil != null && now.isBefore(_conversationUntil!))) {
        _beginConversationWindow(now);
        await _handleActiveCommand(text, now);
        return;
      }
      if (passive || text.contains('撤岗') || text.contains('到岗')) {
        await _handlePassiveRadio(text, now);
        return;
      }
      await _addLog(FridayLogKind.system, '未检测到唤醒词，未执行操作');
      _restoreIdleState();
    } finally {
      _working = false;
      notifyListeners();
    }
  }

  Future<void> handlePendingTimeout() async {
    final FridayPendingAction? pending = _pending;
    if (pending == null) return;
    _pendingTimer?.cancel();
    if (pending.attempt < 2) {
      _pending = pending.retry();
      await _speak(_confirmationQuestion(_pending!));
      _armPendingTimer();
      return;
    }
    _pending = null;
    await _speak('已取消，不记录');
    _restoreIdleState();
  }

  Future<void> _handleConfirmation(String text, DateTime now) async {
    final FridayPendingAction pending = _pending!;
    _pendingTimer?.cancel();
    final String normalized = text.toLowerCase().replaceAll(RegExp(r'[\s,，。.!！?？]'), '');
    if (normalized == '取消' || normalized == '算了' || normalized == '不用了') {
      _pending = null;
      await _speak('已取消，不记录');
      _restoreIdleState();
      return;
    }
    if (pending.gate != null && RegExp(r'改成|纠正|应该是|不是|听错').hasMatch(text)) {
      final FridayGateUtterance? corrected = FridayGateParser.findGate(text);
      if (corrected != null && corrected.number != pending.gate!.number) {
        _pending = FridayPendingAction(
          type: pending.type,
          askedAt: now,
          gate: corrected,
          capturedAt: pending.capturedAt,
          attempt: pending.attempt,
          suffixUncertain: corrected.suffixUncertain,
        );
        await _speak('已改为 ${corrected.gate}，${_confirmationQuestion(_pending!)}');
        _armPendingTimer();
        return;
      }
    }
    if (<String>['是', '是的', 'yes', 'y', '确认', '对'].contains(normalized)) {
      _pending = null;
      _conversationUntil = null;
      _state = FridayAssistantState.recognizing;
      notifyListeners();
      await _executePending(pending, now);
      return;
    }
    if (pending.attempt < 2) {
      _pending = pending.retry();
      await _speak(_confirmationQuestion(_pending!));
      _armPendingTimer();
      return;
    }
    _pending = null;
    await _speak('已取消，不记录');
    _restoreIdleState();
  }

  Future<void> _executePending(
    FridayPendingAction pending,
    DateTime now,
  ) async {
    try {
      switch (pending.type) {
        case FridayPendingActionType.notification:
          final FridayGateUtterance gate = pending.gate!;
          await _tasks.recordNotification(
            gateNumber: gate.number,
            suffix: gate.suffix,
            capturedAt: pending.capturedAt ?? now,
          );
          await _addLog(
            FridayLogKind.operation,
            '创建 ${gate.gate} 溢出行李安检任务，通知时间 '
            '${_formatHHmm(pending.capturedAt ?? now)}',
          );
          await _speak(
            '已记录 ${gate.gate} 通知时间，${_settings.bossName}。'
            '${pending.suffixUncertain ? '未确认字母后缀，当前按无后缀记录，可手动修改。' : ''}',
          );
        case FridayPendingActionType.arrival:
          final FridayGateUtterance gate = pending.gate!;
          final FridayArrivalResult result = await _tasks.recordArrival(
            gateNumber: gate.number,
            capturedAt: pending.capturedAt ?? now,
          );
          await _addLog(FridayLogKind.operation, result.message);
          await _speak(
            result.createdWithoutNotification ? '到岗已记录，但没有找到之前的通知时间，请手动补一下通知时间。' : '到岗已记录，短句已复制。',
          );
        case FridayPendingActionType.withdrawal:
          final FridayGateUtterance gate = pending.gate!;
          await _tasks.recordWithdrawal(
            gateNumber: gate.number,
            capturedAt: pending.capturedAt ?? now,
          );
          await _addLog(
            FridayLogKind.operation,
            '${gate.gate} 已撤岗，检查完毕按撤岗前两分钟计算',
          );
          await _speak('${gate.gate}撤岗已记录，检查完毕已按撤岗前两分钟计算。');
        case FridayPendingActionType.ledger:
          final String ledger = await _tasks.generateLedger();
          await _addLog(FridayLogKind.operation, '台账已生成：$ledger');
          await _speak('台账已生成并复制到剪贴板。');
        case FridayPendingActionType.calendarEvent:
          final bool created = await _platform.createCalendarEvent(
            title: pending.calendarTitle!,
            start: pending.calendarStart!,
            end: pending.calendarEnd!,
          );
          await _addLog(
            FridayLogKind.operation,
            '${created ? '已创建' : '未能创建'}日程：${pending.calendarTitle}',
          );
          await _speak(
            created ? '日程已写入日历，${_settings.bossName}。' : '我没有日历写入权限，请在设置中允许后重试。',
          );
      }
    } catch (error) {
      await _addLog(FridayLogKind.system, '操作未完成：$error');
      await _speak('操作未完成，${_cleanError(error)}。');
    }
    _restoreIdleState();
  }

  Future<void> _handlePassiveRadio(String text, DateTime now) async {
    final FridayRadioEvent? event = FridayGateParser.detectRadioEvent(
      text,
      now: now,
    );
    if (event == null) {
      await _addLog(FridayLogKind.system, '未匹配到有效对讲机规则');
      _restoreIdleState();
      return;
    }
    if (event.type == FridayPendingActionType.arrival &&
        FridayGateParser.hasStrongArrivalContext(text)) {
      final FridayArrivalResult result = await _tasks.recordArrival(
        gateNumber: event.gate.number,
        capturedAt: event.capturedAt,
      );
      await _addLog(FridayLogKind.operation, result.message);
      await _speak(
        result.createdWithoutNotification ? '没找到之前的通知时间，已先记录到岗，请手动补一下通知时间。' : '到岗已记录，短句已复制。',
      );
      _restoreIdleState();
      return;
    }

    final String duplicateKey =
        '${event.type.name}:${event.gate.number}:${event.gate.suffix ?? ''}';
    final DateTime? previous = _lastRadioTrigger[duplicateKey];
    if (event.type == FridayPendingActionType.notification &&
        previous != null &&
        now.difference(previous) < const Duration(minutes: 2)) {
      await _addLog(FridayLogKind.system, '两分钟内重复关键词，已忽略防重复');
      _restoreIdleState();
      return;
    }
    _lastRadioTrigger[duplicateKey] = now;
    _pending = FridayPendingAction(
      type: event.type,
      askedAt: now,
      gate: event.gate,
      capturedAt: event.capturedAt,
      suffixUncertain: event.suffixUncertain,
    );
    await _speak(_confirmationQuestion(_pending!));
    _armPendingTimer();
  }

  String _confirmationQuestion(FridayPendingAction pending) {
    switch (pending.type) {
      case FridayPendingActionType.notification:
        return '检测到 ${pending.gate!.gate} 溢出行李，是否记录通知时间？';
      case FridayPendingActionType.arrival:
        return '检测到 ${pending.gate!.gate} 到岗，是否记录到岗时间？';
      case FridayPendingActionType.withdrawal:
        return '确认 ${pending.gate!.gate} 撤岗吗？';
      case FridayPendingActionType.ledger:
        return '确认生成并复制当前台账吗？';
      case FridayPendingActionType.calendarEvent:
        final DateTime start = pending.calendarStart!;
        return '${_settings.bossName}，将创建 ${start.month}月${start.day}日 '
            '${_formatHHmm(start)} 的日程“${pending.calendarTitle}”，确认吗？';
    }
  }

  void _armPendingTimer() {
    _pendingTimer?.cancel();
    if (!autoTimers) return;
    _pendingTimer = Timer(const Duration(seconds: 10), () {
      unawaited(handlePendingTimeout());
    });
  }

  Future<void> _handleActiveCommand(String command, DateTime now) async {
    final String text = command.trim();
    final String lower = text.toLowerCase();
    if (RegExp(r'恢复声音|取消静音').hasMatch(text)) {
      _temporaryMuted = false;
      await _speak('声音已恢复，${_settings.bossName}。');
      _restoreIdleState();
      return;
    }
    if (RegExp(r'安静|静音|别说话|先别说').hasMatch(text)) {
      _temporaryMuted = true;
      await _addLog(
        FridayLogKind.operation,
        '已临时静音；说“恢复声音”可重新开启播报',
      );
      _restoreIdleState();
      notifyListeners();
      return;
    }
    if (RegExp(r'重复|再说一遍|没听清').hasMatch(text)) {
      final String? previous = _lastAssistantText;
      await _speak(
        previous == null ? '目前还没有上一句播报。' : '上一句是：$previous',
      );
      _restoreIdleState();
      return;
    }
    final RegExpMatch? newsIndexMatch = RegExp(
      r'第\s*([一二三四五1-5])\s*条',
    ).firstMatch(text);
    if (newsIndexMatch != null && _lastNews.isNotEmpty) {
      final int index = _parseChineseOrArabic(newsIndexMatch.group(1) ?? '') - 1;
      if (index >= 0 && index < _lastNews.length) {
        final FridayNewsItem item = _lastNews[index];
        final String detail = item.summary.isEmpty ? item.title : '${item.title}。${item.summary}';
        await _speak('第 ${index + 1} 条，$detail');
      } else {
        await _speak('刚才只播报了 ${_lastNews.length} 条新闻。');
      }
      _restoreIdleState();
      return;
    }
    if (RegExp(r'现在几点|当前时间|几点了').hasMatch(text)) {
      final DateTime current = _clock();
      await _speak(
        '${_settings.bossName}，现在 ${current.hour}点'
        '${current.minute.toString().padLeft(2, '0')}分。',
      );
      _restoreIdleState();
      return;
    }
    if (RegExp(r'今天几号|今天日期|星期几|周几').hasMatch(text)) {
      const List<String> weekdays = <String>[
        '星期一',
        '星期二',
        '星期三',
        '星期四',
        '星期五',
        '星期六',
        '星期日',
      ];
      final DateTime current = _clock();
      await _speak(
        '${_settings.bossName}，今天是 ${current.month}月${current.day}日，'
        '${weekdays[current.weekday - 1]}。',
      );
      _restoreIdleState();
      return;
    }
    if (RegExp(r'打开设置|系统设置').hasMatch(text)) {
      final bool opened = await _platform.openAppSettings();
      await _speak(opened ? '已打开系统设置。' : '当前环境无法打开系统设置。');
      _restoreIdleState();
      return;
    }
    if (RegExp(r'今天.*(多少单|工作|情况|总结|汇总)|今日总结|工作情况').hasMatch(text)) {
      await _workBriefing();
      return;
    }
    if (RegExp(r'哪些.*(未撤岗|没撤岗)|还有.*没撤岗').hasMatch(text)) {
      await _awaitingWithdrawalBriefing();
      return;
    }
    if (RegExp(r'哪些.*(没发群|未发群)|还有.*没发群').hasMatch(text)) {
      await _unpostedBriefing();
      return;
    }
    if (RegExp(r'当前任务|现在这单|这单怎么样').hasMatch(text)) {
      await _speak(await _tasks.currentTaskSummary());
      _restoreIdleState();
      return;
    }
    if (RegExp(r'复制.*短句|复制到岗|再复制一次').hasMatch(text)) {
      final String message = await _tasks.copyArrivalSentence();
      await _speak('$message。');
      _restoreIdleState();
      return;
    }
    if (RegExp(r'新闻|资讯|头条').hasMatch(text)) {
      final String category;
      if (RegExp(r'科技|数码|互联网').hasMatch(text)) {
        category = 'tech';
      } else if (RegExp(r'财经|金融|经济').hasMatch(text)) {
        category = 'finance';
      } else if (RegExp(r'体育|足球|篮球').hasMatch(text)) {
        category = 'sports';
      } else if (RegExp(r'国际|世界|国外').hasMatch(text)) {
        category = 'world';
      } else if (RegExp(r'国内|中国新闻').hasMatch(text)) {
        category = 'china';
      } else {
        category = 'top';
      }
      await _newsBriefing(category);
      return;
    }
    if (RegExp(r'天气|温度|穿什么|穿衣|带伞').hasMatch(text)) {
      await _weatherBriefing();
      return;
    }
    if (lower.contains('下一首')) {
      await _music('next', text);
      return;
    }
    if (lower.contains('上一首')) {
      await _music('previous', text);
      return;
    }
    if (lower.contains('暂停')) {
      await _music('pause', text);
      return;
    }
    if (lower.contains('继续播放') || lower.contains('播放音乐')) {
      await _music('play', text);
      return;
    }
    if (lower.contains('播放') && lower.length > 2) {
      final String query = text.replaceFirst(RegExp(r'^(播放|放一首|我想听)'), '').trim();
      await _music('play-query', query);
      return;
    }
    if (RegExp(r'今天.*(日程|安排)|有什么日程|今日日程').hasMatch(text)) {
      await _calendarBriefing();
      return;
    }
    if ((text.contains('创建') || text.contains('新增') || text.contains('添加')) &&
        text.contains('日程')) {
      final FridayPendingAction? draft = _parseCalendarDraft(text, now);
      if (draft == null) {
        await _speak('请说明时间和日程名称，例如创建今天下午三点的保障复盘日程。');
      } else {
        _pending = draft;
        await _speak(_confirmationQuestion(draft));
        _armPendingTimer();
      }
      return;
    }
    if (text.contains('拍照') || text.contains('拍签单') || text.contains('相机')) {
      await _handleCameraCommand();
      return;
    }
    if (text.contains('生成台账') || text == '台账') {
      _pending = FridayPendingAction(
        type: FridayPendingActionType.ledger,
        askedAt: now,
      );
      await _speak(_confirmationQuestion(_pending!));
      _armPendingTimer();
      return;
    }
    final FridayRadioEvent? radio = FridayGateParser.detectRadioEvent(text, now: now);
    if (radio != null) {
      await _handlePassiveRadio(text, now);
      return;
    }
    final String? suggestion = await _cloud.chat(userText: text);
    await _speak(
      suggestion ?? '我记下了，${_settings.bossName}。这类事项建议先确认时间、地点和负责人，再决定是否写入日程。',
    );
    _restoreIdleState();
  }

  Future<void> _workBriefing() async {
    final FridayWorkSummary summary = await _tasks.workSummary();
    await _speak(
      '${_settings.bossName}，今天共 ${summary.total} 单，'
      '${summary.inProgress} 单进行中，${summary.completed} 单已完成，'
      '${summary.unposted} 单已撤岗但尚未标记发群。',
    );
    _restoreIdleState();
  }

  Future<void> _newsBriefing(String category) async {
    try {
      final List<FridayNewsItem> items = await _cloud.news(
        category: category,
        limit: 5,
      );
      _lastNews = items;
      if (items.isEmpty) {
        await _speak('暂时没有获取到新闻，请稍后再试。');
      } else {
        final String labels = switch (category) {
          'tech' => '科技',
          'finance' => '财经',
          'sports' => '体育',
          'world' => '国际',
          'china' => '国内',
          _ => '今日',
        };
        final String headlines = items
            .take(4)
            .toList(growable: false)
            .asMap()
            .entries
            .map(
              (MapEntry<int, FridayNewsItem> entry) => '第${entry.key + 1}条，${entry.value.title}',
            )
            .join('；');
        await _speak(
          '${_settings.bossName}，$labels新闻：$headlines。说“第二条”可以听摘要。',
        );
      }
    } catch (_) {
      await _speak('新闻服务暂时不可用，请稍后再试。');
    }
    _restoreIdleState();
  }

  Future<void> _awaitingWithdrawalBriefing() async {
    final FridayWorkSummary summary = await _tasks.workSummary();
    if (summary.awaitingWithdrawalGates.isEmpty) {
      await _speak('今天没有未撤岗任务。');
    } else {
      final String gates = summary.awaitingWithdrawalGates.take(6).join('、');
      await _speak('今天还有 ${summary.inProgress} 单未撤岗，涉及机位：$gates。');
    }
    _restoreIdleState();
  }

  Future<void> _unpostedBriefing() async {
    final FridayWorkSummary summary = await _tasks.workSummary();
    await _speak(
      summary.unposted == 0 ? '今天没有已撤岗但未标记发群的任务。' : '今天还有 ${summary.unposted} 单已撤岗但尚未标记发群。',
    );
    _restoreIdleState();
  }

  Future<void> _handleCameraCommand() async {
    final bool foreground = await _platform.appIsForeground();
    if (!foreground) {
      await _speak('请先解锁并打开相机拍照，后台不会静默调用相机。');
      return;
    }
    if (!await _tasks.hasCameraTarget()) {
      await _speak('当前没有选中的任务，请先新建或打开任务再拍照。');
      return;
    }
    await _addLog(FridayLogKind.operation, '打开签单相机');
    await _speak('正在打开签单相机。');
    await _tasks.openCamera();
  }

  Future<void> _weatherBriefing() async {
    try {
      final Map<String, double>? location = await _platform.currentLocation();
      final FridayWeatherSummary weather = await _cloud.weather(
        _settings.weatherCity,
        latitude: location?['latitude'],
        longitude: location?['longitude'],
      );
      String advice;
      if (weather.temperature < 10) {
        advice = '建议穿厚外套并注意保暖';
      } else if (weather.temperature < 18) {
        advice = '建议穿外套或分层长袖';
      } else if (weather.temperature < 26) {
        advice = '建议薄外套或透气长袖';
      } else {
        advice = '建议透气短袖并注意补水';
      }
      if (weather.rainProbability >= 40) advice += '，记得带伞';
      if (weather.windSpeed >= 25) advice += '，现场注意防风';
      final String text =
          '${_settings.bossName}，${weather.city}现在${weather.temperature.toStringAsFixed(1)}摄氏度，'
          '体感${weather.apparentTemperature.toStringAsFixed(1)}度，${weather.description}，'
          '降雨概率${weather.rainProbability}%。$advice。';
      await _addLog(FridayLogKind.operation, '天气简报：${weather.city}');
      await _speak(text);
    } catch (error) {
      await _speak('天气服务暂时不可用，请稍后再试。');
    }
    _restoreIdleState();
  }

  Future<void> _calendarBriefing() async {
    final List<FridayCalendarEvent> events = await _platform.readTodayEvents();
    if (events.isEmpty) {
      await _speak('今天没有读取到日程，${_settings.bossName}。');
    } else {
      final String summary = events
          .take(3)
          .map(
            (FridayCalendarEvent event) => '${_formatHHmm(event.start)} ${event.title}',
          )
          .join('；');
      await _speak('今天有 ${events.length} 项日程：$summary。');
    }
    _restoreIdleState();
  }

  Future<void> _music(String command, String text) async {
    final bool okay = await _platform.musicCommand(command, query: text);
    await _addLog(
      FridayLogKind.operation,
      okay ? '音乐控制：$command' : '音乐控制未执行：$command',
    );
    await _speak(
      okay ? '已执行音乐$command指令，播报时音乐会自动压低。' : '当前系统不允许静默控制音乐，请打开音乐应用后手动确认。',
    );
    _restoreIdleState();
  }

  FridayPendingAction? _parseCalendarDraft(String text, DateTime now) {
    final RegExpMatch? match = RegExp(
      r'(?:(今天|明天|后天))?.{0,4}?(上午|下午|晚上)?\s*'
      r'(\d{1,2}|[一二两三四五六七八九十]{1,3})[:：点]\s*'
      r'(\d{1,2}|[零〇一二两三四五六七八九十]{1,3})?分?\s*'
      r'(?:创建|新增|添加)?(?:一个|一条)?(.+?)日程',
    ).firstMatch(text);
    if (match == null) return null;
    final int hour = _parseChineseOrArabic(match.group(4) ?? '');
    final int minuteValue = _parseChineseOrArabic(match.group(5) ?? '0');
    if (hour < 0 || hour > 23 || minuteValue < 0 || minuteValue > 59) {
      return null;
    }
    int dayOffset = switch (match.group(1)) {
      '明天' => 1,
      '后天' => 2,
      _ => 0,
    };
    int hour24 = hour;
    if ((match.group(3) == '下午' || match.group(3) == '晚上') && hour24 < 12) {
      hour24 += 12;
    }
    final String title = (match.group(6) ?? '')
        .replaceAll(RegExp(r'^[\s“”"‘’]+|[\s“”"‘’]+$'), '')
        .trim();
    if (title.isEmpty) return null;
    final DateTime target = DateTime(
      now.year,
      now.month,
      now.day + dayOffset,
      hour24,
      minuteValue,
    );
    return FridayPendingAction(
      type: FridayPendingActionType.calendarEvent,
      askedAt: now,
      calendarTitle: title,
      calendarStart: target,
      calendarEnd: target.add(const Duration(hours: 1)),
    );
  }

  int _parseChineseOrArabic(String value) {
    final int? direct = int.tryParse(value);
    if (direct != null) return direct;
    const Map<String, int> digits = <String, int>{
      '零': 0,
      '〇': 0,
      '一': 1,
      '二': 2,
      '两': 2,
      '三': 3,
      '四': 4,
      '五': 5,
      '六': 6,
      '七': 7,
      '八': 8,
      '九': 9,
    };
    if (value == '十') return 10;
    final int tenIndex = value.indexOf('十');
    if (tenIndex >= 0) {
      final int tens = tenIndex == 0 ? 1 : (digits[value[tenIndex - 1]] ?? 0);
      final int ones = tenIndex == value.length - 1 ? 0 : (digits[value[tenIndex + 1]] ?? 0);
      return tens * 10 + ones;
    }
    return digits[value] ?? -1;
  }

  Future<void> _speak(String text) async {
    _lastAssistantText = text;
    await _addLog(FridayLogKind.assistant, text);
    if (!_settings.ttsEnabled || _temporaryMuted) return;
    _state = FridayAssistantState.speaking;
    notifyListeners();
    bool playedNeuralAudio = false;
    if (_settings.neuralVoiceEnabled) {
      final String? audio = await _cloud.synthesizeSpeech(
        text: text,
        style: _settings.voiceStyle,
      );
      if (audio != null) {
        playedNeuralAudio = await _platform.playBase64Audio(
          audioBase64: audio,
          mimeType: 'audio/mpeg',
        );
      }
    }
    if (!playedNeuralAudio) {
      await _platform.speak(text, style: _settings.voiceStyle);
    }
    if (!autoTimers) return;
    // Native speech sends speech_end. The preview browser API also emits it;
    // this fallback prevents the UI from staying in "speaking" forever.
    Timer(const Duration(seconds: 12), () {
      if (_state == FridayAssistantState.speaking) {
        _restoreIdleState();
        notifyListeners();
      }
    });
  }

  Future<void> _addLog(FridayLogKind kind, String text) async {
    _logs = <FridayLogEntry>[
      ..._logs,
      FridayLogEntry(timestamp: _clock(), kind: kind, text: text),
    ].take(120).toList(growable: false);
    await _settingsStore.saveLogs(_logs);
    notifyListeners();
  }

  void _beginConversationWindow(DateTime now) {
    _conversationUntil = now.add(const Duration(seconds: 10));
    _conversationTimer?.cancel();
    if (!autoTimers) return;
    _conversationTimer = Timer(const Duration(seconds: 10), () {
      if (_pending == null) {
        _conversationUntil = null;
        _restoreIdleState();
        notifyListeners();
      }
    });
  }

  void _restoreIdleState() {
    _state = _settings.listeningEnabled
        ? FridayAssistantState.monitoring
        : FridayAssistantState.standby;
  }

  Future<void> setListeningEnabled(bool enabled) async {
    await updateSettings(_settings.copyWith(listeningEnabled: enabled));
    if (enabled) {
      await _startMonitoring();
    } else {
      _pendingTimer?.cancel();
      _pending = null;
      await _platform.stopMonitoring();
      _restoreIdleState();
    }
    notifyListeners();
  }

  Future<bool> _startMonitoring() async {
    final bool started = await _platform.startMonitoring(
      sensitivity: _settings.sensitivity,
      inputSource: _settings.inputSource,
      outputSource: _settings.outputSource,
    );
    _state = started ? FridayAssistantState.monitoring : FridayAssistantState.standby;
    notifyListeners();
    return started;
  }

  Future<void> updateSettings(FridaySettings value) async {
    final FridaySettings previous = _settings;
    _settings = value;
    await _settingsStore.saveSettings(_settings);
    if (_settings.listeningEnabled &&
        (previous.inputSource != _settings.inputSource ||
            previous.outputSource != _settings.outputSource ||
            previous.sensitivity != _settings.sensitivity)) {
      await _startMonitoring();
    }
    if (previous.dailyBriefingEnabled != _settings.dailyBriefingEnabled ||
        previous.dailyBriefingHour != _settings.dailyBriefingHour ||
        previous.dailyBriefingMinute != _settings.dailyBriefingMinute ||
        previous.weekendBriefingEnabled != _settings.weekendBriefingEnabled) {
      _scheduleDailyBriefing();
    }
    notifyListeners();
  }

  Future<void> setInputLevelForPreview(double value) async {
    _inputLevel = value.clamp(0, 1).toDouble();
    notifyListeners();
  }

  Future<String> previewVoice() {
    return _platform.speakPreview(
      text: '早上好，${_settings.bossName}。所有系统已就绪，Friday 随时为您服务。',
      style: _settings.voiceStyle,
    );
  }

  Future<void> requestPermission(String permission) async {
    await _platform.requestPermission(permission);
    notifyListeners();
  }

  Future<Map<String, bool>> permissionStatus() {
    return _platform.permissionStatus();
  }

  Future<Map<String, bool>> watchStatus() {
    return _platform.watchStatus();
  }

  Future<bool> startManualListening() async {
    _state = FridayAssistantState.recognizing;
    notifyListeners();
    final bool started = await _platform.startManualListening();
    if (!started) {
      _restoreIdleState();
      notifyListeners();
    }
    return started;
  }

  Future<void> clearLogs() async {
    _logs = const <FridayLogEntry>[];
    await _settingsStore.saveLogs(_logs);
    notifyListeners();
  }

  void _scheduleDailyBriefing() {
    _dailyTimer?.cancel();
    if (!autoTimers || !_settings.dailyBriefingEnabled) return;
    final DateTime now = _clock();
    DateTime next = DateTime(
      now.year,
      now.month,
      now.day,
      _settings.dailyBriefingHour,
      _settings.dailyBriefingMinute,
    );
    if (!next.isAfter(now)) next = next.add(const Duration(days: 1));
    _dailyTimer = Timer(next.difference(now), () {
      if (!_settings.weekendBriefingEnabled &&
          (next.weekday == DateTime.saturday || next.weekday == DateTime.sunday)) {
        _scheduleDailyBriefing();
        return;
      }
      if (_pending != null || _state == FridayAssistantState.conversing) {
        _dailyTimer = Timer(
          const Duration(minutes: 5),
          () => unawaited(_weatherBriefing()),
        );
      } else {
        unawaited(_weatherBriefing());
      }
      _scheduleDailyBriefing();
    });
  }

  String _formatHHmm(DateTime value) {
    return '${value.hour.toString().padLeft(2, '0')}'
        '${value.minute.toString().padLeft(2, '0')}';
  }

  String _cleanError(Object error) {
    final String value = error.toString().replaceFirst('Bad state: ', '');
    return value.length > 80 ? '${value.substring(0, 80)}…' : value;
  }

  @override
  void dispose() {
    _pendingTimer?.cancel();
    _conversationTimer?.cancel();
    _dailyTimer?.cancel();
    unawaited(_platformSubscription?.cancel());
    unawaited(_platform.dispose());
    _cloud.close();
    super.dispose();
  }
}
