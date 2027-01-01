import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';

import 'db/task_dao.dart';
import 'friday/friday_assistant_controller.dart';
import 'friday/friday_feature.dart';
import 'friday/friday_platform_factory.dart';
import 'friday/friday_scope.dart';
import 'friday/friday_task_gateway.dart';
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
  final ThemeController themeController = ThemeController();
  final AppVisionBackend visionBackend = AppVisionBackend.create();
  final TaskDao taskDao = TaskDao();
  final TaskRepository taskRepository = TaskRepository(taskDao);
  final AccountService accountService = AccountService(
    photoLoader: taskRepository.loadPhotos,
  );
  final TaskViewModel viewModel = TaskViewModel(
    taskDao: taskDao,
    visionApi: visionBackend.engine,
    reminderService: reminderService,
    photoStorage: PhotoStorage(),
    clipboardWriter: const SystemClipboardWriter(),
    repository: taskRepository,
    accountService: accountService,
  );
  FridayAssistantController? fridayController;
  if (FridayFeature.enabled) {
    fridayController = FridayAssistantController(
      tasks: LedgerFridayTaskGateway(viewModel),
      platform: createFridayPlatformService(preview: FridayFeature.preview),
    );
  }

  runApp(
    AirportLedgerApp(
      viewModel: viewModel,
      themeController: themeController,
      offlineModelAvailable: visionBackend.isModelAvailable,
      accountService: accountService,
      fridayController: fridayController,
    ),
  );
  unawaited(
    _initializeInBackground(
      reminderService: reminderService,
      themeController: themeController,
      accountService: accountService,
      viewModel: viewModel,
      fridayController: fridayController,
    ),
  );
}

Future<void> _initializeInBackground({
  required ReminderService reminderService,
  required ThemeController themeController,
  required AccountService accountService,
  required TaskViewModel viewModel,
  FridayAssistantController? fridayController,
}) async {
  // The Flutter shell is already visible before any plugin, network, database
  // or audio initialization starts. Feedback initialization never blocks UI.
  unawaited(
    reminderService.initialize().catchError((Object _) => false),
  );
  unawaited(
    themeController
        .load()
        .then((_) async {
          try {
            await SoundEffectService.instance
                .initialize(themeId: themeController.theme.assetId)
                .timeout(const Duration(seconds: 8));
            await SoundEffectService.instance.setEnabled(
              themeController.soundEnabled,
            );
            await SoundEffectService.instance.setHapticsEnabled(
              themeController.hapticsEnabled,
            );
          } catch (_) {
            // Audio is optional and must never delay the ledger.
          }
        })
        .catchError((Object _) {}),
  );
  unawaited(accountService.load().catchError((Object _) {}));
  if (fridayController != null) {
    unawaited(fridayController.initialize().catchError((Object _) {}));
  }
  try {
    await viewModel.initialize().timeout(const Duration(seconds: 15));
  } on TimeoutException {
    viewModel.failInitialization(
      const TaskOperationException('本地台账初始化超过 15 秒，请刷新页面重试'),
    );
  } catch (error) {
    viewModel.failInitialization(
      TaskOperationException('本地台账初始化失败：$error'),
    );
  }
}

class AirportLedgerApp extends StatefulWidget {
  const AirportLedgerApp({
    super.key,
    required this.viewModel,
    required this.themeController,
    this.offlineModelAvailable,
    this.accountService,
    this.fridayController,
  });

  final TaskViewModel viewModel;
  final ThemeController themeController;
  final Future<bool> Function()? offlineModelAvailable;
  final AccountService? accountService;
  final FridayAssistantController? fridayController;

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
        final Widget app = AppThemeScope(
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
        final FridayAssistantController? friday = widget.fridayController;
        return friday == null ? app : FridayScope(controller: friday, child: app);
      },
    );
  }
}
