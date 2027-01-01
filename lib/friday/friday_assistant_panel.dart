import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_themes.dart';
import '../widgets/top_toast.dart';
import 'friday_assistant_controller.dart';
import 'friday_feature.dart';
import 'friday_models.dart';

class FridayAssistantPanel extends StatefulWidget {
  const FridayAssistantPanel({super.key, required this.controller});

  final FridayAssistantController controller;

  @override
  State<FridayAssistantPanel> createState() => _FridayAssistantPanelState();
}

class _FridayAssistantPanelState extends State<FridayAssistantPanel> {
  final TextEditingController _input = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _simulate(String text) async {
    if (_sending || text.trim().isEmpty) return;
    setState(() => _sending = true);
    try {
      await widget.controller.processTranscript(
        text,
        manualActive: true,
      );
    } finally {
      if (mounted) {
        setState(() => _sending = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppThemeSpec spec = AppThemeScope.of(context);
    return Material(
      color: Colors.transparent,
      child: ThemeBackdrop(
        spec: spec,
        scene: ThemeScene.general,
        child: ListenableBuilder(
          listenable: widget.controller,
          builder: (BuildContext context, Widget? _) {
            final FridayAssistantController controller = widget.controller;
            return Container(
              decoration: BoxDecoration(
                color: spec.backgroundTop.withValues(alpha: 0.97),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(28),
                ),
                border: Border.all(color: spec.border),
              ),
              child: Column(
                children: <Widget>[
                  _header(spec, controller),
                  if (controller.settings.listeningEnabled) _monitorNotice(spec),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(14, 4, 14, 16),
                      children: <Widget>[
                        _assistantCard(spec, controller),
                        if (controller.pending != null) ...<Widget>[
                          const SizedBox(height: 10),
                          _pendingCard(spec, controller),
                        ],
                        const SizedBox(height: 10),
                        _simulationCard(spec, controller),
                        const SizedBox(height: 10),
                        _logsCard(spec, controller),
                      ],
                    ),
                  ),
                  _composer(spec, controller),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _header(
    AppThemeSpec spec,
    FridayAssistantController controller,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
      child: Row(
        children: <Widget>[
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: <Color>[spec.primary, spec.accent],
              ),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.auto_awesome_rounded,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  '${controller.settings.wakeWord} 语音助手',
                  style: TextStyle(
                    color: spec.text,
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text(
                  '${controller.stateLabel} · ${controller.settings.bossName}'
                  '${FridayFeature.preview ? ' · 电脑预览' : ''}',
                  style: TextStyle(color: spec.muted, fontSize: 12),
                ),
              ],
            ),
          ),
          Switch.adaptive(
            key: const Key('friday-listening-switch'),
            value: controller.settings.listeningEnabled,
            onChanged: (bool value) => controller.setListeningEnabled(value),
          ),
          IconButton(
            tooltip: '关闭',
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
    );
  }

  Widget _monitorNotice(AppThemeSpec spec) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: spec.warning.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: spec.warning.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.circle, color: spec.warning, size: 10),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              '后台值班监听已开启：iOS 会显示麦克风橙点并增加耗电；系统强杀后需手动重新开启。',
              style: TextStyle(color: spec.text, fontSize: 12, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }

  Widget _assistantCard(
    AppThemeSpec spec,
    FridayAssistantController controller,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: spec.surface,
        borderRadius: BorderRadius.circular(spec.cardRadius),
        border: Border.all(color: spec.border, width: spec.borderWidth),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 18,
            offset: Offset(0, spec.shadowOffset),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  controller.lastAssistantText ??
                      '${controller.settings.bossName}，我在这里。点击“开始说话”或输入一句模拟口令。',
                  style: TextStyle(
                    color: spec.text,
                    fontSize: 17,
                    height: 1.45,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          if (controller.lastUserText != null) ...<Widget>[
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: spec.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  controller.lastUserText!,
                  style: TextStyle(color: spec.primary, fontSize: 13),
                ),
              ),
            ),
          ],
          const SizedBox(height: 18),
          _FridayWaveform(
            level: controller.inputLevel,
            color: spec.primary,
            accent: spec.accent,
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: FilledButton.icon(
                  key: const Key('friday-manual-talk'),
                  onPressed: () async {
                    final bool started = await controller.startManualListening();
                    if (mounted) {
                      TopToast.show(
                        context,
                        started ? '请开始说话' : '请在下方输入或点击情景按钮模拟说话',
                      );
                    }
                  },
                  icon: const Icon(Icons.mic_rounded),
                  label: const Text('开始说话'),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: controller.settings.listeningEnabled
                    ? () => controller.setListeningEnabled(false)
                    : null,
                icon: const Icon(Icons.stop_circle_outlined),
                label: const Text('停止监听'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _pendingCard(
    AppThemeSpec spec,
    FridayAssistantController controller,
  ) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: spec.warning.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: spec.warning.withValues(alpha: 0.55)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(Icons.pending_actions_rounded, color: spec.warning),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  '等待语音确认',
                  style: TextStyle(
                    color: spec.text,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${controller.lastAssistantText ?? ''}\n第 ${controller.pending!.attempt}/2 次询问，10 秒无响应会再次询问，第二次后取消。',
                  style: TextStyle(
                    color: spec.muted,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _simulationCard(
    AppThemeSpec spec,
    FridayAssistantController controller,
  ) {
    const List<String> quick = <String>[
      'Friday',
      'Friday，今天穿什么',
      '五两幺有溢出行李',
      '是',
      '否',
      '调度，五两幺溢出行李已到岗',
      '五两幺撤岗',
      '生成台账',
      '拍照',
      '下一首',
      '今天有什么日程',
      '我要参加年会',
      '今天有什么新闻',
      '科技新闻',
      '第二条',
      '今天工作怎么样',
      '哪些没撤岗',
      '当前任务',
      '现在几点',
      '安静',
      '恢复声音',
    ];
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: spec.surface,
        borderRadius: BorderRadius.circular(spec.cardRadius),
        border: Border.all(color: spec.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text(
            '情景测试',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 3),
          Text(
            '依次点按即可检查唤醒、对讲机确认、到岗、撤岗和台账流程。',
            style: TextStyle(color: spec.muted, fontSize: 12),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: quick
                .map(
                  (String text) => ActionChip(
                    key: Key('friday-quick-${quick.indexOf(text)}'),
                    label: Text(
                      text,
                      style: const TextStyle(fontSize: 12),
                    ),
                    onPressed: _sending ? null : () => _simulate(text),
                  ),
                )
                .toList(growable: false),
          ),
        ],
      ),
    );
  }

  Widget _logsCard(
    AppThemeSpec spec,
    FridayAssistantController controller,
  ) {
    final List<FridayLogEntry> logs = controller.logs.reversed.take(30).toList(growable: false);
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: spec.surface,
        borderRadius: BorderRadius.circular(spec.cardRadius),
        border: Border.all(color: spec.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Expanded(
                child: Text(
                  '对话与操作日志',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
                ),
              ),
              TextButton(
                onPressed: controller.logs.isEmpty ? null : controller.clearLogs,
                child: const Text('清空'),
              ),
            ],
          ),
          if (logs.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                '暂无日志',
                style: TextStyle(color: spec.muted, fontSize: 12),
              ),
            )
          else
            ...logs.map((FridayLogEntry entry) => _logRow(spec, entry)),
        ],
      ),
    );
  }

  Widget _logRow(AppThemeSpec spec, FridayLogEntry entry) {
    final (String label, IconData icon, Color color) = switch (entry.kind) {
      FridayLogKind.user => ('你说', Icons.person_outline, spec.primary),
      FridayLogKind.assistant => (
        controllerName,
        Icons.auto_awesome_outlined,
        spec.accent,
      ),
      FridayLogKind.operation => (
        '操作',
        Icons.task_alt_rounded,
        spec.success,
      ),
      FridayLogKind.system => (
        '系统',
        Icons.memory_rounded,
        spec.muted,
      ),
    };
    final String time =
        '${entry.timestamp.hour.toString().padLeft(2, '0')}:'
        '${entry.timestamp.minute.toString().padLeft(2, '0')}:'
        '${entry.timestamp.second.toString().padLeft(2, '0')}';
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, size: 17, color: color),
          const SizedBox(width: 7),
          Expanded(
            child: Text.rich(
              TextSpan(
                style: TextStyle(color: spec.text, fontSize: 12, height: 1.35),
                children: <InlineSpan>[
                  TextSpan(
                    text: '$time · $label  ',
                    style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  TextSpan(text: entry.text),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _composer(
    AppThemeSpec spec,
    FridayAssistantController controller,
  ) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        child: Row(
          children: <Widget>[
            Expanded(
              child: TextField(
                key: const Key('friday-simulation-input'),
                controller: _input,
                textInputAction: TextInputAction.send,
                decoration: const InputDecoration(
                  hintText: '输入模拟口令，例如：五两幺有溢出行李',
                  prefixIcon: Icon(Icons.keyboard_voice_outlined),
                  border: OutlineInputBorder(),
                ),
                onSubmitted: _simulate,
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              key: const Key('friday-simulation-send'),
              onPressed: _sending
                  ? null
                  : () {
                      final String text = _input.text;
                      _input.clear();
                      _simulate(text);
                    },
              child: Icon(_sending ? Icons.hourglass_top : Icons.send_rounded),
            ),
          ],
        ),
      ),
    );
  }

  static const String controllerName = 'Friday';
}

class _FridayWaveform extends StatelessWidget {
  const _FridayWaveform({
    required this.level,
    required this.color,
    required this.accent,
  });

  final double level;
  final Color color;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final double active = level <= 0 ? 0.28 : level;
    return SizedBox(
      height: 58,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: List<Widget>.generate(23, (int index) {
          final double wave = (math.sin((index + 1) * 0.72).abs() * 0.62 + 0.38);
          final double centerBias = 1 - ((index - 11).abs() / 18).clamp(0, 0.72);
          final double height = 8 + active * 40 * wave * centerBias;
          return AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            width: 3.5,
            height: height,
            margin: const EdgeInsets.symmetric(horizontal: 2.1),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[accent, color],
              ),
              borderRadius: BorderRadius.circular(99),
            ),
          );
        }),
      ),
    );
  }
}
