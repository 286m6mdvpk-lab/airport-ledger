class GateSelection {
  const GateSelection({
    required this.number,
    this.suffix = '',
  }) : assert(number >= minNumber && number <= maxNumber),
       assert(suffix == '' || suffix == 'A' || suffix == 'B');

  static const int minNumber = 500;
  static const int maxNumber = 599;
  static const int defaultNumber = 562;
  static const List<String> suffixes = <String>['', 'A', 'B'];

  final int number;
  final String suffix;

  String get value => '$number$suffix';

  factory GateSelection.parse(
    String raw, {
    int fallbackNumber = defaultNumber,
  }) {
    return tryParse(raw) ?? GateSelection(number: fallbackNumber);
  }

  static GateSelection? tryParse(String raw) {
    final RegExpMatch? match = RegExp(
      r'^\s*(\d{3})\s*([A-Za-z]?)\s*$',
    ).firstMatch(raw);
    if (match == null) {
      return null;
    }
    final int number = int.parse(match.group(1)!);
    final String suffix = match.group(2)!.toUpperCase();
    if (number < minNumber || number > maxNumber || !suffixes.contains(suffix)) {
      return null;
    }
    return GateSelection(number: number, suffix: suffix);
  }

  factory GateSelection.fromTaskGate(String gate) {
    return GateSelection.parse(gate);
  }

  GateSelection step(int delta) {
    final int next = (number + delta).clamp(minNumber, maxNumber).toInt();
    return GateSelection(number: next, suffix: suffix);
  }

  GateSelection withNumber(int value) {
    if (value < minNumber || value > maxNumber) {
      throw RangeError.range(value, minNumber, maxNumber, 'number');
    }
    return GateSelection(number: value, suffix: suffix);
  }

  GateSelection withSuffix(String value) {
    final String normalized = value.trim().toUpperCase();
    if (!suffixes.contains(normalized)) {
      throw ArgumentError.value(
        value,
        'suffix',
        '字母后缀仅支持：无、A、B',
      );
    }
    return GateSelection(number: number, suffix: normalized);
  }
}
