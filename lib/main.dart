import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';

import 'db/task_dao.dart';
import 'pages/home_page.dart';
import 'platform/app_vision_backend.dart';
import 'repositories/task_repository.dart';
import 'services/account_service.dart';
import 'services/clipboard_service.dart';
import 'services/photo_storage.dart';
import 'services/reminder_service.dart';
import 'services/sound_effect_service.dart';
import 'theme/app_themes.dart';
import 'view_models/task_view_model.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final ReminderService reminderService = ReminderService();
  await reminderService.initialize();
  final ThemeController themeController = ThemeController();
  await themeController.load();
  await SoundEffectService.instance.initialize(
    themeId: themeController.theme.assetId,
  );
  await SoundEffectService.instance.setEnabled(themeController.soundEnabled);
  await SoundEffectService.instance.setHapticsEnabled(
    themeController.hapticsEnabled,
  );
  final AppVisionBackend visionBackend = AppVisionBackend.create();
  final TaskDao taskDao = TaskDao();
  final TaskRepository taskRepository = TaskRepository(taskDao);
  final AccountService accountService = AccountService(
    photoLoader: taskRepository.loadPhotos,
  );
  await accountService.load();
  final TaskViewModel viewModel = TaskViewModel(
    taskDao: taskDao,
    visionApi: visionBackend.engine,
    reminderService: reminderService,
    photoStorage: PhotoStorage(),
    clipboardWriter: const SystemClipboardWriter(),
    repository: taskRepository,
    accountService: accountService,
  );
  await viewModel.initialize();

  runApp(
    AirportLedgerApp(
      viewModel: viewModel,
      themeController: themeController,
      offlineModelAvailable: visionBackend.isModelAvailable,
      accountService: accountService,
    ),
  );
}

class AirportLedgerApp extends StatefulWidget {
  const AirportLedgerApp({
    super.key,
    required this.viewModel,
    required this.themeController,
    this.offlineModelAvailable,
    this.accountService,
  });

  final TaskViewModel viewModel;
  final ThemeController themeController;
  final Future<bool> Function()? offlineModelAvailable;
  final AccountService? accountService;

  @override
  State<AirportLedgerApp> createState() => _AirportLedgerAppState();
}

class _AirportLedgerAppState extends State<AirportLedgerApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.themeController.updatePlatformBrightness(
      WidgetsBinding.instance.platformDispatcher.platformBrightness,
    );
  }

  @override
  void didChangePlatformBrightness() {
    widget.themeController.updatePlatformBrightness(
      WidgetsBinding.instance.platformDispatcher.platformBrightness,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.themeController,
      builder: (BuildContext context, Widget? child) {
        final AppThemeSpec spec = widget.themeController.theme;
        return AppThemeScope(
          controller: widget.themeController,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            title: '现场安检台账',
            locale: const Locale('zh', 'CN'),
            supportedLocales: const <Locale>[Locale('zh', 'CN')],
            localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: buildAppThemeData(spec),
            themeMode: spec.brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
            darkTheme: buildAppThemeData(AppThemeSpec.appleDark),
            builder: (BuildContext context, Widget? navigator) {
              return ThemeBackdrop(
                spec: spec,
                child: navigator ?? const SizedBox.shrink(),
              );
            },
            home: HomePage(
              viewModel: widget.viewModel,
              offlineModelAvailable: widget.offlineModelAvailable,
              accountService: widget.accountService,
            ),
          ),
        );
      },
    );
  }
}
