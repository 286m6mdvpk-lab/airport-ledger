import 'package:airport_ledger/models/task.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('TaskFields', () {
    test('normalizes vision JSON keys and values', () {
      final TaskFields fields = TaskFields.fromVisionJson(
        <String, dynamic>{
          'airline': '南方航空',
          'flightDate': '2026/1/7',
          'flightNo': 'cz1234',
          'aircraftNo': 'b1234',
          'gate': 'A12',
          'baggageCount': '3件',
          'staffCount': '5人',
          'securityStaff': <String>['张三', '李四'],
          'groundStaff': '某地服',
          'carrierRep': '南方航空',
          'remark': '正常',
        },
      );

      expect(fields.flightDate, '2026.01.07');
      expect(fields.flightNo, 'CZ1234');
      expect(fields.aircraftNo, 'B-1234');
      expect(fields.baggageCount, 3);
      expect(fields.staffCount, 5);
      expect(fields.securityStaff, <String>['张三', '李四']);
      expect(fields.taskType, TaskFields.defaultTaskType);
      expect(fields.checkResult, TaskFields.defaultCheckResult);
    });

    test('splits comma and Chinese enumeration staff names', () {
      expect(
        splitStaffNames('张三、李四，王五;赵六'),
        <String>['张三', '李四', '王五', '赵六'],
      );
    });

    test('blank numeric fields remain null and structured battery result is exact', () {
      const TaskFields fields = TaskFields(
        baggageCount: null,
        staffCount: null,
        batteryItems: <BatteryItem>[
          BatteryItem(name: '充电宝'),
          BatteryItem(name: '卷发棒'),
        ],
      );
      expect(fields.baggageCount, isNull);
      expect(fields.staffCount, isNull);
      expect(
        fields.batteryInspectionSentence,
        '检查出1个充电宝1个卷发棒已让旅客随身携带',
      );
    });

    test('airline change resets service staff decision to automatic', () {
      const TaskFields fields = TaskFields(
        airline: '深圳航空',
        groundStaff: '窦某',
        serviceStaffMode: ServiceStaffMode.include,
      );
      final TaskFields changed = fields.copyWith(airline: '中国国际航空');
      expect(changed.serviceStaffMode, ServiceStaffMode.automatic);
      expect(changed.includeServiceStaff, isTrue);
    });

    test('flight prefixes derive airlines and keep service staff rules', () {
      const List<(String, String)> cases = <(String, String)>[
        ('3U 8888', '四川航空'),
        ('9c1234', '春秋航空'),
        ('G51234', '华夏航空'),
        ('a6 1234', '湖南航空'),
      ];
      for (final (String input, String expected) in cases) {
        final TaskFields fields = TaskFields.fromVisionJson(
          <String, dynamic>{'flightNo': input},
        );
        expect(fields.flightNo, input.replaceAll(' ', '').toUpperCase());
        expect(fields.airline, expected);
        expect(TaskFields.isValidFlightNo(fields.flightNo), isTrue);
      }
      expect(
        const TaskFields(flightNo: 'CZ3561').isNoGroundServiceAirline,
        isTrue,
      );
      expect(
        const TaskFields(flightNo: 'ZH9521').isNoGroundServiceAirline,
        isTrue,
      );
      expect(
        const TaskFields(flightNo: 'KY1234').isNoGroundServiceAirline,
        isFalse,
      );
      expect(TaskFields.isValidFlightNo('C356'), isFalse);
    });

    test('blank count stays null while explicit zero stays zero', () {
      final TaskFields blank = TaskFields.fromVisionJson(
        <String, dynamic>{'baggageCount': ''},
      );
      final TaskFields zeroText = TaskFields.fromVisionJson(
        <String, dynamic>{'baggageCount': '零'},
      );
      final TaskFields zero = TaskFields.fromVisionJson(
        <String, dynamic>{'baggageCount': 0},
      );
      expect(blank.baggageCount, isNull);
      expect(blank.baggageCountPending, isTrue);
      expect(zeroText.baggageCount, 0);
      expect(zeroText.hasNoLuggage, isTrue);
      expect(zero.baggageCount, 0);
      expect(zero.hasNoLuggage, isTrue);
    });

    test('recognized fields can preserve or overwrite manual changes', () {
      const TaskFields current = TaskFields(
        flightNo: 'CZ3561',
        aircraftNo: 'B-32GE',
        gate: '568A',
        baggageCount: 7,
        securityStaff: <String>['黄冠智'],
      );
      const TaskFields recognized = TaskFields(
        flightDate: '2026.12.23',
        flightNo: 'ZH9521',
        aircraftNo: 'B-5778',
        gate: '544',
        baggageCount: 2,
        securityStaff: <String>['楚浩天'],
        carrierRep: '刘康林',
      );

      final TaskFields preserved = current.mergeRecognized(
        recognized,
        manualFields: const <String>{'flightNo', 'aircraftNo', 'gate'},
        mode: RecognitionMergeMode.preserveManual,
      );
      expect(preserved.flightNo, 'CZ3561');
      expect(preserved.aircraftNo, 'B-32GE');
      expect(preserved.gate, '568A');
      expect(preserved.flightDate, '2026.12.23');
      expect(preserved.baggageCount, 2);
      expect(preserved.securityStaff, <String>['楚浩天']);
      expect(preserved.carrierRep, '刘康林');

      final TaskFields overwritten = current.mergeRecognized(
        recognized,
        manualFields: const <String>{'flightNo', 'aircraftNo', 'gate'},
        mode: RecognitionMergeMode.overwriteManual,
      );
      expect(overwritten.flightNo, 'ZH9521');
      expect(overwritten.aircraftNo, 'B-5778');
      expect(overwritten.gate, '544');
    });
  });

  test('LedgerTask JSON round-trip preserves all task data', () {
    final LedgerTask original = LedgerTask.create().copyWith(
      notifiedAtMillis: 1000,
      arrivedAtMillis: 2000,
      startCheckAtMillis: 3000,
      withdrawAtMillis: 5000,
      checkCompleteAtMillis: 4000,
      fields: const TaskFields(
        gate: 'A12',
        flightNo: 'CZ1234',
        aircraftNo: 'B-1234',
        securityStaff: <String>['张三'],
      ),
      photoPath: '/local/photo.jpg',
      recognitionStatus: RecognitionStatus.recognized,
      manualRecognizedFields: const <String>{'flightNo', 'gate'},
    );

    final LedgerTask restored = LedgerTask.fromJson(original.toJson());

    expect(restored.id, original.id);
    expect(restored.notifiedAtMillis, 1000);
    expect(restored.withdrawAtMillis, 5000);
    expect(restored.checkCompleteAtMillis, 4000);
    expect(restored.photoPath, '/local/photo.jpg');
    expect(restored.recognitionStatus, RecognitionStatus.recognized);
    expect(restored.fields.gate, 'A12');
    expect(restored.fields.securityStaff, <String>['张三']);
    expect(restored.manualRecognizedFields, <String>{'flightNo', 'gate'});
  });
}
