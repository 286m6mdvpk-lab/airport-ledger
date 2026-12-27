import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../models/task.dart';
import '../services/sound_effect_service.dart';
import '../theme/app_themes.dart';
import '../view_models/task_view_model.dart';
import '../widgets/top_toast.dart';
import '../widgets/stored_photo_image.dart';

class GroupSharePage extends StatefulWidget {
  const GroupSharePage({super.key, required this.viewModel});

  final TaskViewModel viewModel;

  @override
  State<GroupSharePage> createState() => _GroupSharePageState();
}

class _GroupSharePageState extends State<GroupSharePage> {
  Future<GroupShareSelection>? _future;
  final Set<int> _selectedPhotoIds = <int>{};
  bool _markSent = false;

  TaskViewModel get vm => widget.viewModel;

  @override
  void initState() {
    super.initState();
    _future = vm.prepareGroupShare();
    _future!
        .then((GroupShareSelection value) {
          if (mounted) {
            setState(() {
              _selectedPhotoIds
                ..clear()
                ..addAll(value.photos.map((TaskPhoto photo) => photo.id));
              _markSent = value.task.sentToGroup;
            });
          }
        })
        .catchError((Object error) {
          if (mounted) {
            TopToast.show(context, '台账准备失败：$error', error: true);
          }
        });
  }

  Future<void> _share(GroupShareSelection selection) async {
    final List<String> paths = selection.photos
        .where((TaskPhoto photo) => _selectedPhotoIds.contains(photo.id))
        .map((TaskPhoto photo) => photo.path)
        .toList(growable: false);
    final RenderBox? box = context.findRenderObject() as RenderBox?;
    final Rect? origin = box != null && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
    try {
      await vm.shareGateway.share(
        text: selection.text,
        imagePaths: paths,
        sharePositionOrigin: origin,
      );
      if (!mounted) {
        return;
      }
      final bool? sent = await showDialog<bool>(
        context: context,
        builder: (BuildContext context) {
          return AlertDialog(
            title: const Text('是否已发送？'),
            content: const Text('只有确认已发送后才标记“已发群”。'),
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
      await vm.markSentToGroup(sent == true);
      if (mounted && sent == true) {
        SoundEffectService.instance.playUnawaited(UiSoundEffect.wechatSent);
        TopToast.show(context, '已标记为已发群');
      }
    } catch (error) {
      if (mounted) {
        TopToast.show(context, '系统分享失败：$error', error: true);
      }
    }
  }

  Future<void> _fallback(GroupShareSelection selection) async {
    try {
      final List<String> paths = selection.photos
          .where((TaskPhoto photo) => _selectedPhotoIds.contains(photo.id))
          .map((TaskPhoto photo) => photo.path)
          .toList(growable: false);
      final bool copied = await vm.saveImagesToGalleryAndCopyLedger(
        selection: selection,
        paths: paths,
      );
      if (mounted) {
        SoundEffectService.instance.playUnawaited(UiSoundEffect.wechatSent);
        TopToast.show(
          context,
          kIsWeb
              ? copied
                    ? '所选图片已逐张下载，台账文字已复制'
                    : '所选图片已逐张下载，请手动选择文字复制'
              : copied
              ? '所选图片已保存到相册，台账文字已复制'
              : '所选图片已保存到相册，请手动选择文字复制',
        );
        if (!copied) {
          await showDialog<void>(
            context: context,
            builder: (BuildContext context) {
              return AlertDialog(
                title: const Text('点击复制台账文字'),
                content: SelectableText(selection.text),
                actions: <Widget>[
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('完成'),
                  ),
                ],
              );
            },
          );
        }
      }
    } catch (error) {
      if (mounted) {
        TopToast.show(context, '兜底保存失败：$error', error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppThemeSpec spec = AppThemeScope.of(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('发微信群 · 照片确认')),
      body: ThemeBackdrop(
        spec: spec,
        scene: ThemeScene.world,
        child: FutureBuilder<GroupShareSelection>(
          future: _future,
          builder:
              (
                BuildContext context,
                AsyncSnapshot<GroupShareSelection> snapshot,
              ) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(child: Text('无法准备发送内容：${snapshot.error}'));
                }
                final GroupShareSelection selection = snapshot.data!;
                if (selection.photos.isEmpty) {
                  return ListView(
                    padding: const EdgeInsets.all(16),
                    children: <Widget>[
                      if (selection.task.photosCleared)
                        const Card(
                          child: Padding(
                            padding: EdgeInsets.all(14),
                            child: Text(
                              '签单照片已清理',
                              style: TextStyle(
                                color: Color(0xFFEF6C00),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      _ledgerPreview(selection),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: () => _share(selection),
                        icon: const Icon(Icons.send),
                        label: const Text('仅发送台账文字'),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: () => _fallback(selection),
                        icon: const Icon(Icons.save_alt),
                        label: const Text('复制台账文字（无照片可保存）'),
                      ),
                    ],
                  );
                }
                return Column(
                  children: <Widget>[
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 18),
                        children: <Widget>[
                          _ledgerPreview(selection),
                          const SizedBox(height: 10),
                          Row(
                            children: <Widget>[
                              const Expanded(
                                child: Text(
                                  '勾选本次要发送的照片',
                                  style: TextStyle(fontWeight: FontWeight.w800),
                                ),
                              ),
                              TextButton(
                                onPressed: () {
                                  setState(() {
                                    _selectedPhotoIds
                                      ..clear()
                                      ..addAll(
                                        selection.photos.map(
                                          (TaskPhoto photo) => photo.id,
                                        ),
                                      );
                                  });
                                },
                                child: const Text('全选'),
                              ),
                              TextButton(
                                onPressed: () => setState(() => _selectedPhotoIds.clear()),
                                child: const Text('全不选'),
                              ),
                            ],
                          ),
                          for (final TaskPhoto photo in selection.photos)
                            _PhotoChoice(
                              photo: photo,
                              selected: _selectedPhotoIds.contains(photo.id),
                              onChanged: (bool selected) {
                                setState(() {
                                  if (selected) {
                                    _selectedPhotoIds.add(photo.id);
                                  } else {
                                    _selectedPhotoIds.remove(photo.id);
                                  }
                                });
                              },
                            ),
                          CheckboxListTile(
                            value: _markSent,
                            onChanged: (bool? value) {
                              final bool next = value ?? false;
                              setState(() => _markSent = next);
                              vm.markSentToGroup(next);
                            },
                            title: const Text('标记为已发群'),
                            subtitle: const Text('可手动补标或取消'),
                            controlAffinity: ListTileControlAffinity.leading,
                          ),
                        ],
                      ),
                    ),
                    SafeArea(
                      top: false,
                      minimum: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: OutlinedButton.icon(
                              key: const Key('group-share-fallback'),
                              onPressed: () => _fallback(selection),
                              icon: const Icon(Icons.save_alt),
                              label: Text(
                                kIsWeb ? '下载图片并复制兜底' : '存相册并复制兜底',
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: FilledButton.icon(
                              key: const Key('group-share-confirm'),
                              onPressed: () => _share(selection),
                              icon: const Icon(Icons.send),
                              label: const Text('分享所选图片'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
        ),
      ),
    );
  }

  Widget _ledgerPreview(GroupShareSelection selection) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              selection.clipboardCopied ? '已自动复制最新台账文字' : '剪贴板受限，请选择下方文字后点击复制',
              style: const TextStyle(
                color: Color(0xFF2E7D32),
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 7),
            SelectableText(
              selection.text,
              key: const Key('group-ledger-text'),
              style: const TextStyle(fontSize: 13, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }
}

class _PhotoChoice extends StatelessWidget {
  const _PhotoChoice({
    required this.photo,
    required this.selected,
    required this.onChanged,
  });

  final TaskPhoto photo;
  final bool selected;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final String kindLabel = switch (photo.kind) {
      PhotoKind.sign => '签单',
      PhotoKind.luggage => '行李',
      PhotoKind.battery => '锂电池',
    };
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: CheckboxListTile(
        value: selected,
        onChanged: (bool? value) => onChanged(value ?? false),
        secondary: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: StoredPhotoImage(
            path: photo.path,
            width: 64,
            height: 52,
            fit: BoxFit.cover,
          ),
        ),
        title: Text('$kindLabel照片'),
        subtitle: const Text('取消勾选仅移出本次发送，不删除本地原图'),
      ),
    );
  }
}
