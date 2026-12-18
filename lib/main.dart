import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';

import 'db/task_dao.dart';
import 'pages/home_page.dart';
import 'services/clipboard_service.dart';
import 'services/gate_preference_service.dart';
import 'services/offline_vision_engine.dart';
import 'services/photo_storage.dart';
import 'services/recognition_preferences.dart';
import 'services/recognition_router.dart';
import 'services/reminder_service.dart';
import 'services/settings_service.dart';
import 'services/sound_effect_service.dart';
import 'services/vision_api.dart';
import 'theme/minecraft_theme.dart';
import 'view_models/task_view_model.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final Future<void> soundReady = SoundEffectService.instance.initialize();
  final ReminderService reminderService = ReminderService();
  await reminderService.initialize();
  final SettingsService settingsService = SettingsService();
  const RecognitionPreferenceStore recognitionPreferences = SharedPreferencesRecognitionStore();
  final OfflineVisionEngine offlineEngine = OfflineVisionEngine();
  final RecognitionRouter recognitionRouter = RecognitionRouter(
    cloudEngine: VisionApi(configProvider: settingsService.loadConfig),
    offlineEngine: offlineEngine,
    modeProvider: recognitionPreferences.loadMode,
  );

  final TaskViewModel viewModel = TaskViewModel(
    taskDao: TaskDao(),
    visionApi: recognitionRouter,
    reminderService: reminderService,
    photoStorage: PhotoStorage(),
    clipboardWriter: const SystemClipboardWriter(),
    gatePreferences: const SharedPreferencesGateStore(),
  );
  await viewModel.initialize();
  try {
    await soundReady.timeout(const Duration(milliseconds: 250));
  } on TimeoutException {
    // Sound preloading continues in the background and never delays startup.
  }

  runApp(
    AirportLedgerApp(
      viewModel: viewModel,
      settingsService: settingsService,
      recognitionPreferences: recognitionPreferences,
      offlineModelAvailable: offlineEngine.isModelAvailable,
    ),
  );
}

class AirportLedgerApp extends StatelessWidget {
  const AirportLedgerApp({
    super.key,
    required this.viewModel,
    this.settingsService,
    this.recognitionPreferences,
    this.offlineModelAvailable,
  });

  final TaskViewModel viewModel;
  final VisionSettingsStore? settingsService;
  final RecognitionPreferenceStore? recognitionPreferences;
  final Future<bool> Function()? offlineModelAvailable;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = ColorScheme.fromSeed(
      seedColor: MinecraftColors.grassDark,
      brightness: Brightness.light,
    );
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: '机场安检台账',
      locale: const Locale('zh', 'CN'),
      supportedLocales: const <Locale>[Locale('zh', 'CN')],
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'monospace',
        colorScheme: colorScheme,
        scaffoldBackgroundColor: Colors.transparent,
        appBarTheme: AppBarTheme(
          centerTitle: false,
          backgroundColor: MinecraftColors.skyTop,
          foregroundColor: MinecraftColors.white,
          elevation: 0,
          scrolledUnderElevation: 0,
          titleTextStyle:
              pixelText(
                size: 20,
                color: MinecraftColors.white,
              ).copyWith(
                shadows: const <Shadow>[
                  Shadow(color: Color(0x99000000), offset: Offset(2, 2)),
                ],
              ),
        ),
        dialogTheme: const DialogThemeData(
          backgroundColor: Colors.transparent,
          elevation: 0,
        ),
        bottomSheetTheme: const BottomSheetThemeData(
          backgroundColor: Colors.transparent,
          modalBackgroundColor: Colors.transparent,
          elevation: 0,
        ),
        snackBarTheme: SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          backgroundColor: MinecraftColors.border,
          contentTextStyle: pixelText(
            size: 13,
            color: MinecraftColors.white,
            weight: FontWeight.w700,
          ),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.zero,
            side: BorderSide(
              color: MinecraftColors.gold,
              width: 2,
            ),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: MinecraftColors.white,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 15,
          ),
          enabledBorder: const OutlineInputBorder(
            borderRadius: BorderRadius.zero,
            borderSide: BorderSide(
              color: MinecraftColors.border,
              width: 2.5,
            ),
          ),
          focusedBorder: const OutlineInputBorder(
            borderRadius: BorderRadius.zero,
            borderSide: BorderSide(
              color: MinecraftColors.cyan,
              width: 3,
            ),
          ),
          errorBorder: const OutlineInputBorder(
            borderRadius: BorderRadius.zero,
            borderSide: BorderSide(
              color: MinecraftColors.danger,
              width: 2.5,
            ),
          ),
          focusedErrorBorder: const OutlineInputBorder(
            borderRadius: BorderRadius.zero,
            borderSide: BorderSide(
              color: MinecraftColors.danger,
              width: 3,
            ),
          ),
        ),
      ),
      home: HomePage(
        viewModel: viewModel,
        settingsService: settingsService,
        recognitionPreferences: recognitionPreferences,
        offlineModelAvailable: offlineModelAvailable,
      ),
    );
  }
}
