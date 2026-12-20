import 'package:material_ui/material_ui.dart';

import '../services/sound_effect_service.dart';
import '../theme/app_themes.dart';
import '../widgets/top_toast.dart';

class TeachingModePage extends StatefulWidget {
  const TeachingModePage({super.key});

  @override
  State<TeachingModePage> createState() => _TeachingModePageState();
}

class _TeachingModePageState extends State<TeachingModePage> {
  static const List<_TeachingStep> _steps = <_TeachingStep>[
    _TeachingStep(
      icon: '01',
      title: '新建任务并选择机位',
      body:
          '从空白机位开始，使用 -10 / -1 / +1 / +10 选择 5XX，'
          '后缀仅无、A、B，也可点击数字手动输入。',
      action: '起点是空机位，不再继承上一单机位。',
    ),
    _TeachingStep(
      icon: '02',
      title: '记录通知时间',
      body:
          '接调度通知后点击“通知”并二次确认。系统取手机当前时间，'
          '保存完整日期时间并显示为 HHmm。',
      action: '弹窗会显示当前机位和航班号，先核对再确认。',
    ),
    _TeachingStep(
      icon: '03',
      title: '记录到场并自动复制短句',
      body:
          '到场确认后自动写入剪贴板；之后修改机位或任务类型，'
          '短句会刷新并再次覆盖剪贴板。',
      action: '开始检查默认等于到场 + 2 分钟，仍可在时间轴手动修改。',
    ),
    _TeachingStep(
      icon: '04',
      title: '拍签单并核对字段',
      body:
          '照片先保存在本机，再调用内置 PP-OCRv5。安检、地服和承运方'
          '按表头语义绑定，空白件数不会脑补。',
      action: '连笔姓名、机号或空白字段标黄时，进入编辑表单人工确认。',
    ),
    _TeachingStep(
      icon: '05',
      title: '补充行李与锂电池照片',
      body:
          '两类照片分别以 1600px 长边压缩。锂电池识别只给候选标签，'
          '勾选确认后才写入检查结果。',
      action: '检查结果、箱数备注和处置说明都可在提交前手改。',
    ),
    _TeachingStep(
      icon: '06',
      title: '撤岗、核对台账并发群',
      body:
          '撤岗默认减 2 分钟得到检查完毕时间。发群前可勾选签单、行李、'
          '锂电池照片，返回后再确认是否已发送。',
      action: '若多图被微信识别为文件，使用“存相册并复制兜底”。',
    ),
    _TeachingStep(
      icon: '07',
      title: '统计与 PDF 导出',
      body:
          '主页按通知日期统计今日总单、进行中和已完成。PDF 可按日期范围'
          '勾选任务，只导出签单图片，一页一张。',
      action: 'PDF 不含页眉页脚、行李照、锂电池照或台账文字。',
    ),
  ];

  int _step = 0;

  void _go(int next, UiSoundEffect sound) {
    if (next < 0 || next >= _steps.length) {
      return;
    }
    SoundEffectService.instance.playUnawaited(sound);
    setState(() => _step = next);
  }

  String _narrator(AppThemeId id) {
    return switch (id) {
      AppThemeId.rose => 'Apple 原生步骤卡',
      AppThemeId.sanrio => '🎀 Kitty风白猫主讲',
      AppThemeId.spiderverse => '🕷 格温风简笔导读',
      AppThemeId.eldenRing => '📖 魔法学院书页 · 辉石法阵',
      AppThemeId.minecraft => '◼ 末影人 & 🐉 末影龙对话框',
    };
  }

  @override
  Widget build(BuildContext context) {
    final AppThemeSpec spec = AppThemeScope.of(context);
    final _TeachingStep step = _steps[_step];
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('教学模式')),
      body: ThemeBackdrop(
        key: ValueKey<AppThemeId>(spec.id),
        spec: spec,
        scene: ThemeScene.teaching,
        child: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                child: Column(
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        ThemeTaskAvatar(
                          seed: _step,
                          level: (_step % 4) + 1,
                          size: 42,
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            _narrator(spec.id),
                            style: TextStyle(
                              color: spec.text,
                              fontWeight: FontWeight.w900,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        Text(
                          '${_step + 1} / ${_steps.length}',
                          style: TextStyle(
                            color: spec.primary,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(
                        spec.id == AppThemeId.minecraft ? 0 : 8,
                      ),
                      child: LinearProgressIndicator(
                        value: (_step + 1) / _steps.length,
                        minHeight: 8,
                        color: spec.primary,
                        backgroundColor: spec.surfaceAlt,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        child: ThemePanel(
                          key: ValueKey<int>(_step),
                          padding: const EdgeInsets.all(18),
                          child: SingleChildScrollView(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                Text(
                                  step.icon,
                                  style: TextStyle(
                                    color: spec.primary,
                                    fontSize: 38,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  step.title,
                                  key: const Key('teaching-step-title'),
                                  style: TextStyle(
                                    color: spec.text,
                                    fontSize: 23,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  step.body,
                                  style: TextStyle(
                                    color: spec.text,
                                    fontSize: 16,
                                    height: 1.7,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: spec.surfaceAlt,
                                    borderRadius: BorderRadius.circular(
                                      spec.id == AppThemeId.minecraft ? 0 : 10,
                                    ),
                                    border: Border.all(
                                      color: spec.primary.withValues(alpha: 0.5),
                                    ),
                                  ),
                                  child: Text(
                                    step.action,
                                    style: TextStyle(
                                      color: spec.text,
                                      fontWeight: FontWeight.w700,
                                      height: 1.5,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: OutlinedButton.icon(
                            key: const Key('teaching-prev'),
                            onPressed: _step == 0
                                ? null
                                : () => _go(_step - 1, UiSoundEffect.teachPrev),
                            icon: const Icon(Icons.arrow_back),
                            label: const Text('上一步'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        TextButton(
                          key: const Key('teaching-skip'),
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('跳过'),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton.icon(
                            key: const Key('teaching-next'),
                            onPressed: _step == _steps.length - 1
                                ? () {
                                    TopToast.show(context, '教学模式已完成');
                                    Navigator.of(context).pop();
                                  }
                                : () => _go(_step + 1, UiSoundEffect.teachNext),
                            icon: Icon(
                              _step == _steps.length - 1 ? Icons.check : Icons.arrow_forward,
                            ),
                            label: Text(
                              _step == _steps.length - 1 ? '完成' : '下一步',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TeachingStep {
  const _TeachingStep({
    required this.icon,
    required this.title,
    required this.body,
    required this.action,
  });

  final String icon;
  final String title;
  final String body;
  final String action;
}
