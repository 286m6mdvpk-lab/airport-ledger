import 'package:airport_ledger/services/sound_effect_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _SoundBackendFake implements UiSoundBackend {
  int initializeCount = 0;
  int disposeCount = 0;
  final List<UiSoundEffect> played = <UiSoundEffect>[];
  bool throwOnPlay = false;

  @override
  Future<void> initialize() async {
    initializeCount += 1;
  }

  @override
  Future<void> play(UiSoundEffect effect) async {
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
  test('does not play before initialization', () async {
    final _SoundBackendFake backend = _SoundBackendFake();
    final SoundEffectService service = SoundEffectService(backend: backend);

    await service.play(UiSoundEffect.tap);

    expect(backend.played, isEmpty);
  });

  test('preloads and plays the requested block sound', () async {
    final _SoundBackendFake backend = _SoundBackendFake();
    final SoundEffectService service = SoundEffectService(backend: backend);

    await service.initialize();
    await service.play(UiSoundEffect.stoneDig);
    await service.play(UiSoundEffect.woodDig);
    await service.play(UiSoundEffect.chestOpen);

    expect(service.ready, isTrue);
    expect(backend.initializeCount, 1);
    expect(
      backend.played,
      <UiSoundEffect>[
        UiSoundEffect.stoneDig,
        UiSoundEffect.woodDig,
        UiSoundEffect.chestOpen,
      ],
    );
  });

  test('mute and backend errors never break a button action', () async {
    final _SoundBackendFake backend = _SoundBackendFake()..throwOnPlay = true;
    final SoundEffectService service = SoundEffectService(backend: backend);
    await service.initialize();

    await expectLater(service.play(UiSoundEffect.tap), completes);

    service.setEnabled(false);
    backend.throwOnPlay = false;
    await service.play(UiSoundEffect.chestOpen);
    expect(backend.played, isEmpty);
  });
}
