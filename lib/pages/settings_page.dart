import 'package:material_ui/material_ui.dart';

import '../services/recognition_preferences.dart';
import '../services/settings_service.dart';
import '../services/sound_effect_service.dart';
import '../theme/minecraft_theme.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    this.settingsService,
    this.recognitionPreferences,
    this.offlineModelAvailable,
  });

  final VisionSettingsStore? settingsService;
  final RecognitionPreferenceStore? recognitionPreferences;
  final Future<bool> Function()? offlineModelAvailable;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _loading = true;
  bool _modelAvailable = false;
  bool _soundEnabled = SoundEffectService.instance.enabled;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      _modelAvailable = widget.offlineModelAvailable == null
          ? true
          : await widget.offlineModelAvailable!();
    } catch (_) {
      _modelAvailable = false;
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: MinecraftBackdrop(
        child: SafeArea(
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
                child: Row(
                  children: <Widget>[
                    SizedBox(
                      width: 70,
                      height: 48,
                      child: MinecraftButton(
                        title: '返回',
                        compact: true,
                        height: 48,
                        color: MinecraftColors.stoneDark,
                        soundEffect: UiSoundEffect.woodDig,
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        '识别与运行设置',
                        style:
                            pixelText(
                              size: 20,
                              color: MinecraftColors.white,
                            ).copyWith(
                              shadows: const <Shadow>[
                                Shadow(
                                  color: Color(0x99000000),
                                  offset: Offset(2, 2),
                                ),
                              ],
                            ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 28),
                        children: <Widget>[
                          PixelPanel(
                            fill: const Color(0xFFE4F4D8),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                Row(
                                  children: <Widget>[
                                    Container(
                                      width: 42,
                                      height: 42,
                                      decoration: BoxDecoration(
                                        color: MinecraftColors.cyan,
                                        border: Border.all(
                                          color: MinecraftColors.border,
                                          width: 3,
                                        ),
                                      ),
                                      child: const Icon(
                                        Icons.memory_rounded,
                                        color: MinecraftColors.white,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: <Widget>[
                                          Text(
                                            '内置识别引擎',
                                            style: pixelText(size: 17),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            'PP-OCRv5 Mobile · 完全离线',
                                            style: pixelText(
                                              size: 10.5,
                                              color: MinecraftColors.textSoft,
                                              weight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: _modelAvailable
                                            ? MinecraftColors.grass
                                            : MinecraftColors.danger,
                                        border: Border.all(
                                          color: MinecraftColors.border,
                                          width: 2,
                                        ),
                                      ),
                                      child: Text(
                                        _modelAvailable ? '已就绪' : '资源缺失',
                                        style: pixelText(
                                          size: 10,
                                          color: MinecraftColors.white,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                const _InfoRow(
                                  icon: Icons.wifi_off_rounded,
                                  text: '飞行模式可用，不请求网络',
                                ),
                                const _InfoRow(
                                  icon: Icons.key_off_rounded,
                                  text: '无需 API Key、URL 或登录',
                                ),
                                const _InfoRow(
                                  icon: Icons.lock_outline_rounded,
                                  text: '签单照片只在本机处理',
                                ),
                                const _InfoRow(
                                  icon: Icons.edit_note_rounded,
                                  text: '识别结果会自动进入可编辑表单',
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          PixelPanel(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                Text('现场体验', style: pixelText(size: 17)),
                                const SizedBox(height: 8),
                                MinecraftButton(
                                  title: _soundEnabled ? '按键音效：开启' : '按键音效：关闭',
                                  subtitle: '方块挖掘与开箱风格',
                                  icon: _soundEnabled
                                      ? Icons.volume_up_rounded
                                      : Icons.volume_off_rounded,
                                  height: 68,
                                  compact: true,
                                  color: _soundEnabled
                                      ? MinecraftColors.grass
                                      : MinecraftColors.stone,
                                  soundEffect: UiSoundEffect.woodDig,
                                  onPressed: () {
                                    final bool next = !_soundEnabled;
                                    SoundEffectService.instance.setEnabled(next);
                                    setState(() => _soundEnabled = next);
                                  },
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          PixelPanel(
                            fill: MinecraftColors.panelAlt,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                Text('识别质量说明', style: pixelText(size: 15)),
                                const SizedBox(height: 6),
                                Text(
                                  '数字、航班号、机号和登机口由 PP-OCRv5 识别后再按业务规则校验；连笔姓名可能识别不准，请务必在提交前人工核对。',
                                  style: pixelText(
                                    size: 10.5,
                                    height: 1.45,
                                    color: MinecraftColors.textSoft,
                                    weight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.text,
  });

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 18, color: MinecraftColors.grassDark),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: pixelText(
                size: 11,
                weight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
