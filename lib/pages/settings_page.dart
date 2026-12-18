import 'package:material_ui/material_ui.dart';

import '../services/recognition_preferences.dart';
import '../services/settings_service.dart';
import '../services/sound_effect_service.dart';
import '../services/vision_api.dart';
import '../theme/minecraft_theme.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.settingsService,
    this.recognitionPreferences,
    this.offlineModelAvailable,
  });

  final VisionSettingsStore settingsService;
  final RecognitionPreferenceStore? recognitionPreferences;
  final Future<bool> Function()? offlineModelAvailable;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _baseUrl = TextEditingController();
  final TextEditingController _apiKey = TextEditingController();
  final TextEditingController _model = TextEditingController();
  bool _obscureKey = true;
  bool _loading = true;
  bool _saving = false;
  RecognitionMode _mode = RecognitionMode.cloudOnly;
  bool _offlineModelAvailable = false;

  RecognitionPreferenceStore get _recognitionPreferences =>
      widget.recognitionPreferences ?? const NoopRecognitionPreferenceStore();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final VisionApiConfig config = await widget.settingsService.loadConfig();
      _baseUrl.text = config.endpoint;
      _apiKey.text = config.apiKey;
      _model.text = config.model;
      _mode = await _recognitionPreferences.loadMode();
      _offlineModelAvailable = widget.offlineModelAvailable == null
          ? false
          : await widget.offlineModelAvailable!();
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  void dispose() {
    _baseUrl.dispose();
    _apiKey.dispose();
    _model.dispose();
    super.dispose();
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
                      width: 52,
                      height: 48,
                      child: MinecraftButton(
                        title: '返回',
                        compact: true,
                        height: 48,
                        color: MinecraftColors.stone,
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        '识别与 API 设置',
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
                          _recognitionModePanel(),
                          const SizedBox(height: 12),
                          PixelPanel(
                            child: Form(
                              key: _formKey,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: <Widget>[
                                  Text(
                                    '接口配置',
                                    style: pixelText(size: 17),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '配置保存在系统安全存储中，不写入源码。',
                                    style: pixelText(
                                      size: 10.5,
                                      color: MinecraftColors.textSoft,
                                      weight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  _field(
                                    controller: _baseUrl,
                                    label: 'Base URL（完整 Chat Completions 地址）',
                                    hint: 'https://example.com/v1/chat/completions',
                                    icon: Icons.link_rounded,
                                    validator: (String? value) {
                                      if (_mode == RecognitionMode.offlineOnly) {
                                        return null;
                                      }
                                      final String text = value?.trim() ?? '';
                                      final Uri? uri = Uri.tryParse(text);
                                      if (text.isEmpty ||
                                          uri == null ||
                                          !uri.hasScheme ||
                                          uri.host.isEmpty) {
                                        return '请输入完整、有效的接口地址';
                                      }
                                      return null;
                                    },
                                  ),
                                  _field(
                                    controller: _apiKey,
                                    label: 'API Key',
                                    hint: '仅保存在安全存储',
                                    icon: Icons.key_rounded,
                                    obscureText: _obscureKey,
                                    suffix: IconButton(
                                      tooltip: _obscureKey ? '显示' : '隐藏',
                                      onPressed: () {
                                        setState(
                                          () => _obscureKey = !_obscureKey,
                                        );
                                      },
                                      icon: Icon(
                                        _obscureKey
                                            ? Icons.visibility_outlined
                                            : Icons.visibility_off_outlined,
                                      ),
                                    ),
                                    validator: (String? value) {
                                      if (_mode == RecognitionMode.offlineOnly) {
                                        return null;
                                      }
                                      if ((value ?? '').trim().isEmpty) {
                                        return '请输入 API Key';
                                      }
                                      return null;
                                    },
                                  ),
                                  _field(
                                    controller: _model,
                                    label: 'Model',
                                    hint: '填写账号已开通的视觉模型名称',
                                    icon: Icons.memory_rounded,
                                    validator: (String? value) {
                                      if (_mode == RecognitionMode.offlineOnly) {
                                        return null;
                                      }
                                      if ((value ?? '').trim().isEmpty) {
                                        return '请输入模型名称';
                                      }
                                      return null;
                                    },
                                  ),
                                  const SizedBox(height: 8),
                                  MinecraftButton(
                                    title: _saving ? '正在保存...' : '保存设置',
                                    icon: Icons.save_rounded,
                                    height: 64,
                                    color: MinecraftColors.grass,
                                    enabled: !_saving,
                                    onPressed: _save,
                                  ),
                                ],
                              ),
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

  Widget _recognitionModePanel() {
    final String description = switch (_mode) {
      RecognitionMode.offlineOnly =>
        _offlineModelAvailable ? '只使用手机内模型，不访问网络；飞行模式也可识别。' : '只使用手机内模型；当前 APK 尚未打包离线模型，请先完成模型导出。',
      RecognitionMode.auto => '先调用手机内模型；失败或置信度不足时切换云端，总等待不超过 8 秒。',
      RecognitionMode.cloudOnly => '只使用下方配置的云端视觉 API。',
    };
    return PixelPanel(
      fill: const Color(0xFFE7F3D9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text('识别方式', style: pixelText(size: 17)),
          const SizedBox(height: 5),
          Text(
            description,
            style: pixelText(
              size: 10.5,
              color: MinecraftColors.textSoft,
              weight: FontWeight.w600,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 11),
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final bool compact = constraints.maxWidth >= 310;
              final double width = compact ? (constraints.maxWidth - 12) / 3 : constraints.maxWidth;
              return Wrap(
                spacing: 6,
                runSpacing: 7,
                children: RecognitionMode.values
                    .map(
                      (RecognitionMode mode) {
                        final bool selected = _mode == mode;
                        final Color color = switch (mode) {
                          RecognitionMode.offlineOnly => MinecraftColors.grass,
                          RecognitionMode.auto => MinecraftColors.goldDark,
                          RecognitionMode.cloudOnly => MinecraftColors.cyan,
                        };
                        return SizedBox(
                          width: width,
                          child: MinecraftButton(
                            key: Key('recognition-mode-${mode.name}'),
                            title: mode.label,
                            height: 54,
                            compact: true,
                            color: selected ? color : MinecraftColors.stone,
                            soundEffect: UiSoundEffect.woodDig,
                            onPressed: () => setState(() => _mode = mode),
                          ),
                        );
                      },
                    )
                    .toList(growable: false),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    String? Function(String?)? validator,
    bool obscureText = false,
    Widget? suffix,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextFormField(
        controller: controller,
        obscureText: obscureText,
        validator: validator,
        style: pixelText(size: 13, weight: FontWeight.w600),
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          prefixIcon: Icon(icon),
          suffixIcon: suffix,
          filled: true,
          fillColor: MinecraftColors.white,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 14,
          ),
          enabledBorder: const OutlineInputBorder(
            borderRadius: BorderRadius.zero,
            borderSide: BorderSide(
              color: MinecraftColors.border,
              width: 2.5,
            ),
          ),
          focusedBorder: const OutlineInputBorder(
            borderRadius: BorderRadius.zero,
            borderSide: BorderSide(
              color: MinecraftColors.cyan,
              width: 3,
            ),
          ),
          errorBorder: const OutlineInputBorder(
            borderRadius: BorderRadius.zero,
            borderSide: BorderSide(
              color: MinecraftColors.danger,
              width: 2.5,
            ),
          ),
          focusedErrorBorder: const OutlineInputBorder(
            borderRadius: BorderRadius.zero,
            borderSide: BorderSide(
              color: MinecraftColors.danger,
              width: 3,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _save() async {
    if (_mode != RecognitionMode.offlineOnly && _formKey.currentState?.validate() != true) {
      return;
    }
    setState(() => _saving = true);
    try {
      await _recognitionPreferences.saveMode(_mode);
      if (_mode != RecognitionMode.offlineOnly) {
        await widget.settingsService.saveConfig(
          VisionApiConfig(
            endpoint: _baseUrl.text.trim(),
            apiKey: _apiKey.text.trim(),
            model: _model.text.trim(),
          ),
        );
      }
      if (!mounted) {
        return;
      }
      final String message = switch (_mode) {
        RecognitionMode.offlineOnly => '离线识别模式已保存',
        RecognitionMode.auto => '自动识别设置已安全保存',
        RecognitionMode.cloudOnly => '视觉 API 设置已安全保存',
      };
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('保存失败：$error')),
      );
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }
}
