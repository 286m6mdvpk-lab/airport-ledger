import 'package:material_ui/material_ui.dart';

import '../models/task.dart';
import '../services/ledger_builder.dart';
import '../services/sound_effect_service.dart';
import '../theme/app_themes.dart';
import '../widgets/top_toast.dart';

class TeachingModePage extends StatefulWidget {
  const TeachingModePage({super.key});

  @override
  State<TeachingModePage> createState() => _TeachingModePageState();
}

class _TeachingModePageState extends State<TeachingModePage> {
  static const List<String> _titles = <String>[
    '新建任务',
    '选择机位',
    '记录通知时间',
    '记录到场并复制短句',
    '拍签单并核对字段',
    '补充行李与锂电池照片',
    '撤岗、发群与 PDF 导出',
  ];

  int _step = 0;
  int _gateNumber = 562;
  String _gateSuffix = '';
  DateTime? _notifyTime;
  DateTime? _arriveTime;
  DateTime? _leaveTime;
  bool _created = false;
  bool _gateConfirmed = false;
  bool _recognized = false;
  bool _recognitionConfirmed = false;
  bool _baggagePhoto = false;
  bool _batteryPhoto = false;
  bool _withdrawn = false;
  bool _shared = false;
  bool _exported = false;
  bool _completed = false;

  String get _gate => '$_gateNumber$_gateSuffix';
  DateTime? get _startCheckTime => _arriveTime?.add(const Duration(minutes: 2));
  DateTime? get _checkCompleteTime => _leaveTime?.subtract(const Duration(minutes: 2));

  void _advance({UiSoundEffect sound = UiSoundEffect.teachNext}) {
    if (_step >= _titles.length - 1) {
      return;
    }
    SoundEffectService.instance.playUnawaited(sound);
    setState(() => _step += 1);
  }

  void _reset() {
    setState(() {
      _step = 0;
      _gateNumber = 562;
      _gateSuffix = '';
      _notifyTime = null;
      _arriveTime = null;
      _leaveTime = null;
      _created = false;
      _gateConfirmed = false;
      _recognized = false;
      _recognitionConfirmed = false;
      _baggagePhoto = false;
      _batteryPhoto = false;
      _withdrawn = false;
      _shared = false;
      _exported = false;
      _completed = false;
    });
  }

  Future<bool> _confirm(String label) async {
    return await showDialog<bool>(
          context: context,
          builder: (BuildContext context) {
            return AlertDialog(
              title: Text('确认记录$label时间'),
              content: Text(
                '当前机位：$_gate\n'
                '航班号：CZ3561\n'
                '教学模拟不会写入真实台账，确定继续吗？',
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('取消'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('确认'),
                ),
              ],
            );
          },
        ) ??
        false;
  }

  void _createTask() {
    setState(() => _created = true);
    TopToast.show(context, '已创建模拟任务；真实操作时任务会出现在主页顶部');
    _advance(sound: UiSoundEffect.newTask);
  }

  void _confirmGate() {
    setState(() => _gateConfirmed = true);
    TopToast.show(context, '已选择 $_gate；机位和任务类型会同步更新到场短句');
    _advance();
  }

  Future<void> _recordNotify() async {
    if (!await _confirm('通知')) {
      return;
    }
    setState(() => _notifyTime = DateTime.now());
    _advance(sound: UiSoundEffect.notify);
  }

  Future<void> _recordArrive() async {
    if (!await _confirm('到场')) {
      return;
    }
    setState(() => _arriveTime = DateTime.now());
    SoundEffectService.instance.playUnawaited(UiSoundEffect.arrive);
    if (!mounted) {
      return;
    }
    TopToast.show(context, '已到场；短句已自动复制（教学模拟），开始检查时间已预填');
    setState(() => _step = 4);
  }

  void _takeSignPhoto() {
    setState(() => _recognized = true);
    SoundEffectService.instance.playUnawaited(UiSoundEffect.scanOk);
  }

  void _confirmRecognition() {
    setState(() => _recognitionConfirmed = true);
    _advance();
  }

  void _takeMediaPhoto(bool battery) {
    setState(() {
      if (battery) {
        _batteryPhoto = true;
      } else {
        _baggagePhoto = true;
      }
    });
    SoundEffectService.instance.playUnawaited(UiSoundEffect.shutter);
    if (_baggagePhoto && _batteryPhoto) {
      TopToast.show(context, '照片已按 签单 → 行李 → 锂电池 排序');
      _advance();
    }
  }

  Future<void> _recordWithdraw() async {
    if (!await _confirm('撤岗')) {
      return;
    }
    setState(() {
      _leaveTime = DateTime.now();
      _withdrawn = true;
    });
    SoundEffectService.instance.playUnawaited(UiSoundEffect.leave);
  }

  Future<void> _shareGroup() async {
    if (!_withdrawn) {
      return;
    }
    TopToast.show(context, '最新台账文字已复制（教学模拟）');
    final bool? sent = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('是否已发送？'),
          content: const Text('真实操作时，只有点击“已发送”才会清除红色“未发群”标识。'),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('未发送'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('已发送'),
            ),
          ],
        );
      },
    );
    if (sent == true && mounted) {
      setState(() => _shared = true);
      SoundEffectService.instance.playUnawaited(UiSoundEffect.wechatSent);
    }
  }

  void _exportPdf() {
    if (!_shared) {
      return;
    }
    setState(() {
      _exported = true;
      _completed = true;
    });
    SoundEffectService.instance.playUnawaited(UiSoundEffect.pdfDone);
    TopToast.show(context, '模拟 PDF 已生成：一单一页、最近日期在前');
  }

  @override
  Widget build(BuildContext context) {
    final AppThemeSpec spec = AppThemeScope.of(context);
    final String number = '${_step + 1}'.padLeft(2, '0');
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('互动模拟教学')),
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
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                child: Column(
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        ThemeTaskAvatar(
                          seed: _step,
                          level: (_step % 4) + 1,
                          size: 40,
                        ),
                        const SizedBox(width: 9),
                        const Expanded(
                          child: Text(
                            '请按顺序点击下方仿真按钮，不会改动真实台账',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Text(
                          '${_step + 1} / ${_titles.length}',
                          key: const Key('teaching-progress'),
                          style: TextStyle(
                            color: spec.primary,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: (_step + 1) / _titles.length,
                        minHeight: 7,
                        color: spec.primary,
                        backgroundColor: spec.surfaceAlt,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: SingleChildScrollView(
                        child: Column(
                          children: <Widget>[
                            ThemePanel(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: <Widget>[
                                  Row(
                                    children: <Widget>[
                                      Text(
                                        number,
                                        style: TextStyle(
                                          color: spec.primary,
                                          fontSize: 32,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          _titles[_step],
                                          key: const Key('teaching-step-title'),
                                          style: TextStyle(
                                            color: spec.text,
                                            fontSize: 21,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  _stepBody(spec),
                                ],
                              ),
                            ),
                            const SizedBox(height: 10),
                            _sandboxStatus(spec),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: OutlinedButton.icon(
                            key: const Key('teaching-prev'),
                            onPressed: _step == 0
                                ? null
                                : () {
                                    SoundEffectService.instance.playUnawaited(
                                      UiSoundEffect.teachPrev,
                                    );
                                    setState(() => _step -= 1);
                                  },
                            icon: const Icon(Icons.arrow_back),
                            label: const Text('上一步'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        TextButton(
                          key: const Key('teaching-skip'),
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('退出'),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton.icon(
                            key: const Key('teaching-restart'),
                            onPressed: _completed ? _reset : null,
                            icon: Icon(
                              _completed ? Icons.replay : Icons.touch_app,
                            ),
                            label: Text(_completed ? '重新演练' : '请操作本页'),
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

  Widget _stepBody(AppThemeSpec spec) {
    switch (_step) {
      case 0:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const Text(
              '真实主页面点击“新建任务”后，会立即生成一张空白任务卡。'
              '机位为空、状态为“待通知”，并默认使用“溢出行李安检”。',
              style: TextStyle(fontSize: 15, height: 1.6),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              key: const Key('teaching-action-new-task'),
              onPressed: _created ? null : _createTask,
              icon: const Icon(Icons.add),
              label: const Text('点击“新建任务”'),
            ),
          ],
        );
      case 1:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const Text(
              '机位范围 500–599，步进按钮为 -10、-1、+1、+10；'
              '后缀只有“无、A、B”。请先实际选择一次。',
              style: TextStyle(fontSize: 15, height: 1.6),
            ),
            const SizedBox(height: 12),
            Container(
              key: const Key('teaching-gate-value'),
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: spec.surfaceAlt,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '当前机位  $_gate',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: spec.primary,
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              alignment: WrapAlignment.center,
              children: <Widget>[
                for (final int step in <int>[-10, -1, 1, 10])
                  OutlinedButton(
                    key: Key('teaching-gate-step-$step'),
                    onPressed: () {
                      setState(() {
                        _gateNumber = (_gateNumber + step).clamp(500, 599);
                        _gateConfirmed = false;
                      });
                    },
                    child: Text(step > 0 ? '+$step' : '$step'),
                  ),
                for (final String suffix in <String>['', 'A', 'B'])
                  ChoiceChip(
                    key: Key('teaching-gate-suffix-${suffix.isEmpty ? 'none' : suffix}'),
                    selected: _gateSuffix == suffix,
                    label: Text(suffix.isEmpty ? '无' : suffix),
                    onSelected: (_) {
                      setState(() {
                        _gateSuffix = suffix;
                        _gateConfirmed = false;
                      });
                    },
                  ),
              ],
            ),
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('teaching-action-confirm-gate'),
              onPressed: _gateConfirmed ? null : _confirmGate,
              child: const Text('确认机位，进入下一步'),
            ),
          ],
        );
      case 2:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              '接调度通知后点击“通知时间”。按钮必须二次确认，'
              '并显示当前机位 ${_gate.isEmpty ? '未选' : _gate} 与航班号，防止多任务点错。',
              style: const TextStyle(fontSize: 15, height: 1.6),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              key: const Key('teaching-action-notify'),
              onPressed: _notifyTime == null ? _recordNotify : null,
              icon: const Icon(Icons.notifications_active_outlined),
              label: Text(
                _notifyTime == null
                    ? '点击“通知时间”'
                    : '已记录通知 ${formatHHmm(_notifyTime!.millisecondsSinceEpoch)}',
              ),
            ),
          ],
        );
      case 3:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const Text(
              '到岗后先二次确认，再自动做三件事：更新状态、预填“到岗 + 2 分钟”的开始检查时间、'
              '把到场短句写入剪贴板。',
              style: TextStyle(fontSize: 15, height: 1.6),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              key: const Key('teaching-action-arrive'),
              onPressed: _arriveTime == null ? _recordArrive : null,
              icon: const Icon(Icons.location_on_outlined),
              label: const Text('点击“到场时间”'),
            ),
          ],
        );
      case 4:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const Text(
              '拍照后先把压缩照片保存到本机，再进行识别。'
              '识别失败或空白字段不会阻塞操作，也不会自动编造数字。',
              style: TextStyle(fontSize: 15, height: 1.6),
            ),
            const SizedBox(height: 12),
            if (!_recognized)
              FilledButton.icon(
                key: const Key('teaching-action-recognize'),
                onPressed: _takeSignPhoto,
                icon: const Icon(Icons.camera_alt_outlined),
                label: const Text('模拟拍签单并识别'),
              )
            else ...<Widget>[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: spec.surfaceAlt,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  '识别结果\n'
                  '航班号：CZ3561　机号：B-32GE　登机口：568A\n'
                  '件数：7　保障人数：2\n'
                  '检查人：黄冠智、王旭　承运方：邱婷',
                  style: TextStyle(height: 1.6, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(height: 10),
              FilledButton(
                key: const Key('teaching-action-confirm-recognition'),
                onPressed: _recognitionConfirmed ? null : _confirmRecognition,
                child: const Text('核对无误，进入下一步'),
              ),
            ],
          ],
        );
      case 5:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const Text(
              '签单、行李、锂电池照片分类保存。发群时固定按“签单 → 行李 → 锂电池”排序，'
              '请依次模拟拍摄两类补充照片。',
              style: TextStyle(fontSize: 15, height: 1.6),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const Key('teaching-action-baggage'),
              onPressed: _baggagePhoto ? null : () => _takeMediaPhoto(false),
              icon: Icon(
                _baggagePhoto ? Icons.check_circle : Icons.luggage_outlined,
              ),
              label: Text(_baggagePhoto ? '行李照片已完成' : '模拟拍行李照片'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const Key('teaching-action-battery'),
              onPressed: _batteryPhoto ? null : () => _takeMediaPhoto(true),
              icon: Icon(
                _batteryPhoto ? Icons.check_circle : Icons.battery_charging_full,
              ),
              label: Text(_batteryPhoto ? '锂电池照片已完成' : '模拟拍锂电池照片'),
            ),
          ],
        );
      case 6:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const Text(
              '撤岗后检查完毕时间自动等于“撤岗 − 2 分钟”。'
              '发群成功后红色“未发群”才会变绿，PDF 按最近日期导出。',
              style: TextStyle(fontSize: 15, height: 1.6),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              key: const Key('teaching-action-withdraw'),
              onPressed: _withdrawn ? null : _recordWithdraw,
              icon: Icon(
                _withdrawn ? Icons.check_circle : Icons.logout_outlined,
              ),
              label: Text(_withdrawn ? '已撤岗，红色“未撤岗”已清除' : '点击“撤岗时间”'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const Key('teaching-action-share'),
              onPressed: _withdrawn && !_shared ? _shareGroup : null,
              icon: Icon(_shared ? Icons.check_circle : Icons.send_outlined),
              label: Text(_shared ? '已确认发群' : '复制台账并发微信群'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const Key('teaching-action-pdf'),
              onPressed: _shared && !_exported ? _exportPdf : null,
              icon: Icon(
                _exported ? Icons.check_circle : Icons.picture_as_pdf_outlined,
              ),
              label: Text(_exported ? '模拟 PDF 已完成' : '导出模拟 PDF'),
            ),
            if (_completed) ...<Widget>[
              const SizedBox(height: 12),
              Container(
                key: const Key('teaching-completed'),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: spec.success.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: spec.success),
                ),
                child: Text(
                  '07 步全部完成。流程顺序正确：新建 → 选机位 → 通知 → 到场 → 签单识别 → 补充照片 → 撤岗/发群/PDF',
                  style: TextStyle(
                    color: spec.text,
                    fontWeight: FontWeight.w800,
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ],
        );
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _sandboxStatus(AppThemeSpec spec) {
    final bool hasTask = _created;
    return ThemePanel(
      accent: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const Text(
            '模拟任务实时状态',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 7),
          if (!hasTask)
            Text(
              '尚未新建任务',
              style: TextStyle(color: spec.muted),
            )
          else ...<Widget>[
            Text(
              '机位：${_gateConfirmed ? _gate : '待确认'}\n'
              '航班号：${_recognized ? 'CZ3561' : '待识别'}\n'
              '通知：${_notifyTime == null ? '--' : formatHHmm(_notifyTime!.millisecondsSinceEpoch)}　'
              '到场：${_arriveTime == null ? '--' : formatHHmm(_arriveTime!.millisecondsSinceEpoch)}　'
              '撤岗：${_leaveTime == null ? '--' : formatHHmm(_leaveTime!.millisecondsSinceEpoch)}',
              style: const TextStyle(height: 1.55),
            ),
            if (_arriveTime != null) ...<Widget>[
              const SizedBox(height: 6),
              Text(
                '到场短句：${_notifyTime!.year}年${_notifyTime!.month}月${_notifyTime!.day}日'
                '${formatHHmm(_notifyTime!.millisecondsSinceEpoch)}时接调度通知，'
                '前往$_gate登机口进行${TaskFields.defaultTaskType}，'
                '${formatHHmm(_arriveTime!.millisecondsSinceEpoch)}时到达现场。',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  height: 1.45,
                ),
              ),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              children: <Widget>[
                _TeachingBadge(
                  label: _withdrawn ? '已撤岗' : '未撤岗',
                  color: _withdrawn ? spec.success : spec.danger,
                ),
                _TeachingBadge(
                  label: _shared ? '已发群' : '未发群',
                  color: _shared ? spec.success : spec.danger,
                ),
              ],
            ),
            if (_startCheckTime != null && !_withdrawn)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  '开始检查预填：${formatHHmm(_startCheckTime!.millisecondsSinceEpoch)}',
                  style: TextStyle(color: spec.muted, fontSize: 12),
                ),
              ),
            if (_withdrawn)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  '检查完毕自动计算：${formatHHmm(_checkCompleteTime!.millisecondsSinceEpoch)}',
                  style: TextStyle(color: spec.muted, fontSize: 12),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _TeachingBadge extends StatelessWidget {
  const _TeachingBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: color),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}
