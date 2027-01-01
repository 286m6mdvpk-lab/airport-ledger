import 'friday_models.dart';

class FridayGateParser {
  const FridayGateParser._();

  static const Map<String, String> _radioDigits = <String, String>{
    '洞': '0',
    '零': '0',
    '〇': '0',
    'O': '0',
    'o': '0',
    '幺': '1',
    '一': '1',
    '二': '2',
    '两': '2',
    '三': '3',
    '四': '4',
    '五': '5',
    '六': '6',
    '七': '7',
    '拐': '7',
    '八': '8',
    '九': '9',
    '0': '0',
    '1': '1',
    '2': '2',
    '3': '3',
    '4': '4',
    '5': '5',
    '6': '6',
    '7': '7',
    '8': '8',
    '9': '9',
  };

  static FridayGateUtterance? findGate(String transcript) {
    final String text = transcript.trim();
    if (text.isEmpty) return null;
    final RegExp pattern = RegExp(
      r'(?:机位|登机口)?\s*([5五][零洞〇Oo幺一二两三四五六七八九拐0-9\s]{2,6})'
      r'(?:\s*(?:([ABab])(?:后缀)?)|([啊阿诶呃额]))?',
    );
    for (final RegExpMatch match in pattern.allMatches(text)) {
      final String rawDigits = (match.group(1) ?? '').replaceAll(
        RegExp(r'\s+'),
        '',
      );
      final StringBuffer digits = StringBuffer();
      for (int index = 0; index < rawDigits.length; index += 1) {
        final String char = rawDigits[index];
        final String? mapped = _radioDigits[char];
        if (mapped != null) {
          digits.write(mapped);
        }
      }
      String normalized = digits.toString();
      if (normalized.length > 3) {
        normalized = normalized.substring(0, 3);
      }
      if (normalized.length != 3) continue;
      final int? number = int.tryParse(normalized);
      if (number == null || number < 500 || number > 599) continue;
      final String? suffix = match.group(2)?.toUpperCase();
      final bool suffixUncertain = match.group(3) != null;
      return FridayGateUtterance(
        gate: '$number${suffix ?? ''}',
        number: number,
        suffix: suffix,
        suffixUncertain: suffixUncertain,
      );
    }
    return null;
  }

  static FridayRadioEvent? detectRadioEvent(
    String transcript, {
    DateTime? now,
  }) {
    final FridayGateUtterance? gate = findGate(transcript);
    if (gate == null) return null;
    final String text = transcript.toLowerCase();
    final DateTime capturedAt = now ?? DateTime.now();
    if (text.contains('撤岗')) {
      return FridayRadioEvent(
        type: FridayPendingActionType.withdrawal,
        gate: gate,
        capturedAt: capturedAt,
        suffixUncertain: gate.suffixUncertain,
      );
    }
    if (text.contains('到岗') || text.contains('已到岗')) {
      return FridayRadioEvent(
        type: FridayPendingActionType.arrival,
        gate: gate,
        capturedAt: capturedAt,
        suffixUncertain: gate.suffixUncertain,
      );
    }
    final bool baggageKeyword = text.contains('溢出行李') || text.contains('手检行李');
    if (baggageKeyword) {
      return FridayRadioEvent(
        type: FridayPendingActionType.notification,
        gate: gate,
        capturedAt: capturedAt,
        suffixUncertain: gate.suffixUncertain,
      );
    }
    return null;
  }

  static bool hasStrongArrivalContext(String transcript) {
    final String text = transcript.toLowerCase();
    return text.contains('调度') || text.contains('溢出行李') || text.contains('手检行李');
  }
}
