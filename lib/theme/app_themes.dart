import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AppThemeId { rose, sanrio, spiderverse, eldenRing, minecraft }

enum ThemeScene { general, teaching, pdf, world }

class AppThemeSpec {
  const AppThemeSpec({
    required this.id,
    required this.label,
    required this.description,
    required this.glyph,
    required this.brightness,
    required this.backgroundTop,
    required this.backgroundBottom,
    required this.surface,
    required this.surfaceAlt,
    required this.primary,
    required this.secondary,
    required this.accent,
    required this.text,
    required this.muted,
    required this.border,
    required this.success,
    required this.warning,
    required this.danger,
    required this.cardRadius,
    required this.borderWidth,
    required this.shadowOffset,
    required this.assetId,
  });

  final AppThemeId id;
  final String label;
  final String description;
  final String glyph;
  final Brightness brightness;
  final Color backgroundTop;
  final Color backgroundBottom;
  final Color surface;
  final Color surfaceAlt;
  final Color primary;
  final Color secondary;
  final Color accent;
  final Color text;
  final Color muted;
  final Color border;
  final Color success;
  final Color warning;
  final Color danger;
  final double cardRadius;
  final double borderWidth;
  final double shadowOffset;
  final String assetId;

  static const AppThemeSpec rose = AppThemeSpec(
    id: AppThemeId.rose,
    label: '玫瑰红与白色',
    description: '极简暖白、玫瑰红线框与绯红几何条带',
    glyph: '✦',
    brightness: Brightness.light,
    backgroundTop: Color(0xFFFFFBF8),
    backgroundBottom: Color(0xFFF8E9EC),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFFFF3F5),
    primary: Color(0xFFB9183F),
    secondary: Color(0xFFFFD7DF),
    accent: Color(0xFFE6496C),
    text: Color(0xFF271A1D),
    muted: Color(0xFF79666A),
    border: Color(0xFFD94867),
    success: Color(0xFF277A45),
    warning: Color(0xFFB86B00),
    danger: Color(0xFF9F1230),
    cardRadius: 8,
    borderWidth: 1.3,
    shadowOffset: 2,
    assetId: 'rose',
  );

  static const AppThemeSpec sanrio = AppThemeSpec(
    id: AppThemeId.sanrio,
    label: '三丽鸥风',
    description: '粉蓝奶黄、蝴蝶结、草莓、星星与糖果',
    glyph: '🎀',
    brightness: Brightness.light,
    backgroundTop: Color(0xFFFFF7DC),
    backgroundBottom: Color(0xFFDFF5FF),
    surface: Color(0xFFFFFEFC),
    surfaceAlt: Color(0xFFFFEFF7),
    primary: Color(0xFFE84C88),
    secondary: Color(0xFF7BCBEA),
    accent: Color(0xFFFFC95A),
    text: Color(0xFF45313A),
    muted: Color(0xFF7B6570),
    border: Color(0xFFF5A8C8),
    success: Color(0xFF3D9B71),
    warning: Color(0xFFD17A24),
    danger: Color(0xFFD33B61),
    cardRadius: 24,
    borderWidth: 2,
    shadowOffset: 5,
    assetId: 'sanrio',
  );

  static const AppThemeSpec spiderverse = AppThemeSpec(
    id: AppThemeId.spiderverse,
    label: '蜘蛛侠：纵横宇宙',
    description: '漫画分镜、粗黑描边、半调网点与错位投影',
    glyph: '🕸',
    brightness: Brightness.light,
    backgroundTop: Color(0xFFF7F2E9),
    backgroundBottom: Color(0xFFDDE8F3),
    surface: Color(0xFFFFFEF8),
    surfaceAlt: Color(0xFFE2F2FF),
    primary: Color(0xFF1768D5),
    secondary: Color(0xFFEB2F64),
    accent: Color(0xFF36D6E7),
    text: Color(0xFF11151C),
    muted: Color(0xFF4B5663),
    border: Color(0xFF090B0F),
    success: Color(0xFF147A54),
    warning: Color(0xFFD56A00),
    danger: Color(0xFFC3194D),
    cardRadius: 3,
    borderWidth: 3,
    shadowOffset: 6,
    assetId: 'spiderverse',
  );

  static const AppThemeSpec eldenRing = AppThemeSpec(
    id: AppThemeId.eldenRing,
    label: '艾尔登法环',
    description: '王城暗金、圣光树影、学院月夜与赐福徽记',
    glyph: '✦',
    brightness: Brightness.dark,
    backgroundTop: Color(0xFF12151D),
    backgroundBottom: Color(0xFF27261F),
    surface: Color(0xFF24262B),
    surfaceAlt: Color(0xFF343127),
    primary: Color(0xFFD0AA55),
    secondary: Color(0xFF8A78C8),
    accent: Color(0xFFE7D6A2),
    text: Color(0xFFF5F0DF),
    muted: Color(0xFFC7BEA8),
    border: Color(0xFFAB8A48),
    success: Color(0xFF7EBB72),
    warning: Color(0xFFE1B047),
    danger: Color(0xFFE06A52),
    cardRadius: 5,
    borderWidth: 2.2,
    shadowOffset: 4,
    assetId: 'elden',
  );

  static const AppThemeSpec minecraft = AppThemeSpec(
    id: AppThemeId.minecraft,
    label: 'Minecraft',
    description: '方块云、草方块、装备升级与像素边框',
    glyph: '⛏',
    brightness: Brightness.light,
    backgroundTop: Color(0xFF78C8F5),
    backgroundBottom: Color(0xFFE5F6FF),
    surface: Color(0xFFFFF3D6),
    surfaceAlt: Color(0xFFE8D8AF),
    primary: Color(0xFF3F872E),
    secondary: Color(0xFF8B9298),
    accent: Color(0xFFC6912D),
    text: Color(0xFF2A251E),
    muted: Color(0xFF62594E),
    border: Color(0xFF2B2721),
    success: Color(0xFF3F872E),
    warning: Color(0xFFD18B16),
    danger: Color(0xFF9E3124),
    cardRadius: 0,
    borderWidth: 3,
    shadowOffset: 5,
    assetId: 'minecraft',
  );

  static const List<AppThemeSpec> all = <AppThemeSpec>[
    rose,
    sanrio,
    spiderverse,
    eldenRing,
    minecraft,
  ];

  static AppThemeSpec fromId(AppThemeId id) {
    return all.firstWhere((AppThemeSpec item) => item.id == id);
  }
}

abstract interface class ThemePreferenceStore {
  Future<String?> read(String key);

  Future<void> write(String key, String value);
}

class SharedPreferencesThemeStore implements ThemePreferenceStore {
  const SharedPreferencesThemeStore();

  @override
  Future<String?> read(String key) async {
    return (await SharedPreferences.getInstance()).getString(key);
  }

  @override
  Future<void> write(String key, String value) async {
    await (await SharedPreferences.getInstance()).setString(key, value);
  }
}

class ThemeController extends ChangeNotifier {
  ThemeController({ThemePreferenceStore? store})
    : _store = store ?? const SharedPreferencesThemeStore();

  static const String themeKey = 'phase2_theme';
  static const String soundKey = 'phase2_sound_enabled';
  static const String hapticKey = 'phase2_haptic_enabled';

  final ThemePreferenceStore _store;
  AppThemeId _themeId = AppThemeId.rose;
  bool _soundEnabled = true;
  bool _hapticsEnabled = true;

  AppThemeId get themeId => _themeId;
  AppThemeSpec get theme => AppThemeSpec.fromId(_themeId);
  bool get soundEnabled => _soundEnabled;
  bool get hapticsEnabled => _hapticsEnabled;

  Future<void> load() async {
    final String? storedTheme = await _store.read(themeKey);
    _themeId = AppThemeId.values.firstWhere(
      (AppThemeId value) => value.name == storedTheme,
      orElse: () => AppThemeId.rose,
    );
    _soundEnabled = (await _store.read(soundKey)) != 'false';
    _hapticsEnabled = (await _store.read(hapticKey)) != 'false';
    notifyListeners();
  }

  Future<void> setTheme(AppThemeId value) async {
    if (_themeId == value) {
      return;
    }
    _themeId = value;
    await _store.write(themeKey, value.name);
    notifyListeners();
  }

  Future<void> setSoundEnabled(bool value) async {
    if (_soundEnabled == value) {
      return;
    }
    _soundEnabled = value;
    await _store.write(soundKey, value.toString());
    notifyListeners();
  }

  Future<void> setHapticsEnabled(bool value) async {
    if (_hapticsEnabled == value) {
      return;
    }
    _hapticsEnabled = value;
    await _store.write(hapticKey, value.toString());
    notifyListeners();
  }
}

class AppThemeScope extends InheritedNotifier<ThemeController> {
  const AppThemeScope({
    super.key,
    required ThemeController controller,
    required super.child,
  }) : super(notifier: controller);

  ThemeController? get controller => notifier;

  static AppThemeSpec of(BuildContext context) {
    final AppThemeScope? scope = context.dependOnInheritedWidgetOfExactType<AppThemeScope>();
    return scope?.notifier?.theme ?? AppThemeSpec.rose;
  }

  static ThemeController? controllerOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<AppThemeScope>()?.notifier;
  }
}

ThemeData buildAppThemeData(AppThemeSpec spec) {
  final ColorScheme scheme =
      ColorScheme.fromSeed(
        seedColor: spec.primary,
        brightness: spec.brightness,
      ).copyWith(
        primary: spec.primary,
        onPrimary: spec.brightness == Brightness.dark ? const Color(0xFF17130D) : Colors.white,
        secondary: spec.secondary,
        surface: spec.surface,
        onSurface: spec.text,
        error: spec.danger,
      );
  final BorderRadius radius = BorderRadius.circular(spec.cardRadius);
  return ThemeData(
    useMaterial3: true,
    brightness: spec.brightness,
    colorScheme: scheme,
    fontFamily: spec.id == AppThemeId.minecraft ? 'monospace' : null,
    scaffoldBackgroundColor: spec.backgroundBottom,
    appBarTheme: AppBarTheme(
      centerTitle: false,
      backgroundColor: spec.surface,
      foregroundColor: spec.text,
      elevation: 0,
      scrolledUnderElevation: 1,
      titleTextStyle: TextStyle(
        color: spec.text,
        fontSize: 20,
        fontWeight: FontWeight.w800,
        fontFamily: spec.id == AppThemeId.minecraft ? 'monospace' : null,
      ),
    ),
    cardTheme: CardThemeData(
      color: spec.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: spec.border, width: spec.borderWidth),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: spec.primary,
        foregroundColor: scheme.onPrimary,
        shape: RoundedRectangleBorder(borderRadius: radius),
        textStyle: const TextStyle(fontWeight: FontWeight.w800),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: spec.primary,
        side: BorderSide(color: spec.border, width: spec.borderWidth),
        shape: RoundedRectangleBorder(borderRadius: radius),
        textStyle: const TextStyle(fontWeight: FontWeight.w800),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: spec.primary,
        textStyle: const TextStyle(fontWeight: FontWeight.w800),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: spec.surface,
      labelStyle: TextStyle(color: spec.muted),
      hintStyle: TextStyle(color: spec.muted),
      prefixIconColor: spec.primary,
      border: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: spec.border, width: spec.borderWidth),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: spec.border, width: spec.borderWidth),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: spec.accent, width: 2.4),
      ),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 12,
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      side: BorderSide(color: spec.border, width: 2),
      fillColor: WidgetStateProperty.resolveWith<Color?>(
        (Set<WidgetState> states) => states.contains(WidgetState.selected) ? spec.primary : null,
      ),
      checkColor: WidgetStatePropertyAll<Color>(
        spec.brightness == Brightness.dark ? Colors.black : Colors.white,
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: spec.surface,
      shape: RoundedRectangleBorder(borderRadius: radius),
      titleTextStyle: TextStyle(
        color: spec.text,
        fontSize: 19,
        fontWeight: FontWeight.w800,
      ),
      contentTextStyle: TextStyle(color: spec.text),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: spec.surface,
      modalBackgroundColor: spec.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(spec.cardRadius)),
      ),
    ),
    dividerTheme: DividerThemeData(color: spec.border.withValues(alpha: 0.35)),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: spec.text,
      contentTextStyle: TextStyle(
        color: spec.brightness == Brightness.dark ? const Color(0xFF111111) : Colors.white,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

class ThemeBackdrop extends StatelessWidget {
  const ThemeBackdrop({
    super.key,
    required this.spec,
    required this.child,
    this.scene = ThemeScene.general,
  });

  final AppThemeSpec spec;
  final Widget child;
  final ThemeScene scene;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: ThemeBackdropPainter(spec: spec, scene: scene),
      child: child,
    );
  }
}

class ThemeBackdropPainter extends CustomPainter {
  const ThemeBackdropPainter({required this.spec, required this.scene});

  final AppThemeSpec spec;
  final ThemeScene scene;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect rect = Offset.zero & size;
    Color top = spec.backgroundTop;
    Color bottom = spec.backgroundBottom;
    if (spec.id == AppThemeId.eldenRing && scene == ThemeScene.teaching) {
      top = const Color(0xFF141A3B);
      bottom = const Color(0xFF332A57);
    } else if (spec.id == AppThemeId.eldenRing && scene == ThemeScene.pdf) {
      top = const Color(0xFF26352C);
      bottom = const Color(0xFF101914);
    } else if (spec.id == AppThemeId.spiderverse && scene == ThemeScene.pdf) {
      top = const Color(0xFF111827);
      bottom = const Color(0xFF25203A);
    } else if (spec.id == AppThemeId.eldenRing && scene == ThemeScene.world) {
      top = const Color(0xFF37463D);
      bottom = const Color(0xFF1A2420);
    }
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[top, bottom],
        ).createShader(rect),
    );
    switch (spec.id) {
      case AppThemeId.rose:
        _paintRose(canvas, size);
      case AppThemeId.sanrio:
        _paintSanrio(canvas, size);
      case AppThemeId.spiderverse:
        _paintSpider(canvas, size);
      case AppThemeId.eldenRing:
        _paintElden(canvas, size);
      case AppThemeId.minecraft:
        _paintMinecraft(canvas, size);
    }
  }

  void _paintRose(Canvas canvas, Size size) {
    final Paint pale = Paint()..color = const Color(0x22D94867);
    final Path band = Path()
      ..moveTo(size.width * 0.68, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height * 0.48)
      ..lineTo(size.width * 0.88, size.height * 0.38)
      ..close();
    canvas.drawPath(band, pale);
    final Paint line = Paint()
      ..color = const Color(0x16B9183F)
      ..strokeWidth = 1;
    for (double x = -size.height; x < size.width; x += 54) {
      canvas.drawLine(
        Offset(x, size.height),
        Offset(x + size.height, 0),
        line,
      );
    }
    canvas.drawRect(
      Rect.fromLTWH(0, 0, 8, size.height),
      Paint()..color = const Color(0x55B9183F),
    );
  }

  void _paintSanrio(Canvas canvas, Size size) {
    final Paint cloud = Paint()..color = const Color(0xAAFFFFFF);
    void cloudAt(double x, double y, double s) {
      canvas.drawCircle(Offset(x, y), 24 * s, cloud);
      canvas.drawCircle(Offset(x + 26 * s, y - 10 * s), 30 * s, cloud);
      canvas.drawCircle(Offset(x + 58 * s, y), 22 * s, cloud);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x - 20 * s, y, 100 * s, 25 * s),
          Radius.circular(14 * s),
        ),
        cloud,
      );
    }

    cloudAt(size.width * 0.04, 34, 0.7);
    cloudAt(size.width * 0.68, 58, 0.85);
    final Paint candy = Paint()..color = const Color(0x2289D7F0);
    for (double x = -40; x < size.width + 40; x += 42) {
      canvas.save();
      canvas.translate(x, size.height - 28);
      canvas.rotate(-0.55);
      canvas.drawRect(const Rect.fromLTWH(0, -28, 16, 88), candy);
      canvas.restore();
    }
    _drawGlyph(canvas, '🎀', Offset(size.width - 54, 38), 28);
    _drawGlyph(canvas, '⭐', Offset(38, size.height * 0.22), 22);
    _drawGlyph(canvas, '🍓', Offset(size.width - 40, size.height * 0.42), 22);
  }

  void _paintSpider(Canvas canvas, Size size) {
    final Path panel = Path()
      ..moveTo(size.width * 0.56, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height * 0.46)
      ..close();
    canvas.drawPath(panel, Paint()..color = const Color(0x1854C7F0));
    final Path magenta = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width * 0.23, 0)
      ..lineTo(0, size.height * 0.28)
      ..close();
    canvas.drawPath(magenta, Paint()..color = const Color(0x20EB2F64));
    final Paint dots = Paint()..color = const Color(0x26000000);
    for (double y = 18; y < 150; y += 13) {
      for (double x = size.width - 160; x < size.width; x += 13) {
        final double radius = 1.5 + 2.2 * (y / 150);
        canvas.drawCircle(Offset(x, y), radius, dots);
      }
    }
    final Paint web = Paint()
      ..color = const Color(0x33000000)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final Offset origin = Offset(12, size.height - 12);
    for (double angle = -1.5; angle <= -0.1; angle += 0.32) {
      canvas.drawLine(
        origin,
        origin + Offset(math.cos(angle), math.sin(angle)) * 180,
        web,
      );
    }
    for (double radius = 45; radius <= 160; radius += 38) {
      canvas.drawArc(
        Rect.fromCircle(center: origin, radius: radius),
        -1.5,
        1.4,
        false,
        web,
      );
    }
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, 5),
      Paint()..color = const Color(0xFF11151C),
    );
  }

  void _paintElden(Canvas canvas, Size size) {
    if (scene == ThemeScene.teaching) {
      final Rect moon = Rect.fromCircle(
        center: Offset(size.width * 0.78, 125),
        radius: 78,
      );
      canvas.drawCircle(
        moon.center,
        moon.width / 2,
        Paint()..color = const Color(0x225E79C9),
      );
      canvas.drawCircle(
        moon.center,
        moon.width / 2 - 12,
        Paint()..color = const Color(0x336F82D8),
      );
      final Paint arch = Paint()
        ..color = const Color(0x337B73A8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5;
      for (double x = -20; x < size.width; x += 120) {
        canvas.drawArc(
          Rect.fromLTWH(x, 110, 80, 170),
          math.pi,
          math.pi,
          false,
          arch,
        );
        canvas.drawLine(Offset(x, 190), Offset(x, size.height), arch);
        canvas.drawLine(
          Offset(x + 80, 190),
          Offset(x + 80, size.height),
          arch,
        );
      }
      final Offset center = Offset(size.width * 0.5, size.height * 0.74);
      for (double r = 55; r <= 160; r += 35) {
        canvas.drawCircle(
          center,
          r,
          Paint()
            ..color = const Color(0x226A8CFF)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4,
        );
      }
      return;
    }
    if (scene == ThemeScene.pdf) {
      final Paint fog = Paint()..color = const Color(0x184C7058);
      canvas.drawOval(
        Rect.fromLTWH(-80, size.height - 190, size.width + 160, 220),
        fog,
      );
      canvas.drawRect(
        Rect.fromLTWH(12, 12, size.width - 24, size.height - 24),
        Paint()
          ..color = const Color(0x55B99650)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      return;
    }
    if (scene == ThemeScene.world) {
      final Paint fog = Paint()..color = const Color(0x224D7963);
      canvas.drawOval(
        Rect.fromLTWH(-70, size.height - 210, size.width + 140, 250),
        fog,
      );
      final Paint grass = Paint()..color = const Color(0x333F6A4D);
      canvas.drawRect(
        Rect.fromLTWH(0, size.height - 46, size.width, 46),
        grass,
      );
      final Paint rock = Paint()..color = const Color(0x553C4541);
      for (double x = 18; x < size.width; x += 130) {
        canvas.drawOval(
          Rect.fromLTWH(x, size.height - 86, 72, 48),
          rock,
        );
      }
      canvas.drawCircle(
        Offset(size.width * 0.78, size.height * 0.24),
        28,
        Paint()..color = const Color(0x33E5CE86),
      );
      return;
    }
    final Paint glow = Paint()..color = const Color(0x22E8C66B);
    canvas.drawCircle(
      Offset(size.width * 0.72, size.height * 0.18),
      size.width * 0.24,
      glow,
    );
    final Paint tree = Paint()
      ..color = const Color(0x37D8B862)
      ..strokeWidth = 4;
    final double base = size.width * 0.72;
    canvas.drawLine(
      Offset(base, size.height * 0.65),
      Offset(base, size.height * 0.23),
      tree,
    );
    for (int i = 0; i < 8; i += 1) {
      final double y = size.height * (0.27 + i * 0.045);
      final double spread = 74 - i * 5;
      canvas.drawLine(
        Offset(base, y),
        Offset(base - spread, y - 34),
        tree,
      );
      canvas.drawLine(
        Offset(base, y),
        Offset(base + spread, y - 38),
        tree,
      );
    }
    final Paint skyline = Paint()..color = const Color(0x55101117);
    for (double x = 0; x < size.width; x += 58) {
      final double h = 40 + (x.round() % 70);
      canvas.drawRect(
        Rect.fromLTWH(x, size.height - h, 42, h),
        skyline,
      );
    }
  }

  void _paintMinecraft(Canvas canvas, Size size) {
    final Paint cloud = Paint()..color = const Color(0xEEFFFFFF);
    void blockCloud(double left, double top, double scale) {
      final List<Rect> blocks = <Rect>[
        Rect.fromLTWH(left + 28 * scale, top, 72 * scale, 18 * scale),
        Rect.fromLTWH(left, top + 18 * scale, 140 * scale, 22 * scale),
        Rect.fromLTWH(left + 96 * scale, top + 8 * scale, 46 * scale, 18 * scale),
      ];
      for (final Rect block in blocks) {
        canvas.drawRect(block, cloud);
      }
    }

    blockCloud(size.width * 0.04, 24, 0.75);
    blockCloud(size.width * 0.72, 48, 0.86);
    const double ground = 54;
    canvas.drawRect(
      Rect.fromLTWH(0, size.height - ground, size.width, ground),
      Paint()..color = const Color(0xFF8A5A2B),
    );
    for (double x = 0; x < size.width; x += 22) {
      canvas.drawRect(
        Rect.fromLTWH(x, size.height - ground - 12, 12, 12),
        Paint()..color = const Color(0xFF5DAE43),
      );
      canvas.drawRect(
        Rect.fromLTWH(x + 8, size.height - ground, 8, 12),
        Paint()..color = const Color(0xFF3E7D2E),
      );
    }
  }

  void _drawGlyph(Canvas canvas, String glyph, Offset center, double size) {
    final TextPainter painter = TextPainter(
      text: TextSpan(
        text: glyph,
        style: TextStyle(fontSize: size),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(
      canvas,
      center - Offset(painter.width / 2, painter.height / 2),
    );
  }

  @override
  bool shouldRepaint(covariant ThemeBackdropPainter oldDelegate) {
    return oldDelegate.spec.id != spec.id || oldDelegate.scene != scene;
  }
}

class ThemePanel extends StatelessWidget {
  const ThemePanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(12),
    this.color,
    this.accent = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final AppThemeSpec spec = AppThemeScope.of(context);
    final Color fill = color ?? (accent ? spec.surfaceAlt : spec.surface);
    return CustomPaint(
      painter: _ThemePanelPainter(spec: spec, fill: fill),
      child: Padding(
        padding: padding,
        child: child,
      ),
    );
  }
}

class _ThemePanelPainter extends CustomPainter {
  const _ThemePanelPainter({required this.spec, required this.fill});

  final AppThemeSpec spec;
  final Color fill;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect rect = Offset.zero & size;
    if (spec.id == AppThemeId.spiderverse) {
      canvas.drawRect(
        rect.shift(Offset(spec.shadowOffset, spec.shadowOffset)),
        Paint()..color = spec.border,
      );
    } else if (spec.id == AppThemeId.sanrio) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          rect.deflate(1).shift(const Offset(0, 5)),
          Radius.circular(spec.cardRadius),
        ),
        Paint()..color = spec.primary.withValues(alpha: 0.13),
      );
    } else if (spec.id == AppThemeId.minecraft) {
      canvas.drawRect(
        rect.shift(const Offset(4, 4)),
        Paint()..color = const Color(0x55000000),
      );
    }
    final RRect body = RRect.fromRectAndRadius(
      rect.deflate(spec.borderWidth / 2 + 1),
      Radius.circular(spec.cardRadius),
    );
    canvas.drawRRect(body, Paint()..color = fill);
    canvas.drawRRect(
      body,
      Paint()
        ..color = spec.border
        ..style = PaintingStyle.stroke
        ..strokeWidth = spec.borderWidth,
    );
    if (spec.id == AppThemeId.eldenRing) {
      canvas.drawRRect(
        body.deflate(4),
        Paint()
          ..color = spec.accent.withValues(alpha: 0.45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
      for (final Offset point in <Offset>[
        Offset(rect.left + 9, rect.top + 9),
        Offset(rect.right - 9, rect.top + 9),
        Offset(rect.left + 9, rect.bottom - 9),
        Offset(rect.right - 9, rect.bottom - 9),
      ]) {
        canvas.drawCircle(point, 2.2, Paint()..color = spec.primary);
      }
    } else if (spec.id == AppThemeId.rose) {
      final Path stripe = Path()
        ..moveTo(rect.right - 42, rect.top)
        ..lineTo(rect.right, rect.top)
        ..lineTo(rect.right, rect.top + 13)
        ..close();
      canvas.drawPath(
        stripe,
        Paint()..color = spec.primary.withValues(alpha: 0.85),
      );
    } else if (spec.id == AppThemeId.minecraft) {
      canvas.drawRect(
        Rect.fromLTWH(rect.left + 3, rect.top + 3, rect.width - 6, 3),
        Paint()..color = Colors.white.withValues(alpha: 0.55),
      );
      canvas.drawRect(
        Rect.fromLTWH(rect.left + 3, rect.top + 3, 3, rect.height - 6),
        Paint()..color = Colors.white.withValues(alpha: 0.35),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ThemePanelPainter oldDelegate) {
    return oldDelegate.spec.id != spec.id || oldDelegate.fill != fill;
  }
}

class ThemeReward extends StatelessWidget {
  const ThemeReward({
    super.key,
    required this.seed,
    required this.level,
    this.compact = false,
  });

  final int seed;
  final int level;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final AppThemeSpec spec = AppThemeScope.of(context);
    final int safeLevel = level.clamp(1, 4);
    final String glyph = _glyph(spec.id, safeLevel);
    final Color rewardColor = switch (spec.id) {
      AppThemeId.rose => spec.primary,
      AppThemeId.sanrio => spec.primary,
      AppThemeId.spiderverse => safeLevel >= 3 ? spec.secondary : spec.primary,
      AppThemeId.eldenRing => spec.primary,
      AppThemeId.minecraft => safeLevel >= 4 ? const Color(0xFF8D62D9) : spec.primary,
    };
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 8,
        vertical: compact ? 3 : 5,
      ),
      decoration: BoxDecoration(
        color: rewardColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(
          spec.id == AppThemeId.minecraft ? 0 : 8,
        ),
        border: Border.all(
          color: rewardColor.withValues(alpha: 0.55),
        ),
      ),
      child: Text(
        '$glyph Lv.$safeLevel',
        style: TextStyle(
          color: spec.id == AppThemeId.eldenRing ? spec.text : rewardColor,
          fontSize: compact ? 11 : 12,
          fontWeight: FontWeight.w900,
          fontFamily: spec.id == AppThemeId.minecraft ? 'monospace' : null,
        ),
      ),
    );
  }

  String _glyph(AppThemeId id, int level) {
    return switch (id) {
      AppThemeId.rose => const <String>['◇', '◆', '✦', '✹'][level - 1],
      AppThemeId.sanrio => const <String>['🎀', '🎀', '🍓', '👑'][level - 1],
      AppThemeId.spiderverse => const <String>['•', '🕸', '🕷', '🌐'][level - 1],
      AppThemeId.eldenRing => const <String>['·', '✦', '♜', '◉'][level - 1],
      AppThemeId.minecraft => const <String>['⛏', '🪓', '🗡', '💎'][(seed + level) % 4],
    };
  }
}
