import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum UiSoundEffect {
  // Phase-two feedback set.
  newTask,
  notify,
  arrive,
  leave,
  editTime,
  copySentence,
  scanStart,
  scanOk,
  scanFail,
  shutter,
  batteryOk,
  wechatSent,
  pdfDone,
  warnResetDelete,
  teachNext,
  teachPrev,
  themeSwitch,
  // Legacy names retained for unused first-stage widgets.
  tap,
  stoneDig,
  woodDig,
  chestOpen,
}

extension UiSoundEffectFile on UiSoundEffect {
  String get fileName {
    return switch (this) {
      UiSoundEffect.newTask => 'new_task',
      UiSoundEffect.notify => 'notify',
      UiSoundEffect.arrive => 'arrive',
      UiSoundEffect.leave => 'leave',
      UiSoundEffect.editTime => 'edit_time',
      UiSoundEffect.copySentence => 'copy_sentence',
      UiSoundEffect.scanStart => 'scan_start',
      UiSoundEffect.scanOk => 'scan_ok',
      UiSoundEffect.scanFail => 'scan_fail',
      UiSoundEffect.shutter => 'shutter',
      UiSoundEffect.batteryOk => 'battery_ok',
      UiSoundEffect.wechatSent => 'wechat_sent',
      UiSoundEffect.pdfDone => 'pdf_done',
      UiSoundEffect.warnResetDelete => 'warn_reset_delete',
      UiSoundEffect.teachNext => 'teach_next',
      UiSoundEffect.teachPrev => 'teach_prev',
      UiSoundEffect.themeSwitch => 'theme_switch',
      UiSoundEffect.tap => 'ui_tap',
      UiSoundEffect.stoneDig => 'stone_dig',
      UiSoundEffect.woodDig => 'wood_dig',
      UiSoundEffect.chestOpen => 'chest_open',
    };
  }

  bool get isLegacy => switch (this) {
    UiSoundEffect.tap ||
    UiSoundEffect.stoneDig ||
    UiSoundEffect.woodDig ||
    UiSoundEffect.chestOpen => true,
    _ => false,
  };
}

abstract interface class UiSoundBackend {
  Future<void> initialize(String themeId);

  Future<void> loadTheme(String themeId);

  Future<void> play(UiSoundEffect effect, {double volume});

  Future<void> dispose();
}

class AudioPlayersSoundBackend implements UiSoundBackend {
  final Map<UiSoundEffect, AudioPlayer> _players = <UiSoundEffect, AudioPlayer>{};
  String? _themeId;

  @override
  Future<void> initialize(String themeId) async {
    try {
      await AudioPlayer.global.setAudioContext(
        AudioContextConfig(respectSilence: true).build(),
      );
    } catch (_) {
      // Some test and desktop hosts do not expose a global audio session.
    }
    await loadTheme(themeId);
  }

  @override
  Future<void> loadTheme(String themeId) async {
    if (_themeId == themeId && _players.isNotEmpty) {
      return;
    }
    await _disposePlayers();
    _themeId = themeId;
    final Iterable<UiSoundEffect> themed = UiSoundEffect.values.where(
      (UiSoundEffect effect) => !effect.isLegacy,
    );
    await Future.wait(
      themed.map((UiSoundEffect effect) async {
        final AudioPlayer player = AudioPlayer(
          playerId: 'ledger_${themeId}_${effect.name}',
        );
        try {
          await player.setPlayerMode(PlayerMode.lowLatency);
          await player.setReleaseMode(ReleaseMode.stop);
          await player.setVolume(0.72);
          await player.setSource(
            AssetSource('audio/$themeId/${effect.fileName}.wav'),
          );
          _players[effect] = player;
        } catch (_) {
          await player.dispose();
        }
      }),
    );
    for (final UiSoundEffect effect in UiSoundEffect.values.where(
      (UiSoundEffect effect) => effect.isLegacy,
    )) {
      final AudioPlayer player = AudioPlayer(
        playerId: 'ledger_legacy_${effect.name}',
      );
      try {
        await player.setPlayerMode(PlayerMode.lowLatency);
        await player.setReleaseMode(ReleaseMode.stop);
        await player.setVolume(0.6);
        await player.setSource(AssetSource('audio/${effect.fileName}.wav'));
        _players[effect] = player;
      } catch (_) {
        await player.dispose();
      }
    }
  }

  @override
  Future<void> play(UiSoundEffect effect, {double volume = 0.72}) async {
    final AudioPlayer? player = _players[effect];
    if (player == null) {
      return;
    }
    await player.stop();
    await player.setVolume(volume);
    await player.resume();
  }

  Future<void> _disposePlayers() async {
    final List<AudioPlayer> current = _players.values.toList(growable: false);
    _players.clear();
    await Future.wait(current.map((AudioPlayer player) => player.dispose()));
  }

  @override
  Future<void> dispose() async {
    _themeId = null;
    await _disposePlayers();
  }
}

class SoundEffectService extends ChangeNotifier {
  SoundEffectService({UiSoundBackend? backend}) : _backend = backend ?? AudioPlayersSoundBackend();

  static final SoundEffectService instance = SoundEffectService();
  static const String supportedThemeId = 'apple';

  final UiSoundBackend _backend;
  bool _ready = false;
  bool _enabled = true;
  bool _hapticsEnabled = true;
  double _volume = 0.72;
  String _themeId = 'apple';

  bool get enabled => _enabled;
  bool get hapticsEnabled => _hapticsEnabled;
  bool get ready => _ready;
  double get volume => _volume;
  String get themeId => _themeId;

  Future<void> initialize({String themeId = supportedThemeId}) async {
    _themeId = supportedThemeId;
    try {
      await _backend.initialize(supportedThemeId);
      _ready = true;
    } catch (_) {
      _ready = false;
    }
    notifyListeners();
  }

  Future<void> loadTheme(String themeId) async {
    // Only the Apple sound pack ships with the current product. Legacy theme
    // identifiers are accepted for compatibility but normalize to Apple.
    if (_themeId == supportedThemeId && _ready) {
      return;
    }
    _themeId = supportedThemeId;
    try {
      if (!_ready) {
        await _backend.initialize(supportedThemeId);
      } else {
        await _backend.loadTheme(supportedThemeId);
      }
      _ready = true;
    } catch (_) {
      _ready = false;
    }
    notifyListeners();
  }

  Future<void> play(
    UiSoundEffect effect, {
    bool haptic = true,
    double? volume,
  }) async {
    if (!_enabled) {
      return;
    }
    try {
      if (_ready) {
        await _backend.play(effect, volume: volume ?? _volume);
      }
    } catch (_) {
      // Feedback failures never interrupt a field workflow.
    }
    if (haptic && _hapticsEnabled) {
      await _performHaptic(effect);
    }
  }

  void playUnawaited(
    UiSoundEffect effect, {
    bool haptic = true,
    double? volume,
  }) {
    unawaited(play(effect, haptic: haptic, volume: volume));
  }

  Future<void> _performHaptic(UiSoundEffect effect) async {
    try {
      switch (effect) {
        case UiSoundEffect.warnResetDelete:
        case UiSoundEffect.scanFail:
          await HapticFeedback.heavyImpact();
        case UiSoundEffect.newTask:
        case UiSoundEffect.notify:
        case UiSoundEffect.arrive:
        case UiSoundEffect.leave:
        case UiSoundEffect.pdfDone:
        case UiSoundEffect.themeSwitch:
          await HapticFeedback.mediumImpact();
        default:
          await HapticFeedback.selectionClick();
      }
    } catch (_) {
      // Haptics are optional and may be unavailable in tests/desktop hosts.
    }
  }

  Future<void> setEnabled(bool value) async {
    if (_enabled == value) {
      return;
    }
    _enabled = value;
    notifyListeners();
  }

  Future<void> setHapticsEnabled(bool value) async {
    if (_hapticsEnabled == value) {
      return;
    }
    _hapticsEnabled = value;
    notifyListeners();
  }

  void setVolume(double value) {
    _volume = value.clamp(0.0, 1.0);
    notifyListeners();
  }

  Future<void> disposeService() async {
    _ready = false;
    try {
      await _backend.dispose();
    } catch (_) {
      // Ignore platform disposal failures during shutdown.
    }
  }
}
