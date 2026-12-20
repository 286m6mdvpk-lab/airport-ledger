import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AppThemeId { rose, sanrio, spiderverse, eldenRing, minecraft }

enum AppAppearanceMode { system, light, dark }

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
    label: 'Apple 原生风',
    description: '系统分组背景、圆角卡片与自适应深色模式',
    glyph: '✓',
    brightness: Brightness.light,
    backgroundTop: Color(0xFFF2F2F7),
    backgroundBottom: Color(0xFFF2F2F7),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFF9F9FB),
    primary: Color(0xFF007AFF),
    secondary: Color(0xFFE5E5EA),
    accent: Color(0xFF5856D6),
    text: Color(0xFF000000),
    muted: Color(0xFF6C6C70),
    border: Color(0xFFD1D1D6),
    success: Color(0xFF34C759),
    warning: Color(0xFFFF9500),
    danger: Color(0xFFFF3B30),
    cardRadius: 18,
    borderWidth: 0.5,
    shadowOffset: 2,
    assetId: 'apple',
  );

  static const AppThemeSpec appleDark = AppThemeSpec(
    id: AppThemeId.rose,
    label: 'Apple 原生风',
    description: '纯黑分组背景、深灰卡片与系统蓝强调色',
    glyph: '✓',
    brightness: Brightness.dark,
    backgroundTop: Color(0xFF000000),
    backgroundBottom: Color(0xFF000000),
    surface: Color(0xFF1C1C1E),
    surfaceAlt: Color(0xFF2C2C2E),
    primary: Color(0xFF0A84FF),
    secondary: Color(0xFF2C2C2E),
    accent: Color(0xFF64D2FF),
    text: Color(0xFFFFFFFF),
    muted: Color(0xFF98989F),
    border: Color(0xFF38383A),
    success: Color(0xFF30D158),
    warning: Color(0xFFFF9F0A),
    danger: Color(0xFFFF453A),
    cardRadius: 18,
    borderWidth: 0.5,
    shadowOffset: 2,
    assetId: 'apple',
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
  static const String appearanceKey = 'phase3_appearance';
  static const String soundKey = 'phase2_sound_enabled';
  static const String hapticKey = 'phase2_haptic_enabled';

  final ThemePreferenceStore _store;
  AppThemeId _themeId = AppThemeId.rose;
  AppAppearanceMode _appearanceMode = AppAppearanceMode.system;
  Brightness _platformBrightness = Brightness.light;
  bool _soundEnabled = true;
  bool _hapticsEnabled = true;

  AppThemeId get themeId => AppThemeId.rose;
  AppAppearanceMode get appearanceMode => _appearanceMode;
  AppThemeSpec get theme {
    final bool useDark = switch (_appearanceMode) {
      AppAppearanceMode.system => _platformBrightness == Brightness.dark,
      AppAppearanceMode.light => false,
      AppAppearanceMode.dark => true,
    };
    return useDark ? AppThemeSpec.appleDark : AppThemeSpec.rose;
  }

  bool get soundEnabled => _soundEnabled;
  bool get hapticsEnabled => _hapticsEnabled;

  Future<void> load() async {
    final String? storedAppearance = await _store.read(appearanceKey);
    _appearanceMode = AppAppearanceMode.values.firstWhere(
      (AppAppearanceMode value) => value.name == storedAppearance,
      orElse: () => AppAppearanceMode.system,
    );
    _themeId = AppThemeId.rose;
    _soundEnabled = (await _store.read(soundKey)) != 'false';
    _hapticsEnabled = (await _store.read(hapticKey)) != 'false';
    notifyListeners();
  }

  Future<void> setTheme(AppThemeId value) async {
    if (_themeId == AppThemeId.rose) {
      return;
    }
    _themeId = AppThemeId.rose;
    await _store.write(themeKey, AppThemeId.rose.name);
    notifyListeners();
  }

  Future<void> setAppearanceMode(AppAppearanceMode value) async {
    if (_appearanceMode == value) {
      return;
    }
    _appearanceMode = value;
    await _store.write(appearanceKey, value.name);
    notifyListeners();
  }

  void updatePlatformBrightness(Brightness value) {
    if (_platformBrightness == value) {
      return;
    }
    _platformBrightness = value;
    if (_appearanceMode == AppAppearanceMode.system) {
      notifyListeners();
    }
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
  final bool apple = spec.assetId == 'apple';
  final ColorScheme scheme =
      ColorScheme.fromSeed(
        seedColor: spec.primary,
        brightness: spec.brightness,
      ).copyWith(
        primary: spec.primary,
        onPrimary: spec.primary.computeLuminance() > 0.55 ? Colors.black : Colors.white,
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
      backgroundColor: apple ? Colors.transparent : spec.surface,
      foregroundColor: spec.text,
      elevation: 0,
      scrolledUnderElevation: apple ? 0 : 1,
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
        side: BorderSide(
          color: apple ? spec.border.withValues(alpha: 0.32) : spec.border,
          width: spec.borderWidth,
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: apple ? const Size(44, 46) : null,
        backgroundColor: spec.primary,
        foregroundColor: scheme.onPrimary,
        shape: RoundedRectangleBorder(borderRadius: radius),
        textStyle: TextStyle(fontWeight: apple ? FontWeight.w700 : FontWeight.w800),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: apple ? const Size(44, 46) : null,
        foregroundColor: spec.primary,
        backgroundColor: apple ? spec.primary.withValues(alpha: 0.10) : Colors.transparent,
        side: BorderSide(
          color: apple ? Colors.transparent : spec.border,
          width: spec.borderWidth,
        ),
        shape: RoundedRectangleBorder(borderRadius: radius),
        textStyle: TextStyle(fontWeight: apple ? FontWeight.w700 : FontWeight.w800),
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
      fillColor: apple ? spec.surfaceAlt : spec.surface,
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
    if (spec.assetId == 'apple') {
      canvas.drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[spec.backgroundTop, spec.backgroundBottom],
          ).createShader(rect),
      );
      return;
    }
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
    final Offset roseCenter = Offset(size.width * 0.82, 118);
    canvas.save();
    canvas.translate(roseCenter.dx, roseCenter.dy);
    canvas.rotate(math.pi / 4);
    for (int index = 0; index < 5; index += 1) {
      final double side = 118.0 - index * 21;
      final Rect square = Rect.fromCenter(
        center: Offset.zero,
        width: side,
        height: side,
      );
      canvas.drawRect(
        square,
        Paint()
          ..color = index.isEven ? const Color(0x20B9183F) : const Color(0x24C5A16A)
          ..style = PaintingStyle.stroke
          ..strokeWidth = index == 0 ? 6 : 2,
      );
    }
    canvas.restore();
    canvas.drawArc(
      Rect.fromCircle(center: roseCenter, radius: 116),
      -1.15,
      2.3,
      false,
      Paint()
        ..color = const Color(0x55D94867)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
    canvas.drawArc(
      Rect.fromCircle(center: roseCenter, radius: 92),
      0.6,
      1.9,
      false,
      Paint()
        ..color = const Color(0x55C5A16A)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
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
    _drawCuteFace(
      canvas,
      Offset(size.width * 0.87, 110),
      0.84,
      0,
    );
    _drawCuteFace(
      canvas,
      Offset(size.width * 0.70, 166),
      0.56,
      2,
    );
    _drawCuteFace(
      canvas,
      Offset(size.width * 0.12, size.height * 0.70),
      0.62,
      1,
    );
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
    _drawSpiderQFace(
      canvas,
      Offset(size.width * 0.87, 118),
      0.94,
      const Color(0xFF1768D5),
      const Color(0xFFEB2F64),
    );
    _drawSpiderQFace(
      canvas,
      Offset(size.width * 0.65, 182),
      0.60,
      const Color(0xFFFFFFFF),
      const Color(0xFFEB2F64),
    );
    final Paint speedLine = Paint()
      ..color = const Color(0x9911151C)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (int index = 0; index < 4; index += 1) {
      final double y = 72 + index * 18;
      canvas.drawLine(
        Offset(size.width * 0.40 + index * 9, y),
        Offset(size.width * 0.52 + index * 6, y - 7),
        speedLine,
      );
    }
    final Path speech = Path()
      ..moveTo(size.width * 0.08, 100)
      ..lineTo(size.width * 0.31, 100)
      ..lineTo(size.width * 0.33, 124)
      ..lineTo(size.width * 0.24, 124)
      ..lineTo(size.width * 0.20, 137)
      ..lineTo(size.width * 0.17, 124)
      ..lineTo(size.width * 0.08, 124)
      ..close();
    canvas.drawPath(speech, Paint()..color = const Color(0xEEFFFDF4));
    canvas.drawPath(
      speech,
      Paint()
        ..color = const Color(0xD911151C)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4,
    );
    _drawRotatedText(
      canvas,
      'THWIP!',
      Offset(size.width * 0.205, 111),
      -0.04,
      19,
      const Color(0xFFEB2F64),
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
    final double radius = math.min(size.width * 0.34, 188);
    final Offset ringCenter = Offset(size.width * 0.75, 158);
    canvas.drawCircle(
      ringCenter,
      radius * 1.27,
      Paint()
        ..shader =
            RadialGradient(
              colors: const <Color>[
                Color(0x442D2417),
                Color(0x22171310),
                Color(0x00171310),
              ],
              stops: const <double>[0.48, 0.78, 1],
            ).createShader(
              Rect.fromCircle(center: ringCenter, radius: radius * 1.27),
            ),
    );
    final Paint aura = Paint()
      ..color = const Color(0x42E7C568)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 24
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
    canvas.drawCircle(ringCenter, radius, aura);
    final Paint ring = Paint()
      ..color = const Color(0xCBE8C774)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7;
    canvas.drawCircle(ringCenter, radius, ring);
    canvas.drawCircle(
      ringCenter,
      radius * 0.88,
      Paint()
        ..color = const Color(0x88D8B760)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    canvas.save();
    canvas.translate(ringCenter.dx, ringCenter.dy);
    canvas.rotate(-0.36);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset.zero,
        width: radius * 1.44,
        height: radius * 2.08,
      ),
      Paint()
        ..color = const Color(0xB8F0D58A)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6,
    );
    canvas.rotate(0.72);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset.zero,
        width: radius * 1.44,
        height: radius * 2.08,
      ),
      Paint()
        ..color = const Color(0xA6D8B760)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5,
    );
    canvas.restore();
    canvas.drawLine(
      Offset(ringCenter.dx, ringCenter.dy - radius * 1.18),
      Offset(ringCenter.dx, ringCenter.dy + radius * 1.3),
      Paint()
        ..color = const Color(0xE6F5E3A5)
        ..strokeWidth = 7,
    );
    for (final double offset in <double>[-0.62, 0, 0.62]) {
      final double y = ringCenter.dy + offset * radius;
      canvas.drawLine(
        Offset(ringCenter.dx - radius * 0.34, y),
        Offset(ringCenter.dx + radius * 0.34, y),
        Paint()
          ..color = const Color(0xB8E3C76F)
          ..strokeWidth = 4,
      );
    }
    for (final double side in <double>[-1, 1]) {
      final double x = ringCenter.dx + side * radius * 0.67;
      canvas.drawLine(
        Offset(x, ringCenter.dy - radius * 0.27),
        Offset(x, ringCenter.dy + radius * 0.29),
        Paint()
          ..color = const Color(0xAAE3C76F)
          ..strokeWidth = 3,
      );
      canvas.drawCircle(
        Offset(x, ringCenter.dy - radius * 0.35),
        4,
        Paint()..color = const Color(0xD9F5E3A5),
      );
    }
    for (int i = 0; i < 7; i += 1) {
      final double angle = -1.1 + i * 0.37;
      canvas.drawLine(
        ringCenter,
        ringCenter + Offset(math.cos(angle), math.sin(angle)) * (radius * 1.25),
        Paint()
          ..color = const Color(0x38E7C568)
          ..strokeWidth = 2,
      );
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
    const Color ender = Color(0xE612151A);
    final double s = math.min(1.0, size.width / 480);
    final double ex = size.width * 0.84;
    const double ey = 44;
    final Paint block = Paint()..color = ender;
    canvas.drawRect(Rect.fromLTWH(ex, ey, 36 * s, 32 * s), block);
    canvas.drawRect(Rect.fromLTWH(ex + 7 * s, ey + 42 * s, 22 * s, 70 * s), block);
    canvas.drawRect(Rect.fromLTWH(ex + 5 * s, ey + 112 * s, 7 * s, 54 * s), block);
    canvas.drawRect(Rect.fromLTWH(ex + 24 * s, ey + 112 * s, 7 * s, 54 * s), block);
    canvas.drawRect(Rect.fromLTWH(ex - 9 * s, ey + 47 * s, 6 * s, 60 * s), block);
    canvas.drawRect(Rect.fromLTWH(ex + 39 * s, ey + 47 * s, 6 * s, 60 * s), block);
    final Paint enderEye = Paint()..color = const Color(0xFFD567F4);
    canvas.drawRect(Rect.fromLTWH(ex + 7 * s, ey + 15 * s, 8 * s, 3 * s), enderEye);
    canvas.drawRect(Rect.fromLTWH(ex + 21 * s, ey + 15 * s, 8 * s, 3 * s), enderEye);
    final double dx = size.width * 0.10;
    const double dy = 60.0;
    final Paint dragon = Paint()..color = const Color(0xBB16131D);
    canvas.drawRect(Rect.fromLTWH(dx, dy + 12 * s, 34 * s, 20 * s), dragon);
    canvas.drawRect(Rect.fromLTWH(dx - 31 * s, dy, 31 * s, 9 * s), dragon);
    canvas.drawRect(Rect.fromLTWH(dx + 34 * s, dy, 31 * s, 9 * s), dragon);
    canvas.drawRect(Rect.fromLTWH(dx - 19 * s, dy + 9 * s, 19 * s, 8 * s), dragon);
    canvas.drawRect(Rect.fromLTWH(dx + 34 * s, dy + 9 * s, 19 * s, 8 * s), dragon);
    canvas.drawRect(Rect.fromLTWH(dx + 8 * s, dy + 13 * s, 4 * s, 3 * s), enderEye);
    canvas.drawRect(Rect.fromLTWH(dx + 23 * s, dy + 13 * s, 4 * s, 3 * s), enderEye);
  }

  void _drawCuteFace(
    Canvas canvas,
    Offset center,
    double scale,
    int kind,
  ) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(scale);
    final Paint outline = Paint()
      ..color = const Color(0xFF57424B)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    if (kind == 0) {
      final Path ears = Path()
        ..moveTo(-34, -25)
        ..lineTo(-25, -55)
        ..lineTo(-9, -34)
        ..moveTo(34, -25)
        ..lineTo(25, -55)
        ..lineTo(9, -34);
      canvas.drawPath(
        ears,
        Paint()
          ..color = const Color(0xEEFFFDFC)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 12,
      );
      canvas.drawCircle(
        Offset.zero,
        42,
        Paint()..color = const Color(0xF2FFFDFC),
      );
      canvas.drawCircle(Offset.zero, 42, outline);
      _drawBow(canvas, const Offset(33, -28), 0.52, const Color(0xFFF0649A));
    } else if (kind == 1) {
      final Path hood = Path()
        ..moveTo(-43, -26)
        ..lineTo(-24, -61)
        ..lineTo(-8, -39)
        ..lineTo(0, -47)
        ..lineTo(8, -39)
        ..lineTo(24, -61)
        ..lineTo(43, -26)
        ..close();
      canvas.drawPath(hood, Paint()..color = const Color(0xEE292331));
      canvas.drawOval(
        const Rect.fromLTWH(-35, -24, 70, 72),
        Paint()..color = const Color(0xFFFFEFF4),
      );
      canvas.drawOval(const Rect.fromLTWH(-35, -24, 70, 72), outline);
      _drawBow(canvas, const Offset(-35, -31), 0.46, const Color(0xFFF0649A));
    } else if (kind == 2) {
      canvas.drawOval(
        const Rect.fromLTWH(-57, -46, 25, 78),
        Paint()..color = const Color(0xFF91D7F2),
      );
      canvas.drawOval(
        const Rect.fromLTWH(32, -46, 25, 78),
        Paint()..color = const Color(0xFF91D7F2),
      );
      canvas.drawOval(
        const Rect.fromLTWH(-45, -43, 90, 86),
        Paint()..color = const Color(0xF7DBF4FF),
      );
      canvas.drawOval(const Rect.fromLTWH(-45, -43, 90, 86), outline);
      canvas.drawOval(
        const Rect.fromLTWH(-26, 3, 52, 35),
        Paint()..color = const Color(0xFFFFFFFF),
      );
    } else {
      canvas.drawCircle(
        Offset.zero,
        46,
        Paint()..color = const Color(0xFFF5A6C6),
      );
      canvas.drawCircle(Offset.zero, 46, outline);
      final Path ears = Path()
        ..moveTo(-38, -24)
        ..lineTo(-49, -54)
        ..lineTo(-15, -39)
        ..moveTo(38, -24)
        ..lineTo(49, -54)
        ..lineTo(15, -39);
      canvas.drawPath(
        ears,
        Paint()
          ..color = const Color(0xFFF5A6C6)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 10,
      );
      canvas.drawCircle(
        Offset.zero,
        29,
        Paint()..color = const Color(0xFFFFFBFC),
      );
    }
    final Paint eye = Paint()..color = const Color(0xFF403039);
    canvas.drawOval(const Rect.fromLTWH(-27, -4, 9, 14), eye);
    canvas.drawOval(const Rect.fromLTWH(18, -4, 9, 14), eye);
    canvas.drawOval(
      const Rect.fromLTWH(-7, 14, 14, 9),
      Paint()..color = const Color(0xFFFFC95A),
    );
    canvas.drawLine(const Offset(-13, 24), const Offset(-3, 24), outline);
    canvas.drawLine(const Offset(3, 24), const Offset(13, 24), outline);
    canvas.restore();
  }

  void _drawBow(
    Canvas canvas,
    Offset center,
    double scale,
    Color color,
  ) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(scale);
    final Paint bow = Paint()..color = color;
    final Path leftWing = Path()
      ..moveTo(0, 0)
      ..quadraticBezierTo(-35, -32, -45, 0)
      ..quadraticBezierTo(-35, 32, 0, 0)
      ..close();
    final Path rightWing = Path()
      ..moveTo(0, 0)
      ..quadraticBezierTo(35, -32, 45, 0)
      ..quadraticBezierTo(35, 32, 0, 0)
      ..close();
    canvas.drawPath(leftWing, bow);
    canvas.drawPath(rightWing, bow);
    canvas.drawCircle(Offset.zero, 10, Paint()..color = color);
    canvas.restore();
  }

  void _drawSpiderQFace(
    Canvas canvas,
    Offset center,
    double scale,
    Color primary,
    Color secondary,
  ) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(scale);
    final Paint outline = Paint()
      ..color = const Color(0xFF0C1018)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5;
    final Path hood = Path()
      ..moveTo(0, -58)
      ..quadraticBezierTo(-55, -45, -48, 10)
      ..quadraticBezierTo(-34, 56, 0, 63)
      ..quadraticBezierTo(34, 56, 48, 10)
      ..quadraticBezierTo(55, -45, 0, -58)
      ..close();
    canvas.drawPath(hood, Paint()..color = primary);
    canvas.drawPath(hood, outline);
    final Path mask = Path()
      ..moveTo(-36, -8)
      ..quadraticBezierTo(0, -28, 36, -8)
      ..quadraticBezierTo(32, 34, 0, 45)
      ..quadraticBezierTo(-32, 34, -36, -8)
      ..close();
    canvas.drawPath(mask, Paint()..color = secondary);
    canvas.drawPath(mask, outline);
    for (final bool left in <bool>[true, false]) {
      final double direction = left ? -1 : 1;
      final Path eye = Path()
        ..moveTo(direction * 7, 1)
        ..quadraticBezierTo(direction * 20, -13, direction * 32, -2)
        ..quadraticBezierTo(direction * 25, 14, direction * 10, 9)
        ..close();
      canvas.drawPath(eye, Paint()..color = const Color(0xFFF9FCFF));
      canvas.drawPath(eye, outline..strokeWidth = 3);
    }
    final Paint web = Paint()
      ..color = const Color(0xCC11151C)
      ..strokeWidth = 2;
    for (final double x in <double>[-22, 0, 22]) {
      canvas.drawLine(Offset(x, -18), Offset(x, -8 + x.abs() * 0.2), web);
    }
    canvas.restore();
  }

  void _drawRotatedText(
    Canvas canvas,
    String text,
    Offset center,
    double angle,
    double size,
    Color color,
  ) {
    final TextPainter painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: size,
          fontWeight: FontWeight.w900,
          fontStyle: FontStyle.italic,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);
    painter.paint(canvas, Offset(-painter.width / 2, -painter.height / 2));
    canvas.restore();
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
    final double radius = spec.cardRadius;
    if (spec.assetId == 'apple') {
      final RRect body = RRect.fromRectAndRadius(
        rect.deflate(0.5),
        Radius.circular(radius),
      );
      canvas.drawRRect(
        body.shift(const Offset(0, 2)),
        Paint()
          ..color = Colors.black.withValues(
            alpha: spec.brightness == Brightness.dark ? 0.26 : 0.075,
          )
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );
      canvas.drawRRect(body, Paint()..color = fill);
      canvas.drawRRect(
        body,
        Paint()
          ..color = spec.border.withValues(alpha: 0.25)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.6,
      );
      return;
    }

    // Every theme gets a real silhouette and shadow before its material accents.
    // The decoration stays near the edges so task text remains easy to scan.
    if (spec.id == AppThemeId.spiderverse) {
      canvas.drawRect(
        rect.shift(Offset(spec.shadowOffset, spec.shadowOffset)),
        Paint()..color = spec.border,
      );
    } else if (spec.id == AppThemeId.sanrio) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          rect.deflate(2).shift(const Offset(0, 7)),
          Radius.circular(radius + 3),
        ),
        Paint()
          ..color = const Color(0xFF86536A).withValues(alpha: 0.12)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      );
    } else if (spec.id == AppThemeId.minecraft) {
      canvas.drawRect(
        rect.shift(const Offset(6, 6)),
        Paint()..color = const Color(0x66000000),
      );
      canvas.drawRect(
        rect.shift(const Offset(3, 3)),
        Paint()..color = const Color(0x33222A20),
      );
    } else if (spec.id != AppThemeId.eldenRing) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          rect.deflate(2).shift(Offset(0, spec.shadowOffset)),
          Radius.circular(radius),
        ),
        Paint()
          ..color = const Color(0xFF3F252B).withValues(alpha: 0.12)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
      );
    }

    final RRect body = RRect.fromRectAndRadius(
      rect.deflate(spec.borderWidth / 2 + 1),
      Radius.circular(radius),
    );
    canvas.drawRRect(body, Paint()..color = fill);

    canvas.save();
    canvas.clipRRect(body);
    switch (spec.id) {
      case AppThemeId.rose:
        final Paint sheen = Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[
              Color(0x00FFFFFF),
              Color(0x99FFFFFF),
              Color(0x00FFFFFF),
            ],
            stops: <double>[0.38, 0.5, 0.64],
          ).createShader(rect);
        canvas.drawRect(rect, sheen);
        final Path coutureBand = Path()
          ..moveTo(rect.right - 92, rect.bottom)
          ..lineTo(rect.right - 48, rect.bottom)
          ..lineTo(rect.right, rect.bottom - 46)
          ..lineTo(rect.right, rect.bottom - 92)
          ..close();
        canvas.drawPath(
          coutureBand,
          Paint()..color = spec.primary.withValues(alpha: 0.075),
        );
        canvas.drawCircle(
          Offset(rect.right - 28, 28),
          46,
          Paint()..color = const Color(0x20C7A46A),
        );
      case AppThemeId.sanrio:
        canvas.drawOval(
          Rect.fromCircle(
            center: Offset(rect.right - 24, rect.top + 12),
            radius: 58,
          ),
          Paint()..color = spec.secondary.withValues(alpha: 0.15),
        );
        canvas.drawCircle(
          Offset(rect.left + 22, rect.bottom + 8),
          56,
          Paint()..color = spec.primary.withValues(alpha: 0.08),
        );
        canvas.drawRect(
          Rect.fromLTWH(0, 0, rect.width, 5),
          Paint()..color = Colors.white.withValues(alpha: 0.7),
        );
        for (double x = rect.left + 22; x < rect.right - 12; x += 18) {
          canvas.drawCircle(
            Offset(x, rect.bottom - 7),
            1.8,
            Paint()..color = spec.primary.withValues(alpha: 0.24),
          );
        }
      case AppThemeId.spiderverse:
        final Paint dots = Paint()..color = spec.primary.withValues(alpha: 0.14);
        for (double y = rect.bottom - 62; y < rect.bottom - 2; y += 8) {
          for (double x = rect.right - 80; x < rect.right - 2; x += 8) {
            final double progress = (x - (rect.right - 80)) / 78;
            canvas.drawCircle(
              Offset(x, y),
              1.1 + progress * 1.25,
              dots,
            );
          }
        }
        final Path cyanCut = Path()
          ..moveTo(rect.right - 104, rect.top)
          ..lineTo(rect.right - 54, rect.top)
          ..lineTo(rect.right - 82, rect.top + 18)
          ..lineTo(rect.right - 132, rect.top + 18)
          ..close();
        canvas.drawPath(cyanCut, Paint()..color = spec.accent);
        final Path pinkEdge = Path()
          ..moveTo(rect.left, rect.top + 34)
          ..lineTo(rect.left + 8, rect.top + 30)
          ..lineTo(rect.left + 8, rect.bottom - 34)
          ..lineTo(rect.left, rect.bottom - 26)
          ..close();
        canvas.drawPath(pinkEdge, Paint()..color = spec.secondary);
        canvas.drawRect(
          Rect.fromLTWH(rect.left, rect.top, rect.width, 6),
          Paint()..color = const Color(0x12000000),
        );
      case AppThemeId.eldenRing:
        final Rect glowRect = Rect.fromLTWH(
          rect.left,
          rect.top,
          rect.width,
          rect.height,
        );
        canvas.drawRect(
          glowRect,
          Paint()
            ..shader = const RadialGradient(
              center: Alignment(0.68, -0.8),
              radius: 1.1,
              colors: <Color>[
                Color(0x20F1D68C),
                Color(0x08B58D47),
                Color(0x00000000),
              ],
            ).createShader(glowRect),
        );
        final Paint vein = Paint()
          ..color = const Color(0x168E7A52)
          ..strokeWidth = 1;
        for (int index = 0; index < 7; index += 1) {
          final double x = rect.left + 24 + index * rect.width / 7;
          final Path crack = Path()
            ..moveTo(x, rect.top + 3)
            ..lineTo(x + 12, rect.top + 24)
            ..lineTo(x + 5, rect.top + 42)
            ..lineTo(x + 19, rect.top + 65);
          canvas.drawPath(crack, vein);
        }
        canvas.drawRect(
          Rect.fromLTWH(rect.left, rect.top, rect.width, 3),
          Paint()..color = spec.accent.withValues(alpha: 0.11),
        );
      case AppThemeId.minecraft:
        final Paint grainLight = Paint()..color = const Color(0x33FFFFFF);
        final Paint grainDark = Paint()..color = const Color(0x1B432F18);
        for (int row = 0; row < 5; row += 1) {
          for (int column = 0; column < 7; column += 1) {
            final double x = rect.left + 12 + column * 31 + (row.isOdd ? 11 : 0);
            final double y = rect.top + 12 + row * 23;
            if (x > rect.right - 12 || y > rect.bottom - 12) {
              continue;
            }
            canvas.drawRect(
              Rect.fromLTWH(x, y, (column + row).isEven ? 11 : 5, 4),
              (column + row).isEven ? grainLight : grainDark,
            );
          }
        }
        canvas.drawRect(
          Rect.fromLTWH(rect.left, rect.top, rect.width, 7),
          Paint()..color = const Color(0x33FFFFFF),
        );
        canvas.drawRect(
          Rect.fromLTWH(rect.left, rect.top, 7, rect.height),
          Paint()..color = const Color(0x27FFFFFF),
        );
        canvas.drawRect(
          Rect.fromLTWH(rect.left, rect.bottom - 7, rect.width, 7),
          Paint()..color = const Color(0x2B593E22),
        );
        canvas.drawRect(
          Rect.fromLTWH(rect.right - 7, rect.top, 7, rect.height),
          Paint()..color = const Color(0x24593E22),
        );
    }
    canvas.restore();

    canvas.drawRRect(
      body,
      Paint()
        ..color = spec.border
        ..style = PaintingStyle.stroke
        ..strokeWidth = spec.borderWidth,
    );
    if (spec.id == AppThemeId.eldenRing) {
      canvas.drawRRect(
        body.deflate(5),
        Paint()
          ..color = spec.accent.withValues(alpha: 0.55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
      for (final Offset point in <Offset>[
        Offset(rect.left + 10, rect.top + 10),
        Offset(rect.right - 10, rect.top + 10),
        Offset(rect.left + 10, rect.bottom - 10),
        Offset(rect.right - 10, rect.bottom - 10),
      ]) {
        canvas.drawCircle(
          point,
          3.2,
          Paint()..color = const Color(0xFF2B271F),
        );
        canvas.drawCircle(point, 1.8, Paint()..color = spec.primary);
        canvas.drawLine(
          point.translate(-7, 0),
          point.translate(7, 0),
          Paint()
            ..color = spec.primary.withValues(alpha: 0.6)
            ..strokeWidth = 1,
        );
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
      canvas.drawRRect(
        body.deflate(4.5),
        Paint()
          ..color = const Color(0x99D5AE76)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
      canvas.drawLine(
        Offset(rect.left + 12, rect.bottom - 5),
        Offset(rect.left + 42, rect.bottom - 5),
        Paint()
          ..color = spec.primary.withValues(alpha: 0.75)
          ..strokeWidth = 2,
      );
    } else if (spec.id == AppThemeId.sanrio) {
      canvas.drawRRect(
        body.deflate(4),
        Paint()
          ..color = Colors.white.withValues(alpha: 0.78)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1,
      );
      final Offset bowCenter = Offset(rect.right - 23, rect.top + 22);
      final Paint bow = Paint()..color = spec.primary.withValues(alpha: 0.9);
      canvas.drawOval(
        Rect.fromCenter(
          center: bowCenter.translate(-7, 0),
          width: 15,
          height: 10,
        ),
        bow,
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: bowCenter.translate(7, 0),
          width: 15,
          height: 10,
        ),
        bow,
      );
      canvas.drawCircle(bowCenter, 3.2, bow);
      canvas.drawCircle(
        bowCenter,
        1.5,
        Paint()..color = const Color(0xFFFFD9E8),
      );
    } else if (spec.id == AppThemeId.spiderverse) {
      canvas.drawLine(
        Offset(rect.left + 11, rect.top + 11),
        Offset(rect.left + 34, rect.top + 11),
        Paint()
          ..color = spec.secondary
          ..strokeWidth = 5,
      );
      canvas.drawLine(
        Offset(rect.right - 36, rect.bottom - 11),
        Offset(rect.right - 11, rect.bottom - 11),
        Paint()
          ..color = spec.accent
          ..strokeWidth = 5,
      );
      for (final double x in <double>[
        rect.left + 12,
        rect.right - 12,
      ]) {
        for (final double y in <double>[
          rect.top + 12,
          rect.bottom - 12,
        ]) {
          canvas.drawCircle(
            Offset(x, y),
            2,
            Paint()..color = spec.border,
          );
        }
      }
    } else if (spec.id == AppThemeId.minecraft) {
      canvas.drawRect(
        Rect.fromLTWH(rect.left + 3, rect.top + 3, rect.width - 6, 3),
        Paint()..color = Colors.white.withValues(alpha: 0.55),
      );
      canvas.drawRect(
        Rect.fromLTWH(rect.left + 3, rect.top + 3, 3, rect.height - 6),
        Paint()..color = Colors.white.withValues(alpha: 0.35),
      );
      canvas.drawRect(
        Rect.fromLTWH(rect.left + 3, rect.bottom - 6, rect.width - 6, 3),
        Paint()..color = const Color(0x66442E18),
      );
      canvas.drawRect(
        Rect.fromLTWH(rect.right - 6, rect.top + 3, 3, rect.height - 6),
        Paint()..color = const Color(0x55442E18),
      );
      for (final double x in <double>[
        rect.left + 13,
        rect.right - 13,
      ]) {
        for (final double y in <double>[
          rect.top + 13,
          rect.bottom - 13,
        ]) {
          canvas.drawRect(
            Rect.fromCenter(center: Offset(x, y), width: 5, height: 5),
            Paint()..color = const Color(0xFF6B4E2A),
          );
          canvas.drawRect(
            Rect.fromCenter(
              center: Offset(x - 0.7, y - 0.7),
              width: 2,
              height: 2,
            ),
            Paint()..color = const Color(0xFFC5974C),
          );
        }
      }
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

class ThemeTaskAvatar extends StatelessWidget {
  const ThemeTaskAvatar({
    super.key,
    required this.seed,
    required this.level,
    this.size = 54,
    this.themeOverride,
  });

  final int seed;
  final int level;
  final double size;
  final AppThemeSpec? themeOverride;

  @override
  Widget build(BuildContext context) {
    final AppThemeSpec spec = themeOverride ?? AppThemeScope.of(context);
    return CustomPaint(
      size: Size.square(size),
      painter: _TaskAvatarPainter(
        spec: spec,
        seed: seed,
        level: level.clamp(1, 4),
      ),
    );
  }
}

class _TaskAvatarPainter extends CustomPainter {
  const _TaskAvatarPainter({
    required this.spec,
    required this.seed,
    required this.level,
  });

  final AppThemeSpec spec;
  final int seed;
  final int level;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect rect = Offset.zero & size;
    if (spec.assetId == 'apple') {
      final RRect shape = RRect.fromRectAndRadius(
        rect.deflate(size.width * 0.05),
        Radius.circular(size.width * 0.27),
      );
      canvas.drawRRect(
        shape.shift(Offset(0, size.height * 0.05)),
        Paint()
          ..color = const Color(0xFF007AFF).withValues(alpha: 0.22)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, size.width * 0.08),
      );
      canvas.drawRRect(
        shape,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: const <Color>[Color(0xFF64B9FF), Color(0xFF007AFF)],
          ).createShader(rect),
      );
      final Paint white = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * 0.055
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      final Rect page = Rect.fromCenter(
        center: Offset(size.width * 0.50, size.height * 0.50),
        width: size.width * 0.34,
        height: size.height * 0.42,
      );
      final RRect paper = RRect.fromRectAndRadius(
        page,
        Radius.circular(size.width * 0.055),
      );
      canvas.drawRRect(paper, white);
      canvas.drawLine(
        Offset(size.width * 0.41, size.height * 0.43),
        Offset(size.width * 0.59, size.height * 0.43),
        white,
      );
      canvas.drawLine(
        Offset(size.width * 0.41, size.height * 0.54),
        Offset(size.width * 0.55, size.height * 0.54),
        white,
      );
      return;
    }
    final RRect background = RRect.fromRectAndRadius(
      rect,
      Radius.circular(
        spec.id == AppThemeId.spiderverse
            ? 4
            : spec.id == AppThemeId.minecraft
            ? 0
            : size.width * 0.28,
      ),
    );
    if (spec.id == AppThemeId.spiderverse) {
      canvas.drawRRect(
        background.shift(const Offset(4, 4)),
        Paint()..color = const Color(0xFF10141C),
      );
    }
    canvas.drawRRect(background, Paint()..color = spec.surfaceAlt);
    canvas.drawRRect(
      background,
      Paint()
        ..color = spec.border
        ..style = PaintingStyle.stroke
        ..strokeWidth = spec.id == AppThemeId.spiderverse ? 3 : 2,
    );
    canvas.save();
    canvas.clipRRect(background);
    switch (spec.id) {
      case AppThemeId.rose:
        _paintRoseEmblem(canvas, size);
      case AppThemeId.sanrio:
        _paintSanrioCharacter(canvas, size);
      case AppThemeId.spiderverse:
        _paintSpiderCharacter(canvas, size);
      case AppThemeId.eldenRing:
        _paintEldenRune(canvas, size);
      case AppThemeId.minecraft:
        _paintMinecraftEquipment(canvas, size);
    }
    canvas.restore();
  }

  void _paintRoseEmblem(Canvas canvas, Size size) {
    final Offset center = Offset(size.width * 0.5, size.height * 0.5);
    final Paint rose = Paint()
      ..color = spec.primary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    final Paint gold = Paint()
      ..color = const Color(0xFFC7A46A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (int index = 0; index < 4; index += 1) {
      final double radius = size.width * (0.17 + index * 0.07);
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -2.2 + index * 0.52,
        3.1,
        false,
        index.isEven ? rose : gold,
      );
    }
    canvas.drawLine(
      Offset(size.width * 0.25, size.height * 0.72),
      Offset(size.width * 0.75, size.height * 0.28),
      gold,
    );
  }

  void _paintSanrioCharacter(Canvas canvas, Size size) {
    final Offset center = Offset(size.width * 0.5, size.height * 0.55);
    final double radius = size.width * 0.29;
    final int kind = seed % 4;
    final Color head = switch (kind) {
      0 => const Color(0xFFFFFFFF),
      1 => const Color(0xFF2C2634),
      2 => const Color(0xFF9ADCF5),
      _ => const Color(0xFFF5A7C7),
    };
    canvas.drawCircle(center, radius, Paint()..color = head);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = const Color(0xFF59444D)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );
    if (kind == 0 || kind == 1) {
      final Path ears = Path()
        ..moveTo(center.dx - radius * 0.75, center.dy - radius * 0.42)
        ..lineTo(center.dx - radius * 0.62, center.dy - radius * 1.15)
        ..lineTo(center.dx - radius * 0.17, center.dy - radius * 0.76)
        ..moveTo(center.dx + radius * 0.75, center.dy - radius * 0.42)
        ..lineTo(center.dx + radius * 0.62, center.dy - radius * 1.15)
        ..lineTo(center.dx + radius * 0.17, center.dy - radius * 0.76);
      canvas.drawPath(
        ears,
        Paint()
          ..color = head
          ..style = PaintingStyle.stroke
          ..strokeWidth = radius * 0.34
          ..strokeCap = StrokeCap.round,
      );
    }
    final Paint eye = Paint()..color = const Color(0xFF342A31);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(center.dx - radius * 0.34, center.dy),
        width: radius * 0.16,
        height: radius * 0.25,
      ),
      eye,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(center.dx + radius * 0.34, center.dy),
        width: radius * 0.16,
        height: radius * 0.25,
      ),
      eye,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(center.dx, center.dy + radius * 0.33),
        width: radius * 0.26,
        height: radius * 0.17,
      ),
      Paint()..color = const Color(0xFFFFC85B),
    );
    final Offset bowCenter = Offset(
      center.dx + radius * 0.64,
      center.dy - radius * 0.58,
    );
    final Paint bow = Paint()..color = spec.primary;
    canvas.drawOval(
      Rect.fromCenter(
        center: bowCenter.translate(-radius * 0.2, 0),
        width: radius * 0.46,
        height: radius * 0.3,
      ),
      bow,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: bowCenter.translate(radius * 0.2, 0),
        width: radius * 0.46,
        height: radius * 0.3,
      ),
      bow,
    );
  }

  void _paintSpiderCharacter(Canvas canvas, Size size) {
    final Offset center = Offset(size.width * 0.5, size.height * 0.55);
    final double radius = size.width * 0.32;
    final List<(Color, Color)> palettes = <(Color, Color)>[
      (const Color(0xFF1768D5), const Color(0xFFEB2F64)),
      (const Color(0xFFFFFFFF), const Color(0xFFEB2F64)),
      (const Color(0xFF20242D), const Color(0xFFF4F6FA)),
      (const Color(0xFF473A78), const Color(0xFF52D9EE)),
    ];
    final (Color, Color) palette = palettes[seed % palettes.length];
    final Path hood = Path()
      ..moveTo(center.dx, center.dy - radius * 1.25)
      ..quadraticBezierTo(
        center.dx - radius * 1.15,
        center.dy - radius,
        center.dx - radius,
        center.dy + radius * 0.2,
      )
      ..quadraticBezierTo(
        center.dx - radius * 0.7,
        center.dy + radius * 1.15,
        center.dx,
        center.dy + radius * 1.28,
      )
      ..quadraticBezierTo(
        center.dx + radius * 0.7,
        center.dy + radius * 1.15,
        center.dx + radius,
        center.dy + radius * 0.2,
      )
      ..quadraticBezierTo(
        center.dx + radius * 1.15,
        center.dy - radius,
        center.dx,
        center.dy - radius * 1.25,
      )
      ..close();
    canvas.drawPath(hood, Paint()..color = palette.$1);
    canvas.drawPath(
      hood,
      Paint()
        ..color = const Color(0xFF0C1018)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
    final Path mask = Path()
      ..moveTo(center.dx - radius * 0.75, center.dy - radius * 0.15)
      ..quadraticBezierTo(
        center.dx,
        center.dy - radius * 0.55,
        center.dx + radius * 0.75,
        center.dy - radius * 0.15,
      )
      ..quadraticBezierTo(
        center.dx + radius * 0.62,
        center.dy + radius * 0.72,
        center.dx,
        center.dy + radius * 0.9,
      )
      ..quadraticBezierTo(
        center.dx - radius * 0.62,
        center.dy + radius * 0.72,
        center.dx - radius * 0.75,
        center.dy - radius * 0.15,
      )
      ..close();
    canvas.drawPath(mask, Paint()..color = palette.$2);
    canvas.drawPath(
      mask,
      Paint()
        ..color = const Color(0xFF0C1018)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4,
    );
    for (final double direction in <double>[-1, 1]) {
      final Path eye = Path()
        ..moveTo(center.dx + direction * radius * 0.12, center.dy)
        ..quadraticBezierTo(
          center.dx + direction * radius * 0.4,
          center.dy - radius * 0.28,
          center.dx + direction * radius * 0.66,
          center.dy - radius * 0.04,
        )
        ..quadraticBezierTo(
          center.dx + direction * radius * 0.48,
          center.dy + radius * 0.28,
          center.dx + direction * radius * 0.19,
          center.dy + radius * 0.16,
        )
        ..close();
      canvas.drawPath(eye, Paint()..color = const Color(0xFFF8FBFF));
      canvas.drawPath(
        eye,
        Paint()
          ..color = const Color(0xFF11151C)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
  }

  void _paintEldenRune(Canvas canvas, Size size) {
    final Offset center = Offset(size.width * 0.5, size.height * 0.5);
    final double radius = size.width * 0.3;
    final Paint gold = Paint()
      ..color = spec.primary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4;
    if (level >= 3) {
      canvas.drawCircle(
        center,
        radius * 1.14,
        Paint()..color = spec.primary.withValues(alpha: 0.14),
      );
    }
    canvas.drawCircle(center, radius, gold);
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-0.36);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset.zero,
        width: radius * 1.38,
        height: radius * 2,
      ),
      gold,
    );
    canvas.rotate(0.72);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset.zero,
        width: radius * 1.38,
        height: radius * 2,
      ),
      Paint()
        ..color = spec.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );
    canvas.restore();
    canvas.drawLine(
      Offset(center.dx, center.dy - radius * 1.1),
      Offset(center.dx, center.dy + radius * 1.25),
      gold..strokeWidth = 2.8,
    );
    canvas.drawLine(
      Offset(center.dx - radius * 0.45, center.dy),
      Offset(center.dx + radius * 0.45, center.dy),
      gold,
    );
    if (level >= 2) {
      for (int index = 0; index < 5; index += 1) {
        final double angle = -1.2 + index * 0.48;
        canvas.drawLine(
          center,
          center + Offset(math.cos(angle), math.sin(angle)) * radius * 1.35,
          Paint()
            ..color = spec.accent.withValues(alpha: 0.6)
            ..strokeWidth = 1.4,
        );
      }
    }
  }

  void _paintMinecraftEquipment(Canvas canvas, Size size) {
    final List<Color> materials = <Color>[
      const Color(0xFF9B6B3D),
      const Color(0xFF7D8388),
      const Color(0xFFD7DDE2),
      seed.isEven ? const Color(0xFF50D6E7) : const Color(0xFFD7A737),
    ];
    final Color material = materials[level - 1];
    final Paint tool = Paint()..color = material;
    final Paint outline = Paint()
      ..color = const Color(0xFF28251F)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    if (level >= 4) {
      canvas.drawCircle(
        Offset(size.width * 0.5, size.height * 0.5),
        size.width * 0.35,
        Paint()..color = const Color(0x335C3AA8),
      );
    }
    if (seed % 3 == 0) {
      // Pickaxe.
      canvas.drawLine(
        Offset(size.width * 0.27, size.height * 0.76),
        Offset(size.width * 0.68, size.height * 0.34),
        Paint()
          ..color = const Color(0xFF725033)
          ..strokeWidth = 5,
      );
      final Path head = Path()
        ..moveTo(size.width * 0.42, size.height * 0.22)
        ..quadraticBezierTo(
          size.width * 0.68,
          size.height * 0.16,
          size.width * 0.82,
          size.height * 0.42,
        )
        ..quadraticBezierTo(
          size.width * 0.63,
          size.height * 0.34,
          size.width * 0.37,
          size.height * 0.42,
        )
        ..close();
      canvas.drawPath(head, tool);
      canvas.drawPath(head, outline);
    } else if (seed % 3 == 1) {
      // Sword.
      final Path blade = Path()
        ..moveTo(size.width * 0.29, size.height * 0.69)
        ..lineTo(size.width * 0.67, size.height * 0.24)
        ..lineTo(size.width * 0.79, size.height * 0.34)
        ..lineTo(size.width * 0.37, size.height * 0.77)
        ..close();
      canvas.drawPath(blade, tool);
      canvas.drawPath(blade, outline);
      canvas.drawLine(
        Offset(size.width * 0.25, size.height * 0.83),
        Offset(size.width * 0.39, size.height * 0.68),
        Paint()
          ..color = const Color(0xFF674429)
          ..strokeWidth = 6,
      );
    } else {
      // Shield.
      final Path shield = Path()
        ..moveTo(size.width * 0.5, size.height * 0.18)
        ..lineTo(size.width * 0.79, size.height * 0.3)
        ..lineTo(size.width * 0.73, size.height * 0.67)
        ..lineTo(size.width * 0.5, size.height * 0.84)
        ..lineTo(size.width * 0.27, size.height * 0.67)
        ..lineTo(size.width * 0.21, size.height * 0.3)
        ..close();
      canvas.drawPath(shield, tool);
      canvas.drawPath(shield, outline);
      canvas.drawLine(
        Offset(size.width * 0.5, size.height * 0.28),
        Offset(size.width * 0.5, size.height * 0.72),
        outline,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TaskAvatarPainter oldDelegate) {
    return oldDelegate.spec.id != spec.id || oldDelegate.seed != seed || oldDelegate.level != level;
  }
}
