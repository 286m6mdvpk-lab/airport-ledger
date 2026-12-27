import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AppThemeId { apple }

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

  static const AppThemeSpec appleLight = AppThemeSpec(
    id: AppThemeId.apple,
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
    id: AppThemeId.apple,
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

  /// Compatibility alias for older tests and local code.
  static const AppThemeSpec rose = appleLight;

  static const List<AppThemeSpec> all = <AppThemeSpec>[appleLight];

  static AppThemeSpec fromId(AppThemeId id) => appleLight;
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
  AppThemeId _themeId = AppThemeId.apple;
  AppAppearanceMode _appearanceMode = AppAppearanceMode.system;
  Brightness _platformBrightness = Brightness.light;
  bool _soundEnabled = true;
  bool _hapticsEnabled = true;

  AppThemeId get themeId => _themeId;
  AppAppearanceMode get appearanceMode => _appearanceMode;

  AppThemeSpec get theme {
    final bool useDark = switch (_appearanceMode) {
      AppAppearanceMode.system => _platformBrightness == Brightness.dark,
      AppAppearanceMode.light => false,
      AppAppearanceMode.dark => true,
    };
    return useDark ? AppThemeSpec.appleDark : AppThemeSpec.appleLight;
  }

  bool get soundEnabled => _soundEnabled;
  bool get hapticsEnabled => _hapticsEnabled;

  Future<void> load() async {
    final String? storedAppearance = await _store.read(appearanceKey);
    _appearanceMode = AppAppearanceMode.values.firstWhere(
      (AppAppearanceMode value) => value.name == storedAppearance,
      orElse: () => AppAppearanceMode.system,
    );
    // Older builds may have saved other skin names. They are intentionally
    // ignored and migrated to the single Apple appearance.
    _themeId = AppThemeId.apple;
    _soundEnabled = (await _store.read(soundKey)) != 'false';
    _hapticsEnabled = (await _store.read(hapticKey)) != 'false';
    notifyListeners();
  }

  /// Kept for API compatibility. The product no longer has skin switching.
  Future<void> setTheme(AppThemeId value) async {
    if (_themeId == AppThemeId.apple) {
      return;
    }
    _themeId = AppThemeId.apple;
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
    return context.dependOnInheritedWidgetOfExactType<AppThemeScope>()?.notifier?.theme ??
        AppThemeSpec.appleLight;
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
    scaffoldBackgroundColor: spec.backgroundBottom,
    appBarTheme: AppBarTheme(
      centerTitle: false,
      backgroundColor: Colors.transparent,
      foregroundColor: spec.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
        color: spec.text,
        fontSize: 20,
        fontWeight: FontWeight.w800,
      ),
    ),
    cardTheme: CardThemeData(
      color: spec.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(
          color: spec.border.withValues(alpha: 0.32),
          width: spec.borderWidth,
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(44, 46),
        backgroundColor: spec.primary,
        foregroundColor: scheme.onPrimary,
        shape: RoundedRectangleBorder(borderRadius: radius),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(44, 46),
        foregroundColor: spec.primary,
        backgroundColor: spec.primary.withValues(alpha: 0.10),
        side: BorderSide(color: spec.border.withValues(alpha: 0.25)),
        shape: RoundedRectangleBorder(borderRadius: radius),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: spec.primary,
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: spec.surfaceAlt,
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
        borderSide: BorderSide(color: spec.accent, width: 2),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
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
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[spec.backgroundTop, spec.backgroundBottom],
        ).createShader(rect),
    );
    // A restrained system-blue bloom adds depth without entering content.
    final Paint bloom = Paint()
      ..shader =
          RadialGradient(
            colors: <Color>[
              spec.primary.withValues(
                alpha: spec.brightness == Brightness.dark ? 0.10 : 0.055,
              ),
              spec.primary.withValues(alpha: 0),
            ],
          ).createShader(
            Rect.fromCircle(
              center: Offset(size.width * 0.88, size.height * 0.08),
              radius: size.shortestSide * 0.55,
            ),
          );
    canvas.drawRect(rect, bloom);
  }

  @override
  bool shouldRepaint(covariant ThemeBackdropPainter oldDelegate) {
    return oldDelegate.spec.brightness != spec.brightness || oldDelegate.scene != scene;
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
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color ?? (accent ? spec.surfaceAlt : spec.surface),
        borderRadius: BorderRadius.circular(spec.cardRadius),
        border: Border.all(
          color: spec.border.withValues(alpha: 0.28),
          width: spec.borderWidth,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(
              alpha: spec.brightness == Brightness.dark ? 0.25 : 0.07,
            ),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Padding(padding: padding, child: child),
    );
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
    final String glyph = const <String>['◇', '◆', '✦', '✹'][safeLevel - 1];
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 8,
        vertical: compact ? 3 : 5,
      ),
      decoration: BoxDecoration(
        color: spec.primary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: spec.primary.withValues(alpha: 0.45)),
      ),
      child: Text(
        '$glyph Lv.$safeLevel',
        style: TextStyle(
          color: spec.primary,
          fontSize: compact ? 11 : 12,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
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
    final int safeLevel = level.clamp(1, 4);
    final List<List<Color>> gradients = <List<Color>>[
      const <Color>[Color(0xFF64B9FF), Color(0xFF007AFF)],
      const <Color>[Color(0xFF7D7AFF), Color(0xFF5856D6)],
      const <Color>[Color(0xFF5ED487), Color(0xFF28A745)],
      const <Color>[Color(0xFFFFB65C), Color(0xFFFF8A00)],
    ];
    final List<Color> colors = gradients[(seed + safeLevel - 1) % gradients.length];
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
        borderRadius: BorderRadius.circular(size * 0.27),
        border: Border.all(
          color: Colors.white.withValues(
            alpha: spec.brightness == Brightness.dark ? 0.16 : 0.58,
          ),
          width: 1.2,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: colors.last.withValues(alpha: 0.26),
            blurRadius: size * 0.18,
            offset: Offset(0, size * 0.06),
          ),
        ],
      ),
      child: Center(
        child: Text(
          const <String>['◇', '◆', '✦', '✹'][safeLevel - 1],
          style: TextStyle(
            color: Colors.white,
            fontSize: size * 0.36,
            fontWeight: FontWeight.w900,
          ),
        ),
      ),
    );
  }
}
