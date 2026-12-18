import 'dart:collection';
import 'dart:math' as math;

import '../models/task.dart';
import 'paddle_ocr_backend.dart';

class FormOcrParseResult {
  const FormOcrParseResult({
    required this.fields,
    required this.matchedFieldCount,
    required this.anchorCount,
    required this.averageConfidence,
    required this.minimumConfidence,
    required this.text,
  });

  final TaskFields fields;
  final int matchedFieldCount;
  final int anchorCount;
  final double averageConfidence;
  final double minimumConfidence;
  final String text;

  bool get isUsable =>
      fields.flightNo.isNotEmpty ||
      fields.aircraftNo.isNotEmpty ||
      (fields.flightDate.isNotEmpty && fields.gate.isNotEmpty);
}

class FormOcrParser {
  const FormOcrParser();

  static const Map<String, String> _flightPrefixAirline = <String, String>{
    'ZH': '深圳航空',
    'CZ': '南方航空',
    'MU': '东方航空',
    'CA': '中国国际航空',
    'FM': '上海航空',
    'HU': '海南航空',
    'MF': '厦门航空',
    'SC': '山东航空',
    '3U': '四川航空',
    'HO': '吉祥航空',
    '9C': '春秋航空',
    'JD': '首都航空',
    'GS': '天津航空',
    'EU': '成都航空',
    'KY': '昆明航空',
    'GJ': '长龙航空',
    'G5': '华夏航空',
    'PN': '西部航空',
    '8L': '祥鹏航空',
    'KN': '中国联合航空',
    'FU': '福州航空',
    'UQ': '乌鲁木齐航空',
    'GX': '北部湾航空',
    'DR': '瑞丽航空',
    'QW': '青岛航空',
    'DZ': '东海航空',
    'A6': '湖南航空',
  };

  static const List<String> _securityRoster = <String>[
    '黄冠智',
    '楚浩天',
    '黄剑彬',
    '李波',
    '姚代霞',
    '葛淳昌',
    '冯坤',
    '王俊博',
    '王旭',
    '郑玥',
    '肖亚飞',
    '赵鹏',
    '蒯嘉慧',
    '鲁钰',
  ];

  static const List<String> _groundRoster = <String>[
    '高怡',
    '施崇丽',
    '唐兴海',
    '蔡海芯',
    '胡正初',
    '戴苗',
    '江飞',
  ];

  static const List<String> _carrierRoster = <String>[
    '蔡静怡',
    '葛慧',
    '张权',
    '吴俊松',
    '王鲲鹏',
    '雷仕玲',
    '刘欢',
    '刘康林',
    '陈斐',
    '袁文欣',
    '吴德智',
    '钟文',
    '何紫晨',
    '唐永丽',
    '黄荣权',
    '郭鹏凯',
    '魏冰冰',
    '许雪晴',
    '王碧',
    '白丽君',
    '刘春芳',
    '邱莹',
    '邓一元',
    '谢辉',
    '陈斐',
  ];

  static const Set<String> _noGroundStaffAirlines = <String>{
    '深圳航空',
    '南方航空',
  };

  FormOcrParseResult parse(List<OfflineOcrRegion> regions) {
    final List<_OcrLine> lines = regions
        .where((OfflineOcrRegion region) => region.text.trim().isNotEmpty)
        .map(_OcrLine.new)
        .toList(growable: false);
    if (lines.isEmpty) {
      return const FormOcrParseResult(
        fields: TaskFields(),
        matchedFieldCount: 0,
        anchorCount: 0,
        averageConfidence: 0,
        minimumConfidence: 0,
        text: '',
      );
    }

    final String compact = lines.map((_OcrLine line) => line.compact).join('\n');
    final String upper = compact.toUpperCase();

    String airline = _parseAirline(upper);
    final _FlightMatch? flight = _parseFlightNumber(upper);
    if (flight != null && airline.isEmpty) {
      airline = _flightPrefixAirline[flight.prefix] ?? '';
    }
    final String aircraftNo = _parseAircraftNo(upper);
    final String flightDate = _parseFlightDate(upper);
    final String gate = _parseGate(upper);
    final (int baggageCount, int staffCount, bool hasCountData) = _parseCounts(lines);
    final List<String> securityStaff = _findNames(
      lines,
      _securityRoster,
      maxMatches: 4,
    );
    final List<String> groundNames = _findNames(
      lines,
      _groundRoster,
      maxMatches: 1,
    );
    final String groundStaff = _noGroundStaffAirlines.contains(airline) || groundNames.isEmpty
        ? ''
        : groundNames.first;
    final List<String> carrierNames = _findNames(
      lines,
      _carrierRoster,
      maxMatches: 1,
    );
    final String carrierRep = carrierNames.isEmpty ? '' : carrierNames.first;

    final TaskFields fields = TaskFields(
      airline: airline,
      flightDate: normalizeFlightDate(flightDate),
      flightNo: flight?.value ?? '',
      aircraftNo: normalizeAircraftNo(aircraftNo),
      gate: gate,
      baggageCount: baggageCount,
      staffCount: staffCount,
      securityStaff: securityStaff,
      groundStaff: groundStaff,
      carrierRep: carrierRep,
      remark: '',
    );
    final int matchedFieldCount = <bool>[
      airline.isNotEmpty,
      flightDate.isNotEmpty,
      flight?.value.isNotEmpty ?? false,
      aircraftNo.isNotEmpty,
      gate.isNotEmpty,
      hasCountData,
      securityStaff.isNotEmpty,
      groundStaff.isNotEmpty,
      carrierRep.isNotEmpty,
    ].where((bool matched) => matched).length;
    final int anchorCount = <bool>[
      flightDate.isNotEmpty,
      flight?.value.isNotEmpty ?? false,
      aircraftNo.isNotEmpty,
      gate.isNotEmpty,
    ].where((bool matched) => matched).length;
    final List<double> confidences = lines
        .where((_OcrLine line) => line.confidence > 0)
        .map((_OcrLine line) => line.confidence)
        .toList(growable: false);
    final double average = confidences.isEmpty
        ? 0
        : confidences.reduce((a, b) => a + b) / confidences.length;
    final double minimum = confidences.isEmpty ? 0 : confidences.reduce(math.min);

    return FormOcrParseResult(
      fields: fields,
      matchedFieldCount: matchedFieldCount,
      anchorCount: anchorCount,
      averageConfidence: average,
      minimumConfidence: minimum,
      text: compact,
    );
  }

  String _parseAirline(String text) {
    const Map<String, List<String>> aliases = <String, List<String>>{
      '深圳航空': <String>['深圳航空', '深航', '澤圳航空', '深圳航宝'],
      '南方航空': <String>['南方航空', '南航空', '南航', '南古航空'],
      '东方航空': <String>['东方航空', '东航'],
      '中国国际航空': <String>['中国国际航空', '中国国航', '国航'],
      '海南航空': <String>['海南航空', '海航'],
      '厦门航空': <String>['厦门航空'],
      '四川航空': <String>['四川航空'],
      '山东航空': <String>['山东航空'],
      '吉祥航空': <String>['吉祥航空'],
      '春秋航空': <String>['春秋航空'],
    };
    for (final MapEntry<String, List<String>> entry in aliases.entries) {
      if (entry.value.any(text.contains)) {
        return entry.key;
      }
    }
    return '';
  }

  _FlightMatch? _parseFlightNumber(String text) {
    final String corrected = text
        .replaceAll(' ', '')
        .replaceAll('·', '')
        .replaceAll('－', '-')
        .replaceAll('—', '-');
    final RegExp standard = RegExp(
      r'(ZH|CZ|MU|CA|FM|HU|MF|SC|3U|HO|9C|JD|GS|EU|KY|GJ|G5|PN|8L|KN|FU|UQ|GX|DR|QW|DZ|A6)(\d{3,4})(?!\d)',
    );
    final RegExpMatch? match = standard.firstMatch(corrected);
    if (match != null) {
      final String prefix = match.group(1)!;
      return _FlightMatch(prefix, '$prefix${match.group(2)}');
    }
    final RegExp c2 = RegExp(r'C[2Z](\d{4})');
    final RegExpMatch? c2Match = c2.firstMatch(corrected);
    if (c2Match != null) {
      return _FlightMatch('CZ', 'CZ${c2Match.group(1)}');
    }
    final RegExp zH = RegExp(r'Z[H8](\d{4})');
    final RegExpMatch? zhMatch = zH.firstMatch(corrected);
    if (zhMatch != null) {
      return _FlightMatch('ZH', 'ZH${zhMatch.group(1)}');
    }
    final RegExp zhConfused = RegExp(r'(?:2H|24)(\d{4})(?!\d)');
    final RegExpMatch? zhConfusedMatch = zhConfused.firstMatch(corrected);
    if (zhConfusedMatch != null) {
      return _FlightMatch('ZH', 'ZH${zhConfusedMatch.group(1)}');
    }
    return null;
  }

  String _parseAircraftNo(String text) {
    final RegExp aircraft = RegExp(
      r'(?:B[\-—一]?([A-Z0-9]{4})|8[\-—一]([A-Z0-9]{4}))',
    );
    final RegExpMatch? match = aircraft.firstMatch(text);
    if (match == null) {
      return '';
    }
    final String registration = match.group(1) ?? match.group(2)!;
    return 'B-$registration';
  }

  String _parseFlightDate(String text) {
    final String yearCorrected = text.replaceAllMapped(
      RegExp(r'(?<!\d)(?:220(\d)|2?20(\d))(?=\D)'),
      (Match match) {
        final String lastDigit = match.group(1) ?? match.group(2)!;
        return '202$lastDigit';
      },
    );
    final RegExp date = RegExp(
      r'(20\d{2})\D{0,2}(\d{1,2})\D{0,2}(\d{1,2})',
    );
    for (final RegExpMatch match in date.allMatches(yearCorrected)) {
      final int month = int.parse(match.group(2)!);
      final int day = int.parse(match.group(3)!);
      if (month >= 1 && month <= 12 && day >= 1 && day <= 31) {
        return '${match.group(1)}.${month.toString().padLeft(2, '0')}.'
            '${day.toString().padLeft(2, '0')}';
      }
    }
    final RegExp dateJoinedToFlight = RegExp(
      r'(20\d{2})\D{0,2}(\d{1,2})\D{0,2}(\d)(?=\d{4,})',
    );
    for (final RegExpMatch match in dateJoinedToFlight.allMatches(
      yearCorrected,
    )) {
      final int month = int.parse(match.group(2)!);
      final int day = int.parse(match.group(3)!);
      if (month >= 1 && month <= 12 && day >= 1 && day <= 31) {
        return '${match.group(1)}.${month.toString().padLeft(2, '0')}.'
            '${day.toString().padLeft(2, '0')}';
      }
    }
    return '';
  }

  String _parseGate(String text) {
    final RegExp gate = RegExp(r'(5\d{2})([AB8]?)(?!\d)');
    final RegExpMatch? match = gate.firstMatch(text);
    if (match == null) {
      return '';
    }
    final String suffix = match.group(2) == '8' ? 'B' : (match.group(2) ?? '');
    return '${match.group(1)}$suffix';
  }

  (int, int, bool) _parseCounts(List<_OcrLine> lines) {
    for (final _OcrLine line in lines) {
      final String value = line.upper.replaceAll(' ', '');
      final RegExpMatch? arithmetic = RegExp(
        r'^[$Ss]?(\d{1,2})([+＋H])(\d{1,3})$',
      ).firstMatch(value);
      if (arithmetic == null) {
        continue;
      }
      final int first = int.parse(arithmetic.group(1)!);
      final String operator = arithmetic.group(2)!;
      final String second = arithmetic.group(3)!;
      if (operator == 'H') {
        final int staff = int.parse(second[second.length - 1]);
        return (first + 1, staff, true);
      }
      final int secondValue = int.parse(second[0]);
      final int baggage = first + secondValue;
      if (second.length >= 2 && int.parse(second[0]) == baggage) {
        return (baggage, int.parse(second[second.length - 1]), true);
      }
      if (second.length >= 2) {
        return (baggage, int.parse(second[second.length - 1]), true);
      }
      final int? staff = _numericBelowHeader(lines, '保障人员');
      return (baggage, staff ?? 0, staff != null);
    }

    final int? baggage = _numericBelowHeader(lines, '服务行李');
    final int? staff = _numericBelowHeader(lines, '保障人员');
    if (baggage != null || staff != null) {
      return (baggage ?? 0, staff ?? 0, true);
    }
    return (0, 0, false);
  }

  int? _numericBelowHeader(List<_OcrLine> lines, String keyword) {
    final List<_OcrLine> headers = lines
        .where((_OcrLine line) => line.compact.contains(keyword))
        .toList(growable: false);
    if (headers.isEmpty) {
      return null;
    }
    final double headerX =
        headers.map((_OcrLine line) => line.region.centerX).reduce((a, b) => a + b) /
        headers.length;
    final double headerY =
        headers.map((_OcrLine line) => line.region.centerY).reduce((a, b) => a + b) /
        headers.length;
    _OcrLine? nearest;
    double nearestDistance = double.infinity;
    for (final _OcrLine line in lines) {
      if (line.region.centerY <= headerY) {
        continue;
      }
      final RegExpMatch? number = RegExp(r'^\d{1,2}$').firstMatch(line.compact);
      if (number == null) {
        continue;
      }
      final int value = int.parse(number.group(0)!);
      if (value > 99) {
        continue;
      }
      final double dx = line.region.centerX - headerX;
      final double dy = line.region.centerY - headerY;
      final double distance = math.sqrt(dx * dx + dy * dy);
      if (distance < nearestDistance) {
        nearest = line;
        nearestDistance = distance;
      }
    }
    if (nearest == null) {
      return null;
    }
    return int.tryParse(nearest.compact);
  }

  List<String> _findNames(
    List<_OcrLine> lines,
    List<String> roster, {
    required int maxMatches,
  }) {
    final LinkedHashSet<String> found = LinkedHashSet<String>();
    for (final _OcrLine line in lines) {
      if (_containsPrintedLabel(line.compact)) {
        continue;
      }
      for (final String name in roster) {
        if (line.compact.contains(name)) {
          found.add(name);
        } else if (line.compact.length <= name.length + 2 &&
            _editDistance(line.compact, name) <= (name.length <= 2 ? 1 : 2)) {
          found.add(name);
        }
        if (found.length >= maxMatches) {
          return found.toList(growable: false);
        }
      }
    }
    return found.toList(growable: false);
  }

  bool _containsPrintedLabel(String text) {
    const List<String> labels = <String>[
      '工作人员',
      '承运方',
      '服务方',
      '签字日期',
      '登机口',
      '航班',
      '行李',
      '保障人员',
      '航空公司',
      '航司名称',
      '备注',
      '说明',
    ];
    return labels.any(text.contains);
  }

  int _editDistance(String left, String right) {
    final List<int> previous = List<int>.generate(
      right.length + 1,
      (int index) => index,
    );
    for (int i = 0; i < left.length; i += 1) {
      final List<int> current = List<int>.filled(right.length + 1, 0);
      current[0] = i + 1;
      for (int j = 0; j < right.length; j += 1) {
        final int cost = left.codeUnitAt(i) == right.codeUnitAt(j) ? 0 : 1;
        current[j + 1] = math.min(
          math.min(current[j] + 1, previous[j + 1] + 1),
          previous[j] + cost,
        );
      }
      previous.setAll(0, current);
    }
    return previous[right.length];
  }
}

class _FlightMatch {
  const _FlightMatch(this.prefix, this.value);

  final String prefix;
  final String value;
}

class _OcrLine {
  _OcrLine(this.region)
    : compact = region.text
          .toUpperCase()
          .replaceAll(RegExp(r'\s+'), '')
          .replaceAll('，', ',')
          .replaceAll('：', ':');

  final OfflineOcrRegion region;
  final String compact;

  String get upper => compact;
  double get confidence => region.confidence;
}
