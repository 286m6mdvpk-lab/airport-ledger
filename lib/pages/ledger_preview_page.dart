import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../models/task.dart';
import '../services/ledger_builder.dart';
import '../theme/minecraft_theme.dart';
import '../view_models/task_view_model.dart';

class LedgerPreviewPage extends StatelessWidget {
  const LedgerPreviewPage({
    super.key,
    required this.viewModel,
  });

  final TaskViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: CustomPaint(
        painter: const MinecraftBackdropPainter(),
        child: ListenableBuilder(
          listenable: viewModel,
          builder: (BuildContext context, Widget? child) {
            final LedgerTask? task = viewModel.task;
            return SafeArea(
              child: Column(
                children: <Widget>[
                  _PreviewHeader(onBack: () => Navigator.of(context).pop()),
                  Expanded(
                    child: task == null
                        ? const Center(
                            child: CircularProgressIndicator(),
                          )
                        : _PreviewBody(
                            viewModel: viewModel,
                            task: task,
                          ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _PreviewHeader extends StatelessWidget {
  const _PreviewHeader({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 74,
            child: MinecraftButton(
              title: '返回',
              height: 50,
              compact: true,
              color: MinecraftColors.stoneDark,
              onPressed: onBack,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '台账预览',
              style:
                  pixelText(
                    size: 21,
                    color: MinecraftColors.white,
                  ).copyWith(
                    shadows: const <Shadow>[
                      Shadow(color: Color(0xB0000000), offset: Offset(2, 2)),
                    ],
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PreviewBody extends StatelessWidget {
  const _PreviewBody({
    required this.viewModel,
    required this.task,
  });

  final TaskViewModel viewModel;
  final LedgerTask task;

  @override
  Widget build(BuildContext context) {
    final LedgerValidationResult validation = LedgerBuilder.validate(task);
    final String preview = LedgerBuilder.buildPreview(task);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 800),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 30),
          children: <Widget>[
            _StatusPanel(task: task, validation: validation),
            const SizedBox(height: 10),
            PixelPanel(
              padding: const EdgeInsets.all(15),
              child: SelectableText(
                preview,
                style: pixelText(
                  size: 14,
                  height: 1.7,
                  weight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Expanded(
                  child: MinecraftButton(
                    title: '复制',
                    icon: Icons.copy_rounded,
                    height: 66,
                    compact: true,
                    color: MinecraftColors.grass,
                    enabled: validation.isValid,
                    onPressed: () => _copyLedger(context, task),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: MinecraftButton(
                    title: '分享',
                    icon: Icons.ios_share_rounded,
                    height: 66,
                    compact: true,
                    color: MinecraftColors.stoneDark,
                    enabled: validation.isValid,
                    onPressed: () => _shareLedger(context, task),
                  ),
                ),
              ],
            ),
            if (!validation.isValid) ...<Widget>[
              const SizedBox(height: 9),
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFDDD4),
                  border: Border.all(
                    color: MinecraftColors.danger,
                    width: 2,
                  ),
                ),
                child: Text(
                  '信息不完整，补全后才能复制或分享完整台账。',
                  style: pixelText(
                    size: 11,
                    color: MinecraftColors.dangerDark,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 10),
            MinecraftButton(
              title: '返回修正时间和签单信息',
              icon: Icons.edit_rounded,
              height: 62,
              compact: true,
              color: MinecraftColors.stoneDark,
              onPressed: () => Navigator.of(context).pop(),
            ),
            if (task.isWithdrawn) ...<Widget>[
              const SizedBox(height: 12),
              PixelPanel(
                fill: const Color(0xFFDFF4DA),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(
                      '本单已撤岗，可归档并开始下一单。',
                      style: pixelText(size: 13),
                    ),
                    const SizedBox(height: 10),
                    MinecraftButton(
                      title: '新建下一单',
                      icon: Icons.add_task_rounded,
                      height: 60,
                      compact: true,
                      color: MinecraftColors.grass,
                      onPressed: () => _startNext(context),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _copyLedger(BuildContext context, LedgerTask task) async {
    try {
      final String text = LedgerBuilder.build(task);
      await Clipboard.setData(ClipboardData(text: text));
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('台账文本已复制')),
      );
    } catch (error) {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('复制失败：$error')),
      );
    }
  }

  Future<void> _shareLedger(BuildContext context, LedgerTask task) async {
    try {
      final String text = LedgerBuilder.build(task);
      final RenderBox? box = context.findRenderObject() as RenderBox?;
      final Rect origin = box != null && box.hasSize
          ? box.localToGlobal(Offset.zero) & box.size
          : const Rect.fromLTWH(0, 0, 1, 1);
      await SharePlus.instance.share(
        ShareParams(
          text: text,
          subject: '机场安检台账',
          sharePositionOrigin: origin,
        ),
      );
    } catch (error) {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('分享失败：$error')),
      );
    }
  }

  Future<void> _startNext(BuildContext context) async {
    try {
      await viewModel.startNextTask();
      if (!context.mounted) {
        return;
      }
      Navigator.of(context).pop();
    } on TaskOperationException catch (error) {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    }
  }
}

class _StatusPanel extends StatelessWidget {
  const _StatusPanel({
    required this.task,
    required this.validation,
  });

  final LedgerTask task;
  final LedgerValidationResult validation;

  @override
  Widget build(BuildContext context) {
    final bool ok = validation.isValid;
    return PixelPanel(
      fill: ok ? const Color(0xFFDFF4DA) : const Color(0xFFFFDDD4),
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(
            ok ? Icons.verified_rounded : Icons.error_outline_rounded,
            color: ok ? MinecraftColors.grassDark : MinecraftColors.dangerDark,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  ok ? '时间与必填字段校验通过' : '固定模板校验尚未通过',
                  style: pixelText(size: 13),
                ),
                const SizedBox(height: 4),
                Text(
                  ok
                      ? (task.recognitionStatus == RecognitionStatus.pending
                            ? '签单仍为待识别，但不会阻塞撤岗和台账保存；可人工核对后复制。'
                            : '可复制或分享完整台账文本；正式使用前仍需人工终审。')
                      : validation.errors.join('；'),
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
    );
  }
}
