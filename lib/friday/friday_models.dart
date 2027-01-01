enum FridayAssistantState {
  standby,
  monitoring,
  recognizing,
  conversing,
  speaking,
}

enum FridayInputSource {
  automatic,
  builtInMicrophone,
  bluetoothHeadsetMicrophone,
  externalBluetoothAdapter,
}

enum FridayOutputSource {
  automatic,
  bluetoothHeadset,
  phoneSpeaker,
}

enum FridayVoiceStyle {
  britishButler,
  calmOperations,
  concise,
  clearHeroine,
  gentleHeroine,
}

enum FridayLogKind { user, assistant, operation, system }

enum FridayPendingActionType {
  notification,
  arrival,
  withdrawal,
  ledger,
  calendarEvent,
}

class FridaySettings {
  const FridaySettings({
    this.wakeWord = 'Friday',
    this.bossName = 'Boss',
    this.ttsEnabled = true,
    this.neuralVoiceEnabled = true,
    this.voiceStyle = FridayVoiceStyle.britishButler,
    this.inputSource = FridayInputSource.automatic,
    this.outputSource = FridayOutputSource.automatic,
    this.sensitivity = 0.56,
    this.listeningEnabled = false,
    this.autoListeningWithBluetooth = false,
    this.weatherCity = '深圳',
    this.dailyBriefingEnabled = true,
    this.dailyBriefingHour = 7,
    this.dailyBriefingMinute = 30,
    this.weekendBriefingEnabled = true,
    this.sharedVisionEnabled = true,
  });

  factory FridaySettings.fromJson(Map<String, dynamic> json) {
    T enumValue<T extends Enum>(List<T> values, Object? raw, T fallback) {
      final String name = raw?.toString() ?? '';
      return values.cast<T?>().firstWhere(
            (T? value) => value?.name == name,
            orElse: () => fallback,
          ) ??
          fallback;
    }

    return FridaySettings(
      wakeWord: (json['wakeWord']?.toString().trim().isNotEmpty ?? false)
          ? json['wakeWord'].toString().trim()
          : 'Friday',
      bossName: (json['bossName']?.toString().trim().isNotEmpty ?? false)
          ? json['bossName'].toString().trim()
          : 'Boss',
      ttsEnabled: json['ttsEnabled'] != false,
      neuralVoiceEnabled: json['neuralVoiceEnabled'] != false,
      voiceStyle: enumValue(
        FridayVoiceStyle.values,
        json['voiceStyle'],
        FridayVoiceStyle.britishButler,
      ),
      inputSource: enumValue(
        FridayInputSource.values,
        json['inputSource'],
        FridayInputSource.automatic,
      ),
      outputSource: enumValue(
        FridayOutputSource.values,
        json['outputSource'],
        FridayOutputSource.automatic,
      ),
      sensitivity: ((json['sensitivity'] as num?)?.toDouble() ?? 0.56).clamp(
        0.15,
        0.95,
      ),
      listeningEnabled: json['listeningEnabled'] == true,
      autoListeningWithBluetooth: json['autoListeningWithBluetooth'] == true,
      weatherCity: json['weatherCity']?.toString().trim().isNotEmpty == true
          ? json['weatherCity'].toString().trim()
          : '深圳',
      dailyBriefingEnabled: json['dailyBriefingEnabled'] != false,
      dailyBriefingHour: ((json['dailyBriefingHour'] as num?)?.toInt() ?? 7).clamp(0, 23),
      dailyBriefingMinute: ((json['dailyBriefingMinute'] as num?)?.toInt() ?? 30).clamp(0, 59),
      weekendBriefingEnabled: json['weekendBriefingEnabled'] != false,
      sharedVisionEnabled: json['sharedVisionEnabled'] != false,
    );
  }

  final String wakeWord;
  final String bossName;
  final bool ttsEnabled;
  final bool neuralVoiceEnabled;
  final FridayVoiceStyle voiceStyle;
  final FridayInputSource inputSource;
  final FridayOutputSource outputSource;
  final double sensitivity;
  final bool listeningEnabled;
  final bool autoListeningWithBluetooth;
  final String weatherCity;
  final bool dailyBriefingEnabled;
  final int dailyBriefingHour;
  final int dailyBriefingMinute;
  final bool weekendBriefingEnabled;
  final bool sharedVisionEnabled;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'wakeWord': wakeWord,
    'bossName': bossName,
    'ttsEnabled': ttsEnabled,
    'neuralVoiceEnabled': neuralVoiceEnabled,
    'voiceStyle': voiceStyle.name,
    'inputSource': inputSource.name,
    'outputSource': outputSource.name,
    'sensitivity': sensitivity,
    'listeningEnabled': listeningEnabled,
    'autoListeningWithBluetooth': autoListeningWithBluetooth,
    'weatherCity': weatherCity,
    'dailyBriefingEnabled': dailyBriefingEnabled,
    'dailyBriefingHour': dailyBriefingHour,
    'dailyBriefingMinute': dailyBriefingMinute,
    'weekendBriefingEnabled': weekendBriefingEnabled,
    'sharedVisionEnabled': sharedVisionEnabled,
  };

  FridaySettings copyWith({
    String? wakeWord,
    String? bossName,
    bool? ttsEnabled,
    bool? neuralVoiceEnabled,
    FridayVoiceStyle? voiceStyle,
    FridayInputSource? inputSource,
    FridayOutputSource? outputSource,
    double? sensitivity,
    bool? listeningEnabled,
    bool? autoListeningWithBluetooth,
    String? weatherCity,
    bool? dailyBriefingEnabled,
    int? dailyBriefingHour,
    int? dailyBriefingMinute,
    bool? weekendBriefingEnabled,
    bool? sharedVisionEnabled,
  }) {
    return FridaySettings(
      wakeWord: wakeWord ?? this.wakeWord,
      bossName: bossName ?? this.bossName,
      ttsEnabled: ttsEnabled ?? this.ttsEnabled,
      neuralVoiceEnabled: neuralVoiceEnabled ?? this.neuralVoiceEnabled,
      voiceStyle: voiceStyle ?? this.voiceStyle,
      inputSource: inputSource ?? this.inputSource,
      outputSource: outputSource ?? this.outputSource,
      sensitivity: sensitivity ?? this.sensitivity,
      listeningEnabled: listeningEnabled ?? this.listeningEnabled,
      autoListeningWithBluetooth: autoListeningWithBluetooth ?? this.autoListeningWithBluetooth,
      weatherCity: weatherCity ?? this.weatherCity,
      dailyBriefingEnabled: dailyBriefingEnabled ?? this.dailyBriefingEnabled,
      dailyBriefingHour: dailyBriefingHour ?? this.dailyBriefingHour,
      dailyBriefingMinute: dailyBriefingMinute ?? this.dailyBriefingMinute,
      weekendBriefingEnabled: weekendBriefingEnabled ?? this.weekendBriefingEnabled,
      sharedVisionEnabled: sharedVisionEnabled ?? this.sharedVisionEnabled,
    );
  }
}

class FridayLogEntry {
  const FridayLogEntry({
    required this.timestamp,
    required this.kind,
    required this.text,
  });

  factory FridayLogEntry.fromJson(Map<String, dynamic> json) {
    final String kindName = json['kind']?.toString() ?? '';
    return FridayLogEntry(
      timestamp: DateTime.fromMillisecondsSinceEpoch(
        (json['timestamp'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
      ),
      kind: FridayLogKind.values.firstWhere(
        (FridayLogKind value) => value.name == kindName,
        orElse: () => FridayLogKind.system,
      ),
      text: json['text']?.toString() ?? '',
    );
  }

  final DateTime timestamp;
  final FridayLogKind kind;
  final String text;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'timestamp': timestamp.millisecondsSinceEpoch,
    'kind': kind.name,
    'text': text,
  };
}

class FridayGateUtterance {
  const FridayGateUtterance({
    required this.gate,
    required this.number,
    this.suffix,
    this.suffixUncertain = false,
  });

  final String gate;
  final int number;
  final String? suffix;
  final bool suffixUncertain;
}

class FridayRadioEvent {
  const FridayRadioEvent({
    required this.type,
    required this.gate,
    required this.capturedAt,
    this.suffixUncertain = false,
  });

  final FridayPendingActionType type;
  final FridayGateUtterance gate;
  final DateTime capturedAt;
  final bool suffixUncertain;
}

class FridayPendingAction {
  const FridayPendingAction({
    required this.type,
    required this.askedAt,
    this.gate,
    this.capturedAt,
    this.attempt = 1,
    this.suffixUncertain = false,
    this.calendarTitle,
    this.calendarStart,
    this.calendarEnd,
  });

  final FridayPendingActionType type;
  final DateTime askedAt;
  final FridayGateUtterance? gate;
  final DateTime? capturedAt;
  final int attempt;
  final bool suffixUncertain;
  final String? calendarTitle;
  final DateTime? calendarStart;
  final DateTime? calendarEnd;

  FridayPendingAction retry() {
    return FridayPendingAction(
      type: type,
      askedAt: DateTime.now(),
      gate: gate,
      capturedAt: capturedAt,
      attempt: attempt + 1,
      suffixUncertain: suffixUncertain,
      calendarTitle: calendarTitle,
      calendarStart: calendarStart,
      calendarEnd: calendarEnd,
    );
  }
}

class FridayCalendarEvent {
  const FridayCalendarEvent({
    required this.title,
    required this.start,
    required this.end,
  });

  final String title;
  final DateTime start;
  final DateTime end;
}

class FridayWeatherSummary {
  const FridayWeatherSummary({
    required this.city,
    required this.temperature,
    required this.apparentTemperature,
    required this.description,
    required this.rainProbability,
    required this.windSpeed,
  });

  final String city;
  final double temperature;
  final double apparentTemperature;
  final String description;
  final int rainProbability;
  final double windSpeed;
}

class FridayNewsItem {
  const FridayNewsItem({
    required this.title,
    required this.link,
    required this.source,
    required this.published,
    required this.summary,
  });

  final String title;
  final String link;
  final String source;
  final String published;
  final String summary;
}
