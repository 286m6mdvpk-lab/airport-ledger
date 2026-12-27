import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../models/task.dart';
import '../services/ledger_builder.dart';
import '../services/sound_effect_service.dart';
import '../theme/app_themes.dart';
import '../view_models/task_view_model.dart';
import '../widgets/top_toast.dart';

class LedgerPreviewPage extends StatelessWidget {
  const LedgerPreviewPage({super.key, required this.viewModel});

  final TaskViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final AppThemeSpec spec = AppThemeScope.of(context);
    return ListenableBuilder(
      listenable: viewModel,
      builder: (BuildContext context, Widget? child) {
        final Task? task = viewModel.task;
        if (task == null) {
          return const Scaffold(body: Center(child: Text('当前任务不存在')));
        }
        final LedgerValidationResult validation = LedgerBuilder.validate(task);
        final String text = validation.isValid
            ? LedgerBuilder.build(task)
            : LedgerBuilder.buildPreview(task);
        return Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(title: const Text('台账预览')),
          body: ThemeBackdrop(
            spec: spec,
            scene: ThemeScene.world,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
              children: <Widget>[
                if (!validation.isValid)
                  Card(
                    color: spec.surfaceAlt,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        '台账尚未完整：${validation.errors.join('；')}',
                        style: TextStyle(
                          color: spec.warning,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                if (!validation.isValid) const SizedBox(height: 10),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: SelectableText(
                      text,
                      key: const Key('ledger-preview-text'),
                      style: const TextStyle(fontSize: 15, height: 1.65),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const Key('copy-ledger-button'),
                        onPressed: () async {
                          try {
                            await Clipboard.setData(ClipboardData(text: text));
                          } catch (_) {
                            if (context.mounted) {
                              TopToast.show(
                                context,
                                '剪贴板受限，请长按选择台账文字后复制',
                                error: true,
                              );
                            }
                            return;
                          }
                          SoundEffectService.instance.playUnawaited(
                            UiSoundEffect.copySentence,
                          );
                          if (context.mounted) {
                            TopToast.show(context, '台账文字已复制');
                          }
                        },
                        icon: const Icon(Icons.copy),
                        label: const Text('复制'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () async {
                          final RenderBox? box = context.findRenderObject() as RenderBox?;
                          final Rect? origin = box != null && box.hasSize
                              ? box.localToGlobal(Offset.zero) & box.size
                              : null;
                          await SharePlus.instance.share(
                            ShareParams(
                              text: text,
                              subject: '现场安检台账',
                              sharePositionOrigin: origin,
                            ),
                          );
                        },
                        icon: const Icon(Icons.share),
                        label: const Text('分享文字'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
