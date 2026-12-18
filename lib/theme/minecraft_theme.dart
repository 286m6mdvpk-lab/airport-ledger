import 'package:material_ui/material_ui.dart';

import '../services/sound_effect_service.dart';

class MinecraftColors {
  const MinecraftColors._();

  static const Color skyTop = Color(0xFF72C4F6);
  static const Color skyBottom = Color(0xFFD8F3FF);
  static const Color cloud = Color(0xFFF8FDFF);
  static const Color cloudShade = Color(0xFFD8EEF7);
  static const Color grass = Color(0xFF5DAE43);
  static const Color grassLight = Color(0xFF86D45D);
  static const Color grassDark = Color(0xFF3E7D2E);
  static const Color dirt = Color(0xFF8A5A2B);
  static const Color dirtLight = Color(0xFFA8713C);
  static const Color dirtDark = Color(0xFF633D1D);
  static const Color stone = Color(0xFF8B9096);
  static const Color stoneLight = Color(0xFFB8BDC2);
  static const Color stoneDark = Color(0xFF555B61);
  static const Color panel = Color(0xFFFFF4D7);
  static const Color panelAlt = Color(0xFFF2E4BF);
  static const Color border = Color(0xFF2F2A24);
  static const Color text = Color(0xFF2D2924);
  static const Color textSoft = Color(0xFF5D554A);
  static const Color gold = Color(0xFFE0A72D);
  static const Color goldDark = Color(0xFF9A6A00);
  static const Color cyan = Color(0xFF16A9DF);
  static const Color danger = Color(0xFFB74636);
  static const Color dangerDark = Color(0xFF74291F);
  static const Color white = Color(0xFFFFFFFF);
}

TextStyle pixelText({
  double size = 14,
  Color color = MinecraftColors.text,
  FontWeight weight = FontWeight.w800,
  double? height,
}) {
  return TextStyle(
    fontFamily: 'monospace',
    fontSize: size,
    color: color,
    fontWeight: weight,
    height: height,
    letterSpacing: 0.2,
    fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
  );
}

class MinecraftBackdropPainter extends CustomPainter {
  const MinecraftBackdropPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final Rect skyRect = Rect.fromLTWH(0, 0, size.width, size.height * 0.52);
    final Paint skyPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          MinecraftColors.skyTop,
          MinecraftColors.skyBottom,
        ],
      ).createShader(skyRect);
    canvas.drawRect(skyRect, skyPaint);
    canvas.drawRect(
      Rect.fromLTWH(
        0,
        size.height * 0.52,
        size.width,
        size.height * 0.48,
      ),
      Paint()..color = const Color(0xFFEAF6E2),
    );

    // Pixel clouds fixed near the top edge.
    final Paint cloudPaint = Paint()..color = MinecraftColors.cloud;
    final Paint shadePaint = Paint()..color = MinecraftColors.cloudShade.withValues(alpha: 0.75);
    void cloud(double left, double top, double scale) {
      final List<Rect> blocks = <Rect>[
        Rect.fromLTWH(left + 28 * scale, top, 66 * scale, 18 * scale),
        Rect.fromLTWH(left, top + 18 * scale, 132 * scale, 22 * scale),
        Rect.fromLTWH(left + 94 * scale, top + 8 * scale, 40 * scale, 18 * scale),
      ];
      for (final Rect block in blocks) {
        canvas.drawRect(block, cloudPaint);
      }
      canvas.drawRect(
        Rect.fromLTWH(
          left + 14 * scale,
          top + 39 * scale,
          110 * scale,
          5 * scale,
        ),
        shadePaint,
      );
    }

    cloud(size.width * 0.04, 18, 0.72);
    cloud(size.width * 0.72, 42, 0.9);
    cloud(size.width * 0.43, 72, 0.5);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class MinecraftBackdrop extends StatelessWidget {
  const MinecraftBackdrop({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: const MinecraftBackdropPainter(),
      child: child,
    );
  }
}

class MinecraftGroundPainter extends CustomPainter {
  const MinecraftGroundPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const double tile = 24;
    final Paint dirtPaint = Paint()..color = MinecraftColors.dirt;
    final Paint dirtLightPaint = Paint()..color = MinecraftColors.dirtLight;
    final Paint dirtDarkPaint = Paint()..color = MinecraftColors.dirtDark;
    canvas.drawRect(Offset.zero & size, dirtPaint);

    for (double y = 14; y < size.height; y += tile) {
      for (double x = 0; x < size.width; x += tile) {
        final int ix = (x / tile).round();
        final int iy = (y / tile).round();
        final int pattern = (ix * 7 + iy * 11) % 6;
        final Rect block = Rect.fromLTWH(x + 3, y + 3, 8, 6);
        final Rect block2 = Rect.fromLTWH(x + 14, y + 11, 5, 5);
        if (pattern == 0 || pattern == 3) {
          canvas.drawRect(block, dirtLightPaint);
          canvas.drawRect(block2, dirtDarkPaint);
        } else if (pattern == 1 || pattern == 4) {
          canvas.drawRect(block, dirtDarkPaint);
          canvas.drawRect(block2, dirtLightPaint);
        }
      }
    }

    final Paint grassPaint = Paint()..color = MinecraftColors.grass;
    final Paint grassLightPaint = Paint()..color = MinecraftColors.grassLight;
    final Paint grassDarkPaint = Paint()..color = MinecraftColors.grassDark;
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, 14), grassPaint);
    for (double x = 0; x < size.width; x += 16) {
      final int index = (x / 16).round();
      canvas.drawRect(
        Rect.fromLTWH(x, 0, 8, 5),
        index.isEven ? grassLightPaint : grassDarkPaint,
      );
      if (index % 3 == 0) {
        canvas.drawRect(
          Rect.fromLTWH(x + 4, 14, 7, 6),
          grassDarkPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class PixelPanel extends StatelessWidget {
  const PixelPanel({
    super.key,
    required this.child,
    this.fill = MinecraftColors.panel,
    this.padding = const EdgeInsets.all(14),
  });

  final Widget child;
  final Color fill;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _PixelPanelPainter(fill),
      child: Padding(
        padding: padding,
        child: child,
      ),
    );
  }
}

class _PixelPanelPainter extends CustomPainter {
  const _PixelPanelPainter(this.fill);

  final Color fill;

  @override
  void paint(Canvas canvas, Size size) {
    const double shadowOffset = 4;
    final Rect shadow = Rect.fromLTWH(
      0,
      shadowOffset,
      size.width,
      size.height - shadowOffset,
    );
    canvas.drawRect(
      shadow,
      Paint()..color = MinecraftColors.border.withValues(alpha: 0.55),
    );
    final Rect body = Rect.fromLTWH(0, 0, size.width, size.height - shadowOffset);
    canvas.drawRect(body, Paint()..color = MinecraftColors.border);
    final Rect inner = body.deflate(3);
    canvas.drawRect(inner, Paint()..color = fill);
    canvas.drawRect(
      Rect.fromLTWH(inner.left, inner.top, inner.width, 3),
      Paint()..color = Colors.white.withValues(alpha: 0.55),
    );
    canvas.drawRect(
      Rect.fromLTWH(inner.left, inner.top, 3, inner.height),
      Paint()..color = Colors.white.withValues(alpha: 0.38),
    );
    canvas.drawRect(
      Rect.fromLTWH(inner.left, inner.bottom - 3, inner.width, 3),
      Paint()..color = Colors.black.withValues(alpha: 0.16),
    );
  }

  @override
  bool shouldRepaint(covariant _PixelPanelPainter oldDelegate) {
    return oldDelegate.fill != fill;
  }
}

class MinecraftButton extends StatefulWidget {
  const MinecraftButton({
    super.key,
    required this.title,
    required this.onPressed,
    this.icon,
    this.subtitle,
    this.color = MinecraftColors.grass,
    this.height = 112,
    this.compact = false,
    this.enabled = true,
    this.soundEffect = UiSoundEffect.tap,
  });

  final String title;
  final VoidCallback? onPressed;
  final IconData? icon;
  final String? subtitle;
  final Color color;
  final double height;
  final bool compact;
  final bool enabled;
  final UiSoundEffect soundEffect;

  @override
  State<MinecraftButton> createState() => _MinecraftButtonState();
}

class _MinecraftButtonState extends State<MinecraftButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final bool enabled = widget.enabled && widget.onPressed != null;
    final Color fill = enabled ? widget.color : MinecraftColors.stone.withValues(alpha: 0.62);
    final Color foreground = enabled
        ? MinecraftColors.white
        : MinecraftColors.white.withValues(alpha: 0.72);

    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.subtitle == null ? widget.title : '${widget.title}，${widget.subtitle}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: enabled
            ? (_) {
                SoundEffectService.instance.playUnawaited(widget.soundEffect);
                setState(() => _pressed = true);
              }
            : null,
        onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
        onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
        onTap: enabled ? widget.onPressed : null,
        onLongPress: enabled ? widget.onPressed : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 70),
          height: widget.height,
          transform: Matrix4.translationValues(0, _pressed ? 3 : 0, 0),
          child: CustomPaint(
            painter: _PixelButtonPainter(fill),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: widget.compact ? 8 : 12,
                vertical: widget.compact
                    ? 6
                    : widget.height <= 72
                    ? 4
                    : 10,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  if (widget.icon != null) ...<Widget>[
                    Icon(
                      widget.icon,
                      color: foreground,
                      size: widget.compact ? 18 : 22,
                    ),
                    SizedBox(height: widget.compact ? 2 : 3),
                  ],
                  Text(
                    widget.title,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style:
                        pixelText(
                          size: widget.compact ? 11 : 16,
                          color: foreground,
                        ).copyWith(
                          shadows: const <Shadow>[
                            Shadow(
                              color: Color(0x88000000),
                              offset: Offset(1, 2),
                            ),
                          ],
                        ),
                  ),
                  if (widget.subtitle != null) ...<Widget>[
                    SizedBox(height: widget.compact ? 2 : 3),
                    Text(
                      widget.subtitle!,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: pixelText(
                        size: widget.compact ? 9 : 10.5,
                        color: foreground.withValues(alpha: 0.88),
                        weight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PixelButtonPainter extends CustomPainter {
  const _PixelButtonPainter(this.fill);

  final Color fill;

  @override
  void paint(Canvas canvas, Size size) {
    const double depth = 6;
    final Rect shadow = Rect.fromLTWH(0, depth, size.width, size.height - depth);
    canvas.drawRect(
      shadow,
      Paint()..color = MinecraftColors.border.withValues(alpha: 0.72),
    );
    final Rect body = Rect.fromLTWH(0, 0, size.width, size.height - depth);
    canvas.drawRect(body, Paint()..color = MinecraftColors.border);
    final Rect inner = body.deflate(3);
    canvas.drawRect(inner, Paint()..color = fill);
    canvas.drawRect(
      Rect.fromLTWH(inner.left, inner.top, inner.width, 4),
      Paint()..color = Colors.white.withValues(alpha: 0.28),
    );
    canvas.drawRect(
      Rect.fromLTWH(inner.left, inner.top, 4, inner.height),
      Paint()..color = Colors.white.withValues(alpha: 0.20),
    );
    canvas.drawRect(
      Rect.fromLTWH(inner.left, inner.bottom - 5, inner.width, 5),
      Paint()..color = Colors.black.withValues(alpha: 0.25),
    );
    canvas.drawRect(
      Rect.fromLTWH(inner.right - 5, inner.top, 5, inner.height),
      Paint()..color = Colors.black.withValues(alpha: 0.18),
    );
  }

  @override
  bool shouldRepaint(covariant _PixelButtonPainter oldDelegate) {
    return oldDelegate.fill != fill;
  }
}
