import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../theme/app_themes.dart';
import '../widgets/top_toast.dart';
import 'friday_assistant_controller.dart';
import 'friday_models.dart';

class FridaySettingsCard extends StatefulWidget {
  const FridaySettingsCard({super.key, required this.controller});

  final FridayAssistantController controller;

  @override
  State<FridaySettingsCard> createState() => _FridaySettingsCardState();
}

class _FridaySettingsCardState extends State<FridaySettingsCard> {
  late final TextEditingController _wakeWord;
  late final TextEditingController _bossName;
  late final TextEditingController _city;
  Timer? _levelTimer;

  FridayAssistantController get _controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _wakeWord = TextEditingController(text: _controller.settings.wakeWord);
    _bossName = TextEditingController(text: _controller.settings.bossName);
    _city = TextEditingController(text: _controller.settings.weatherCity);
  }

  @override
  void dispose() {
    _levelTimer?.cancel();
    _wakeWord.dispose();
    _bossName.dispose();
    _city.dispose();
    super.dispose();
  }

  Future<void> _saveIdentity() async {
    final String wake = _wakeWord.text.trim();
    final String boss = _bossName.text.trim();
    final String city = _city.text.trim();
    if (wake.isEmpty || boss.isEmpty || city.isEmpty) {
      TopToast.show(context, '唤醒词、称呼和天气城市不能为空', error: true);
      return;
    }
    await _controller.updateSettings(
      _controller.settings.copyWith(
        wakeWord: wake,
        bossName: boss,
        weatherCity: city,
      ),
    );
    if (mounted) {
      TopToast.show(context, 'Friday 基础配置已保存');
    }
  }

  Future<void> _testVoice() async {
    final String message = await _controller.previewVoice();
    if (mounted) {
      TopToast.show(context, message);
    }
  }

  Future<void> _requestPermission(String permission, String label) async {
    await _controller.requestPermission(permission);
    if (mounted) {
      TopToast.show(context, '已请求 $label 权限');
    }
  }

  Future<void> _testWatch() async {
    final Map<String, bool> status = await _controller.watchStatus();
    if (!mounted) return;
    if (status['supported'] != true) {
      TopToast.show(context, '当前设备或预览环境不支持 WatchConnectivity');
      return;
    }
    final String activated = status['activated'] == true ? '协议已激活' : '协议未激活';
    final String reachable = status['reachable'] == true ? 'Watch 可达' : '未发现可达手表端';
    TopToast.show(context, '$activated，$reachable');
  }

  void _simulateLevel() {
    unawaited(_controller.setInputLevelForPreview(0.84));
    _levelTimer?.cancel();
    _levelTimer = Timer(const Duration(milliseconds: 850), () {
      unawaited(_controller.setInputLevelForPreview(0.16));
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppThemeSpec spec = AppThemeScope.of(context);
    return ListenableBuilder(
      listenable: _controller,
      builder: (BuildContext context, Widget? _) {
        final FridaySettings settings = _controller.settings;
        return Card(
          key: const Key('friday-settings-card'),
          clipBehavior: Clip.antiAlias,
          child: ExpansionTile(
            initiallyExpanded: false,
            leading: const Icon(Icons.auto_awesome_rounded),
            title: const Text(
              'Friday 语音助手',
              style: TextStyle(fontWeight: FontWeight.w900),
            ),
            subtitle: Text(
              '${_controller.stateLabel} · 唤醒词 ${settings.wakeWord} · '
              '${settings.ttsEnabled ? '声音开启' : '声音关闭'}',
              style: const TextStyle(fontSize: 12),
            ),
            childrenPadding: const EdgeInsets.fromLTRB(12, 2, 12, 14),
            children: <Widget>[
              TextField(
                key: const Key('friday-wake-word'),
                controller: _wakeWord,
                decoration: const InputDecoration(
                  labelText: '唤醒词',
                  helperText: '默认 Friday，可修改',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('friday-boss-name'),
                controller: _bossName,
                decoration: const InputDecoration(
                  labelText: '称呼',
                  helperText: '默认 Boss',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('friday-weather-city'),
                controller: _city,
                decoration: const InputDecoration(
                  labelText: '天气城市',
                  helperText: '定位不可用时使用该城市',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                key: const Key('friday-save-identity'),
                onPressed: _saveIdentity,
                icon: const Icon(Icons.save_outlined),
                label: const Text('保存名称与城市'),
              ),
              const Divider(height: 24),
              SwitchListTile(
                key: const Key('friday-tts-switch'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Friday 声音播报'),
                subtitle: const Text('关闭后仍显示文字和日志'),
                value: settings.ttsEnabled,
                onChanged: (bool value) => _controller.updateSettings(
                  settings.copyWith(ttsEnabled: value),
                ),
              ),
              SwitchListTile(
                key: const Key('friday-neural-voice-switch'),
                contentPadding: EdgeInsets.zero,
                title: const Text('云端神经男声'),
                subtitle: const Text(
                  '优先使用更接近电影管家的高质量男声；失败自动退回本地声音',
                ),
                value: settings.neuralVoiceEnabled,
                onChanged: (bool value) => _controller.updateSettings(
                  settings.copyWith(neuralVoiceEnabled: value),
                ),
              ),
              SwitchListTile(
                key: const Key('friday-listening-settings-switch'),
                contentPadding: EdgeInsets.zero,
                title: const Text('值班监听'),
                subtitle: Text(
                  FridayListeningHint.of(
                    enabled: settings.listeningEnabled,
                  ),
                ),
                value: settings.listeningEnabled,
                onChanged: _controller.setListeningEnabled,
              ),
              SwitchListTile(
                key: const Key('friday-auto-bluetooth-switch'),
                contentPadding: EdgeInsets.zero,
                title: const Text('连接指定蓝牙耳机自动监听'),
                subtitle: const Text('断开后自动停止；手动开关仍然优先'),
                value: settings.autoListeningWithBluetooth,
                onChanged: (bool value) => _controller.updateSettings(
                  settings.copyWith(autoListeningWithBluetooth: value),
                ),
              ),
              const SizedBox(height: 6),
              DropdownButtonFormField<FridayVoiceStyle>(
                key: const Key('friday-voice-style'),
                initialValue: settings.voiceStyle,
                decoration: const InputDecoration(
                  labelText: '声音气质',
                  border: OutlineInputBorder(),
                ),
                items: FridayVoiceStyle.values
                    .map(
                      (FridayVoiceStyle value) => DropdownMenuItem<FridayVoiceStyle>(
                        value: value,
                        child: Text(FridayLabels.voiceStyle(value)),
                      ),
                    )
                    .toList(growable: false),
                onChanged: (FridayVoiceStyle? value) {
                  if (value != null) {
                    _controller.updateSettings(
                      settings.copyWith(voiceStyle: value),
                    );
                  }
                },
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<FridayInputSource>(
                key: const Key('friday-input-source'),
                initialValue: settings.inputSource,
                decoration: const InputDecoration(
                  labelText: '收音源',
                  border: OutlineInputBorder(),
                ),
                items: FridayInputSource.values
                    .map(
                      (FridayInputSource value) => DropdownMenuItem<FridayInputSource>(
                        value: value,
                        child: Text(FridayLabels.inputSource(value)),
                      ),
                    )
                    .toList(growable: false),
                onChanged: (FridayInputSource? value) {
                  if (value != null) {
                    _controller.updateSettings(
                      settings.copyWith(inputSource: value),
                    );
                  }
                },
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<FridayOutputSource>(
                key: const Key('friday-output-source'),
                initialValue: settings.outputSource,
                decoration: const InputDecoration(
                  labelText: '输出源',
                  border: OutlineInputBorder(),
                ),
                items: FridayOutputSource.values
                    .map(
                      (FridayOutputSource value) => DropdownMenuItem<FridayOutputSource>(
                        value: value,
                        child: Text(FridayLabels.outputSource(value)),
                      ),
                    )
                    .toList(growable: false),
                onChanged: (FridayOutputSource? value) {
                  if (value != null) {
                    _controller.updateSettings(
                      settings.copyWith(outputSource: value),
                    );
                  }
                },
              ),
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  const Text(
                    '收音灵敏度',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const Spacer(),
                  Text('${(settings.sensitivity * 100).round()}%'),
                ],
              ),
              Slider(
                key: const Key('friday-sensitivity'),
                value: settings.sensitivity,
                min: 0.15,
                max: 0.95,
                divisions: 16,
                label: '${(settings.sensitivity * 100).round()}%',
                onChanged: (double value) => _controller.updateSettings(
                  settings.copyWith(sensitivity: value),
                ),
              ),
              Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('friday-test-voice'),
                      onPressed: _testVoice,
                      icon: const Icon(Icons.graphic_eq_rounded),
                      label: const Text('试听声音'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('friday-test-level'),
                      onPressed: _simulateLevel,
                      icon: const Icon(Icons.mic_external_on_outlined),
                      label: const Text('测试电平'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  Expanded(
                    child: FilledButton.tonal(
                      onPressed: () async {
                        final String result = await _controller.previewVoice();
                        if (context.mounted) {
                          TopToast.show(context, result);
                        }
                      },
                      child: Text(
                        '当前电平 ${(_controller.inputLevel * 100).round()}%',
                      ),
                    ),
                  ),
                ],
              ),
              const Divider(height: 24),
              SwitchListTile(
                key: const Key('friday-daily-briefing-switch'),
                contentPadding: EdgeInsets.zero,
                title: const Text('每日主动播报'),
                subtitle: const Text('天气 + 穿衣建议 + 今日日程'),
                value: settings.dailyBriefingEnabled,
                onChanged: (bool value) => _controller.updateSettings(
                  settings.copyWith(dailyBriefingEnabled: value),
                ),
              ),
              Row(
                children: <Widget>[
                  const Expanded(
                    child: Text(
                      '主动播报时间',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  DropdownButton<int>(
                    value: settings.dailyBriefingHour,
                    items: List<int>.generate(24, (int index) => index)
                        .map(
                          (int hour) => DropdownMenuItem<int>(
                            value: hour,
                            child: Text(hour.toString().padLeft(2, '0')),
                          ),
                        )
                        .toList(growable: false),
                    onChanged: (int? value) {
                      if (value != null) {
                        _controller.updateSettings(
                          settings.copyWith(dailyBriefingHour: value),
                        );
                      }
                    },
                  ),
                  const Text(':'),
                  DropdownButton<int>(
                    value: (settings.dailyBriefingMinute ~/ 5) * 5,
                    items: List<int>.generate(12, (int index) => index * 5)
                        .map(
                          (int minute) => DropdownMenuItem<int>(
                            value: minute,
                            child: Text(minute.toString().padLeft(2, '0')),
                          ),
                        )
                        .toList(growable: false),
                    onChanged: (int? value) {
                      if (value != null) {
                        _controller.updateSettings(
                          settings.copyWith(dailyBriefingMinute: value),
                        );
                      }
                    },
                  ),
                ],
              ),
              SwitchListTile(
                key: const Key('friday-weekend-briefing-switch'),
                contentPadding: EdgeInsets.zero,
                title: const Text('周末主动播报'),
                value: settings.weekendBriefingEnabled,
                onChanged: (bool value) => _controller.updateSettings(
                  settings.copyWith(weekendBriefingEnabled: value),
                ),
              ),
              const Divider(height: 24),
              Text(
                '权限与降级',
                style: TextStyle(
                  color: spec.text,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '拒绝麦克风/语音识别时 Friday 只能手动操作；拒绝定位使用上方城市；'
                '拒绝日历只影响读取和写入日程，不影响台账。',
                style: TextStyle(color: spec.muted, fontSize: 12, height: 1.4),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: <Widget>[
                  _permissionButton('microphone', '麦克风'),
                  _permissionButton('speech', '语音识别'),
                  _permissionButton('calendar', '日历'),
                  _permissionButton('location', '定位'),
                  _permissionButton('notifications', '通知'),
                  OutlinedButton.icon(
                    key: const Key('friday-test-watch'),
                    onPressed: _testWatch,
                    icon: const Icon(Icons.watch_outlined, size: 18),
                    label: const Text('测试 Watch 连接'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                '当前为本地管家风合成声音，不复制电影原声或演员声纹；'
                '阿里云 ASR/TTS 密钥配置后可切换到云端音色。',
                style: TextStyle(color: spec.muted, fontSize: 11, height: 1.4),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _permissionButton(String permission, String label) {
    return OutlinedButton(
      onPressed: () => _requestPermission(permission, label),
      child: Text(label),
    );
  }
}

class FridayLabels {
  const FridayLabels._();

  static String voiceStyle(FridayVoiceStyle value) {
    return switch (value) {
      FridayVoiceStyle.britishButler => '英式管家 · 沉稳（默认）',
      FridayVoiceStyle.calmOperations => '现场指挥 · 克制',
      FridayVoiceStyle.concise => '简洁 · 快速',
      FridayVoiceStyle.clearHeroine => '清亮动漫女主 · 活力',
      FridayVoiceStyle.gentleHeroine => '温柔动漫女主 · 自然',
    };
  }

  static String inputSource(FridayInputSource value) {
    return switch (value) {
      FridayInputSource.automatic => '自动选择',
      FridayInputSource.builtInMicrophone => '内置麦克风',
      FridayInputSource.bluetoothHeadsetMicrophone => '蓝牙耳机麦克风',
      FridayInputSource.externalBluetoothAdapter => '外接蓝牙适配器',
    };
  }

  static String outputSource(FridayOutputSource value) {
    return switch (value) {
      FridayOutputSource.automatic => '自动选择',
      FridayOutputSource.bluetoothHeadset => '蓝牙耳机',
      FridayOutputSource.phoneSpeaker => '手机外放',
    };
  }
}

class FridayListeningHint {
  const FridayListeningHint._();

  static String of({required bool enabled}) {
    return enabled ? '监听中；关闭后立即停止' : '开启后后台监听，系统强杀后需重新开启';
  }
}
