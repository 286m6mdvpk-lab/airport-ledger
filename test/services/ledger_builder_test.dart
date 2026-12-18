import 'package:airport_ledger/models/task.dart';
import 'package:airport_ledger/services/ledger_builder.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  int at(int hour, int minute) {
    return DateTime(2026, 12, 16, hour, minute).millisecondsSinceEpoch;
  }

  LedgerTask buildCompleteTask() {
    return LedgerTask(
      id: 'task_1',
      createdAtMillis: at(19, 50),
      notifiedAtMillis: at(20, 5),
      arrivedAtMillis: at(20, 10),
      startCheckAtMillis: at(20, 12),
      withdrawAtMillis: at(20, 32),
      checkCompleteAtMillis: at(20, 30),
      fields: const TaskFields(
        gate: 'A12',
        baggageCount: 3,
        securityStaff: <String>['张三', '李四'],
        groundStaff: '某地服',
        flightNo: 'CZ1234',
        aircraftNo: 'B-1234',
        carrierRep: '南方航空',
      ),
    );
  }

  test('formats time as HHmm without colon', () {
    expect(formatHHmm(at(20, 5)), '2005');
    expect(formatHm(at(20, 5)), '20:05');
  });

  test('builds the fixed ledger template without changing punctuation', () {
    final String text = LedgerBuilder.build(buildCompleteTask());

    expect(
      text,
      '12月16日2005时接调度通知，前往A12进行溢出行李安检，'
      '2010时到达现场。2012时开始检查，共检查开箱3件，'
      '未检查出锂电池设备（含锂电池设备），2030时开箱检查完毕，'
      '2032时撤岗\n'
      '检查人：张三、李四\n'
      '航班号：CZ1234\n'
      '机号：B-1234\n'
      '承运方：南方航空\n'
      '服务方工作人员：张三、李四、某地服',
    );
  });

  test('builds the exact arrival short sentence', () {
    final LedgerTask task = LedgerTask.create().copyWith(
      notifiedAtMillis: DateTime(2026, 12, 17, 5, 58).millisecondsSinceEpoch,
      arrivedAtMillis: DateTime(2026, 12, 17, 6, 1).millisecondsSinceEpoch,
      fields: const TaskFields(gate: '562'),
    );

    expect(
      LedgerBuilder.buildArrivalSentence(task),
      '12月17日0558时接调度通知，前往562进行溢出行李安检，0601时到达现场。',
    );
  });

  test('rejects withdrawal that leaves less than two minutes for checking', () {
    final LedgerTask task = buildCompleteTask().copyWith(
      withdrawAtMillis: at(20, 13),
      checkCompleteAtMillis: at(20, 11),
    );

    final LedgerValidationResult result = LedgerBuilder.validate(task);

    expect(result.isValid, isFalse);
    expect(
      result.errors,
      contains('撤岗前 2 分钟必须不早于开始检查时间'),
    );
    expect(() => LedgerBuilder.build(task), throwsA(isA<LedgerBuildException>()));
  });

  test('preview uses placeholders without blocking incomplete tasks', () {
    final String preview = LedgerBuilder.buildPreview(
      LedgerTask.create(),
    );
    expect(preview, contains('【待填】'));
  });
}
