import 'package:airport_ledger/services/sound_effect_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _SoundBackendFake implements UiSoundBackend {
  int initializeCount = 0;
  int disposeCount = 0;
  final List<String> themes = <String>[];
  final List<UiSoundEffect> played = <UiSoundEffect>[];
  bool throwOnPlay = false;

  @override
  Future<void> initialize(String themeId) async {
    initializeCount += 1;
    themes.add(themeId);
  }

  @override
  Future<void> loadTheme(String themeId) async {
    themes.add(themeId);
  }

  @override
  Future<void> play(UiSoundEffect effect, {double volume = 0.72}) async {
    if (throwOnPlay) {
      throw StateError('audio bus unavailable');
    }
    played.add(effect);
  }

  @override
  Future<void> dispose() async {
    disposeCount += 1;
  }
}

void main() {
  test('defaults to enabled sound and haptics', () {
    final SoundEffectService service = SoundEffectService(
      backend: _SoundBackendFake(),
    );
    expect(service.enabled, isTrue);
    expect(service.hapticsEnabled, isTrue);
  });

  test('preloads selected theme and plays themed effect', () async {
    final _SoundBackendFake backend = _SoundBackendFake();
    final SoundEffectService service = SoundEffectService(backend: backend);

    await service.initialize(themeId: 'rose');
    await service.play(UiSoundEffect.newTask, haptic: false);

    expect(service.ready, isTrue);
    expect(backend.initializeCount, 1);
    expect(backend.themes, <String>['rose']);
    expect(backend.played, <UiSoundEffect>[UiSoundEffect.newTask]);
  });

  test('theme switch loads matching sound pack', () async {
    final _SoundBackendFake backend = _SoundBackendFake();
    final SoundEffectService service = SoundEffectService(backend: backend);
    await service.initialize(themeId: 'rose');

    await service.loadTheme('minecraft');
    await service.play(UiSoundEffect.themeSwitch, haptic: false);

    expect(service.themeId, 'minecraft');
    expect(backend.themes, <String>['rose', 'minecraft']);
    expect(backend.played.last, UiSoundEffect.themeSwitch);
  });

  test('global mute prevents playback and backend failure never throws', () async {
    final _SoundBackendFake backend = _SoundBackendFake()..throwOnPlay = true;
    final SoundEffectService service = SoundEffectService(backend: backend);
    await service.initialize(themeId: 'sanrio');

    await expectLater(
      service.play(UiSoundEffect.scanOk, haptic: false),
      completes,
    );

    await service.setEnabled(false);
    backend.throwOnPlay = false;
    await service.play(UiSoundEffect.pdfDone, haptic: false);
    expect(backend.played, isEmpty);
  });
}
