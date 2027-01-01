import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../models/task.dart';
import '../friday/friday_assistant_controller.dart';
import '../friday/friday_scope.dart';
import '../friday/friday_settings_card.dart';
import '../services/settings_service.dart';
import '../services/sound_effect_service.dart';
import '../services/vision_api.dart';
import '../theme/app_themes.dart';
import '../view_models/task_view_model.dart';
import '../widgets/top_toast.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.viewModel,
    this.offlineModelAvailable,
  });

  final TaskViewModel viewModel;
  final Future<bool> Function()? offlineModelAvailable;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final SettingsService _visionSettings = SettingsService();
  final TextEditingController _apiUrlController = TextEditingController();
  final TextEditingController _apiKeyController = TextEditingController();
  final TextEditingController _apiModelController = TextEditingController();
  SharedOcrConfig? _sharedOcrConfig;
  bool _useSharedOcr = true;
  bool _modelAvailable = true;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    bool available = true;
    try {
      available = widget.offlineModelAvailable == null
          ? true
          : await widget.offlineModelAvailable!();
    } catch (_) {
      available = false;
    }
    if (kIsWeb) {
      try {
        _sharedOcrConfig = await SharedOcrConfig.load();
        _useSharedOcr = await SharedOcrPreference.isEnabled(
          _sharedOcrConfig?.useSharedOcr ?? true,
        );
        final VisionApiConfig config = await _visionSettings.loadConfig();
        _apiUrlController.text = config.endpoint;
        _apiKeyController.text = config.apiKey;
        _apiModelController.text = config.model;
      } catch (_) {
        // Storage access failure must not block the settings page.
      }
    }
    if (mounted) {
      setState(() {
        _modelAvailable = available;
        _loading = false;
      });
    }
  }

  @override
  void dispose() {
    _apiUrlController.dispose();
    _apiKeyController.dispose();
    _apiModelController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppThemeSpec spec = AppThemeScope.of(context);
    final ThemeController? controller = AppThemeScope.controllerOf(context);
    final FridayAssistantController? fridayController = FridayScope.maybeOf(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('设置与诊断')),
      body: ThemeBackdrop(
        spec: spec,
        scene: ThemeScene.world,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
                children: <Widget>[
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          const Text(
                            '外观与深色模式',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '只保留 Apple 原生风，可跟随系统或手动切换',
                            style: TextStyle(
                              fontSize: 12,
                              color: spec.muted,
                            ),
                          ),
                          const SizedBox(height: 10),
                          SegmentedButton<AppAppearanceMode>(
                            key: const Key('appearance-mode-control'),
                            showSelectedIcon: false,
                            segments: const <ButtonSegment<AppAppearanceMode>>[
                              ButtonSegment<AppAppearanceMode>(
                                value: AppAppearanceMode.system,
                                icon: Icon(Icons.brightness_auto_outlined),
                                label: Text('跟随系统'),
                              ),
                              ButtonSegment<AppAppearanceMode>(
                                value: AppAppearanceMode.light,
                                icon: Icon(Icons.light_mode_outlined),
                                label: Text('浅色'),
                              ),
                              ButtonSegment<AppAppearanceMode>(
                                value: AppAppearanceMode.dark,
                                icon: Icon(Icons.dark_mode_outlined),
                                label: Text('深色'),
                              ),
                            ],
                            selected: <AppAppearanceMode>{
                              controller?.appearanceMode ?? AppAppearanceMode.system,
                            },
                            onSelectionChanged: (Set<AppAppearanceMode> selected) {
                              if (selected.isNotEmpty) {
                                _setAppearance(selected.first);
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (fridayController != null) ...<Widget>[
                    FridaySettingsCard(controller: fridayController),
                    const SizedBox(height: 10),
                  ],
                  if (kIsWeb) ...<Widget>[
                    Card(
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                const Text(
                                  'Web 视觉 OCR 接口',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '团队共享识别为默认方式，不需要填写个人 API Key。'
                                  '接口失败、离线或超时 30 秒时，照片仍保存在本地并标记待识别。',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: spec.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          SwitchListTile(
                            key: const Key('vision-use-shared'),
                            value: _useSharedOcr,
                            onChanged: _setSharedOcr,
                            title: const Text(
                              '团队共享识别（默认）',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                            subtitle: Text(
                              _sharedOcrConfig?.isUsable == true
                                  ? '${_sharedOcrConfig!.ocrProxyUrl}\n模型：${_sharedOcrConfig!.ocrModel}'
                                  : '未读取到 config.json，请检查部署产物',
                              style: const TextStyle(fontSize: 12),
                            ),
                            secondary: const Icon(Icons.groups_outlined),
                          ),
                          const Divider(height: 1),
                          ExpansionTile(
                            key: const Key('vision-manual-backup'),
                            initiallyExpanded: false,
                            leading: const Icon(Icons.tune_outlined),
                            title: const Text('手动 OCR 配置（备用）'),
                            subtitle: const Text('仅关闭团队共享识别时使用'),
                            childrenPadding: const EdgeInsets.fromLTRB(
                              12,
                              2,
                              12,
                              12,
                            ),
                            children: <Widget>[
                              TextField(
                                key: const Key('vision-base-url'),
                                controller: _apiUrlController,
                                keyboardType: TextInputType.url,
                                decoration: const InputDecoration(
                                  labelText: 'Base URL',
                                  hintText: 'https://example.com/v1',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              const SizedBox(height: 8),
                              TextField(
                                key: const Key('vision-api-key'),
                                controller: _apiKeyController,
                                obscureText: true,
                                decoration: const InputDecoration(
                                  labelText: 'API Key',
                                  helperText: '仅保存在当前浏览器；共享设备请勿保存',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              const SizedBox(height: 8),
                              TextField(
                                key: const Key('vision-model'),
                                controller: _apiModelController,
                                decoration: const InputDecoration(
                                  labelText: 'Model',
                                  hintText: '例如 gpt-4.1-mini / 视觉模型名',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              const SizedBox(height: 10),
                              FilledButton.icon(
                                key: const Key('save-vision-settings'),
                                onPressed: _saveVisionSettings,
                                icon: const Icon(Icons.save_outlined),
                                label: const Text('保存手动 OCR 配置'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  Card(
                    child: ListTile(
                      key: const Key('producer-credit'),
                      leading: const Icon(Icons.badge_outlined),
                      title: const Text(
                        '制作人：区域二大队四中队',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: <Widget>[
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.memory),
                            title: const Text(
                              kIsWeb ? 'Web 端视觉 OCR' : '内置 PP-OCRv5 Mobile',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                            subtitle: Text(
                              kIsWeb
                                  ? _useSharedOcr
                                        ? '照片离线保存；默认通过团队共享视觉模型识别'
                                        : '照片离线保存；当前使用手动备用接口'
                                  : '完全离线，无需 API Key',
                            ),
                            trailing: Chip(
                              label: Text(
                                kIsWeb
                                    ? _useSharedOcr
                                          ? '团队共享'
                                          : '手动备用'
                                    : _modelAvailable
                                    ? '已就绪'
                                    : '资源缺失',
                              ),
                              backgroundColor: _modelAvailable
                                  ? const Color(0xFFE8F5E9)
                                  : const Color(0xFFFFEBEE),
                            ),
                          ),
                          const Divider(),
                          SwitchListTile(
                            key: const Key('arrival-reminder-switch'),
                            contentPadding: EdgeInsets.zero,
                            title: const Text('到岗后 2 分钟提醒'),
                            subtitle: const Text('默认关闭，仅保存在本机'),
                            value: widget.viewModel.arrivalReminderEnabled,
                            onChanged: widget.viewModel.setReminderEnabled,
                          ),
                          const Divider(),
                          SwitchListTile(
                            key: const Key('sound-enabled-switch'),
                            contentPadding: EdgeInsets.zero,
                            title: const Text('操作音效'),
                            subtitle: const Text('低调通用音效，随系统外观保持一致'),
                            value: SoundEffectService.instance.enabled,
                            onChanged: _setSound,
                          ),
                          SwitchListTile(
                            key: const Key('haptics-enabled-switch'),
                            contentPadding: EdgeInsets.zero,
                            title: const Text('轻震动反馈'),
                            subtitle: const Text('与可用的操作音效同步'),
                            value: SoundEffectService.instance.hapticsEnabled,
                            onChanged: _setHaptics,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              const Expanded(
                                child: Text(
                                  '诊断日志',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              TextButton.icon(
                                onPressed: _copyLogs,
                                icon: const Icon(Icons.copy, size: 18),
                                label: const Text('复制'),
                              ),
                              TextButton.icon(
                                onPressed: _shareLogs,
                                icon: const Icon(Icons.ios_share, size: 18),
                                label: const Text('导出'),
                              ),
                            ],
                          ),
                          const Text(
                            '只记录识别、保存、导出失败原因，不包含身份证号、聊天内容或照片。',
                            style: TextStyle(
                              fontSize: 12,
                              color: Color(0xFF607D8B),
                            ),
                          ),
                          const SizedBox(height: 8),
                          if (widget.viewModel.diagnosticLogs.isEmpty)
                            const Text('暂无诊断记录')
                          else
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxHeight: 360),
                              child: ListView.separated(
                                shrinkWrap: true,
                                itemCount: widget.viewModel.diagnosticLogs.length,
                                separatorBuilder: (BuildContext context, int index) =>
                                    const Divider(height: 1),
                                itemBuilder: (BuildContext context, int index) {
                                  final DiagnosticLog log = widget.viewModel.diagnosticLogs[index];
                                  return ListTile(
                                    dense: true,
                                    title: Text(log.category),
                                    subtitle: Text(log.message),
                                  );
                                },
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Future<void> _copyLogs() async {
    await Clipboard.setData(
      ClipboardData(text: widget.viewModel.diagnosticLogText()),
    );
    if (mounted) {
      TopToast.show(context, '诊断日志已复制');
    }
  }

  Future<void> _shareLogs() async {
    await SharePlus.instance.share(
      ShareParams(
        text: widget.viewModel.diagnosticLogText(),
        subject: '现场安检台账诊断日志',
      ),
    );
  }

  Future<void> _setAppearance(AppAppearanceMode mode) async {
    final ThemeController? controller = AppThemeScope.controllerOf(context);
    if (controller == null) {
      return;
    }
    await controller.setAppearanceMode(mode);
    await SoundEffectService.instance.play(UiSoundEffect.themeSwitch);
  }

  Future<void> _setSound(bool value) async {
    final ThemeController? controller = AppThemeScope.controllerOf(context);
    await controller?.setSoundEnabled(value);
    await SoundEffectService.instance.setEnabled(value);
    if (value) {
      SoundEffectService.instance.playUnawaited(UiSoundEffect.copySentence);
    }
  }

  Future<void> _setHaptics(bool value) async {
    final ThemeController? controller = AppThemeScope.controllerOf(context);
    await controller?.setHapticsEnabled(value);
    await SoundEffectService.instance.setHapticsEnabled(value);
  }

  Future<void> _setSharedOcr(bool value) async {
    await SharedOcrPreference.setEnabled(value);
    if (!mounted) {
      return;
    }
    setState(() => _useSharedOcr = value);
    TopToast.show(
      context,
      value ? '已启用团队共享识别' : '已切换到手动备用配置',
    );
  }

  Future<void> _saveVisionSettings() async {
    final VisionApiConfig config = VisionApiConfig(
      endpoint: _apiUrlController.text.trim(),
      apiKey: _apiKeyController.text.trim(),
      model: _apiModelController.text.trim(),
    );
    if (!config.isConfigured) {
      TopToast.show(
        context,
        '请完整填写 Base URL、API Key 和 Model',
        error: true,
      );
      return;
    }
    try {
      await _visionSettings.saveConfig(config);
      if (mounted) {
        TopToast.show(context, 'OCR 接口配置已保存');
      }
    } catch (error) {
      if (mounted) {
        TopToast.show(context, '配置保存失败：$error', error: true);
      }
    }
  }
}
