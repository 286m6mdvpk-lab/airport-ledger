import 'package:airport_ledger/models/task.dart';
import 'package:airport_ledger/services/form_ocr_parser.dart';
import 'package:airport_ledger/services/paddle_ocr_backend.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  OfflineOcrRegion region(String text, double x, double y) {
    return OfflineOcrRegion(
      text: text,
      confidence: 0.99,
      points: <Offset>[
        Offset(x - 20, y - 8),
        Offset(x + 20, y - 8),
        Offset(x + 20, y + 8),
        Offset(x - 20, y + 8),
      ],
    );
  }

  test('flight prefix derives airline for alphanumeric prefixes', () {
    const FormOcrParser parser = FormOcrParser();
    for (final (String prefix, String airline) in <(String, String)>[
      ('3U8888', '四川航空'),
      ('9C1234', '春秋航空'),
      ('G51234', '华夏航空'),
      ('A61234', '湖南航空'),
    ]) {
      final FormOcrParseResult result = parser.parse(<OfflineOcrRegion>[
        region(prefix, 120, 90),
        region('B-5778', 120, 130),
        region('568A', 120, 170),
      ]);
      expect(result.fields.flightNo, prefix);
      expect(result.fields.airline, airline);
      expect(TaskFields.isValidFlightNo(result.fields.flightNo), isTrue);
    }
  });

  test('blank count stays null and explicit zero becomes zero', () {
    const FormOcrParser parser = FormOcrParser();
    final FormOcrParseResult blank = parser.parse(<OfflineOcrRegion>[
      region('服务行李件数', 100, 100),
      region('保障人员', 260, 100),
      region('航班号：CZ3561', 100, 400),
    ]);
    expect(blank.fields.baggageCount, isNull);
    expect(blank.fields.staffCount, isNull);
    expect(blank.fields.flightNo, 'CZ3561');
    expect(blank.fields.airline, '中国南方航空');

    final FormOcrParseResult zero = parser.parse(<OfflineOcrRegion>[
      region('服务行李件数', 100, 100),
      region('0', 100, 150),
      region('航班号：CZ3561', 100, 400),
    ]);
    expect(zero.fields.baggageCount, 0);
    expect(zero.fields.hasNoLuggage, isTrue);
  });
}
