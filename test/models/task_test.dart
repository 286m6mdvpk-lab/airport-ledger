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
  });
}
