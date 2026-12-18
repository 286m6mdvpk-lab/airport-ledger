import 'dart:async';

import 'package:audioplayers/audioplayers.dart';

enum UiSoundEffect {
  tap,
  stoneDig,
  woodDig,
  chestOpen,
}

abstract interface class UiSoundBackend {
  Future<void> initialize();

  Future<void> play(UiSoundEffect effect);

  Future<void> dispose();
}

class AudioPlayersSoundBackend implements UiSoundBackend {
  static const Map<UiSoundEffect, String> _assets = <UiSoundEffect, String>{
    UiSoundEffect.tap: 'audio/ui_tap.wav',
    UiSoundEffect.stoneDig: 'audio/stone_dig.wav',
    UiSoundEffect.woodDig: 'audio/wood_dig.wav',
    UiSoundEffect.chestOpen: 'audio/chest_open.wav',
  };

  final Map<UiSoundEffect, AudioPlayer> _players = <UiSoundEffect, AudioPlayer>{};

  @override
  Future<void> initialize() async {
    await Future.wait(
      _assets.entries.map((MapEntry<UiSoundEffect, String> entry) async {
        final AudioPlayer player = AudioPlayer(
          playerId: 'ledger_ui_${entry.key.name}',
        );
        try {
          await player.setPlayerMode(PlayerMode.lowLatency);
          await player.setReleaseMode(ReleaseMode.stop);
          await player.setVolume(0.72);
          await player.setSource(AssetSource(entry.value));
          _players[entry.key] = player;
        } catch (_) {
          await player.dispose();
        }
      }),
    );
  }

  @override
  Future<void> play(UiSoundEffect effect) async {
    final AudioPlayer? player = _players[effect];
    if (player == null) {
      return;
    }
    await player.stop();
    await player.resume();
  }

  @override
  Future<void> dispose() async {
    final List<AudioPlayer> players = _players.values.toList(growable: false);
    _players.clear();
    await Future.wait(players.map((AudioPlayer player) => player.dispose()));
  }
}

class SoundEffectService {
  SoundEffectService({
    UiSoundBackend? backend,
  }) : _backend = backend ?? AudioPlayersSoundBackend();

  static final SoundEffectService instance = SoundEffectService();

  final UiSoundBackend _backend;
  bool _ready = false;
  bool _enabled = true;

  bool get enabled => _enabled;
  bool get ready => _ready;

  Future<void> initialize() async {
    try {
      await _backend.initialize();
      _ready = true;
    } catch (_) {
      _ready = false;
    }
  }

  Future<void> play(UiSoundEffect effect) async {
    if (!_enabled || !_ready) {
      return;
    }
    try {
      await _backend.play(effect);
    } catch (_) {
      // Sound feedback must never block or break a field operation.
    }
  }

  void playUnawaited(UiSoundEffect effect) {
    unawaited(play(effect));
  }

  void setEnabled(bool value) {
    _enabled = value;
  }

  Future<void> dispose() async {
    _ready = false;
    try {
      await _backend.dispose();
    } catch (_) {
      // Ignore platform disposal failures during shutdown.
    }
  }
}
