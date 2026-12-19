import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../models/task.dart';
import '../services/sound_effect_service.dart';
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
    if (mounted) {
      setState(() {
        _modelAvailable = available;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppThemeSpec spec = AppThemeScope.of(context);
    final ThemeController? controller = AppThemeScope.controllerOf(context);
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
                            '应用内主题外观',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '仅改变应用内视觉，不改变桌面图标/启动页',
                            style: TextStyle(
                              fontSize: 12,
                              color: spec.muted,
                            ),
                          ),
                          const SizedBox(height: 10),
                          LayoutBuilder(
                            builder:
                                (
                                  BuildContext context,
                                  BoxConstraints constraints,
                                ) {
                                  final int columns = constraints.maxWidth >= 600
                                      ? 5
                                      : constraints.maxWidth >= 330
                                      ? 2
                                      : 1;
                                  const double spacing = 8;
                                  final double width =
                                      (constraints.maxWidth - spacing * (columns - 1)) / columns;
                                  return Wrap(
                                    spacing: spacing,
                                    runSpacing: spacing,
                                    children: AppThemeSpec.all
                                        .map((
                                          AppThemeSpec theme,
                                        ) {
                                          return SizedBox(
                                            width: width,
                                            child: _ThemeChoiceCard(
                                              theme: theme,
                                              selected: controller?.themeId == theme.id,
                                              onTap: () => _selectTheme(theme.id),
                                            ),
                                          );
                                        })
                                        .toList(growable: false),
                                  );
                                },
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
                        children: <Widget>[
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.memory),
                            title: const Text(
                              '内置 PP-OCRv5 Mobile',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                            subtitle: const Text('完全离线，无需 API Key'),
                            trailing: Chip(
                              label: Text(_modelAvailable ? '已就绪' : '资源缺失'),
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
                            subtitle: const Text('默认开启；切换主题会更换音色包'),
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

  Future<void> _selectTheme(AppThemeId id) async {
    final ThemeController? controller = AppThemeScope.controllerOf(context);
    if (controller == null) {
      return;
    }
    await controller.setTheme(id);
    await SoundEffectService.instance.loadTheme(
      AppThemeSpec.fromId(id).assetId,
    );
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
}

class _ThemeChoiceCard extends StatelessWidget {
  const _ThemeChoiceCard({
    required this.theme,
    required this.selected,
    required this.onTap,
  });

  final AppThemeSpec theme;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Color foreground = ThemeData.estimateBrightnessForColor(theme.surface) == Brightness.dark
        ? theme.text
        : theme.text;
    return InkWell(
      key: ValueKey<String>('theme-${theme.id.name}'),
      borderRadius: BorderRadius.circular(
        theme.cardRadius > 18 ? 18 : theme.cardRadius,
      ),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[theme.backgroundTop, theme.backgroundBottom],
          ),
          borderRadius: BorderRadius.circular(
            theme.cardRadius > 18 ? 18 : theme.cardRadius,
          ),
          border: Border.all(
            color: selected ? theme.primary : theme.border,
            width: selected ? 3 : 2,
          ),
          boxShadow: selected
              ? <BoxShadow>[
                  BoxShadow(
                    color: theme.primary.withValues(alpha: 0.28),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                ThemeTaskAvatar(
                  seed: theme.id.index,
                  level: 3,
                  size: 38,
                  themeOverride: theme,
                ),
                const Spacer(),
                if (selected)
                  Icon(
                    Icons.check_circle,
                    color: theme.primary,
                    size: 20,
                  ),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              theme.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: foreground,
                fontSize: 12,
                fontWeight: FontWeight.w900,
                fontFamily: theme.id == AppThemeId.minecraft ? 'monospace' : null,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              theme.description,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: theme.muted,
                fontSize: 9.5,
                height: 1.25,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
