import 'package:airport_ledger/models/task.dart';
import 'package:airport_ledger/services/ledger_builder.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  int at(int hour, int minute) {
    return DateTime(2026, 12, 19, hour, minute).millisecondsSinceEpoch;
  }

  LedgerTask exampleTask({
    String airline = '南方航空',
    String flightNo = 'CZ3561',
    String groundStaff = '',
    ServiceStaffMode mode = ServiceStaffMode.automatic,
  }) {
    return LedgerTask(
      id: 'sample',
      notifyTime: at(12, 13),
      arriveTime: at(12, 18),
      startCheckTime: at(12, 22),
      checkCompleteTime: at(12, 47),
      leaveTime: at(12, 48),
      fields: TaskFields(
        airline: airline,
        gate: '568A',
        taskType: '溢出行李安检',
        baggageCount: 7,
        boxNote: '（其中一件婴儿车）',
        securityStaff: const <String>['黄冠智', '王旭'],
        flightNo: flightNo,
        aircraftNo: 'B-32GE',
        carrierRep: '邱婷',
        groundStaff: groundStaff,
        checkResult: '检查出1个充电宝1个卷发棒已让旅客随身携带',
        serviceStaffMode: mode,
      ),
    );
  }

  test('formats time as HHmm without colon', () {
    expect(formatHHmm(at(12, 13)), '1213');
    expect(formatHm(at(12, 13)), '12:13');
  });

  test('builds the required example exactly', () {
    const String expected =
        '2026年12月19日1213时接调度通知，前往568A登机口进行溢出行李安检，'
        '1218时到达现场。1222时开始检查，共检查开箱7件（其中一件婴儿车），'
        '检查出1个充电宝1个卷发棒已让旅客随身携带，1247时开箱检查完毕，'
        '1248时撤岗。\n\n'
        '检查人：黄冠智、王旭\n'
        '航班号：CZ3561\n'
        '机号：B-32GE\n'
        '承运方：邱婷';

    expect(LedgerBuilder.build(exampleTask()), expected);
  });

  test('deep and southern airlines hide service staff automatically', () {
    expect(
      LedgerBuilder.build(
        exampleTask(airline: '深圳航空', groundStaff: '不应出现'),
      ),
      isNot(contains('服务方：')),
    );
    expect(
      LedgerBuilder.build(
        exampleTask(airline: '南方航空', groundStaff: '不应出现'),
      ),
      isNot(contains('服务方：')),
    );
  });

  test('other airlines include service staff only when value exists', () {
    final String withoutValue = LedgerBuilder.build(
      exampleTask(airline: '中国国际航空', flightNo: 'CA1234'),
    );
    expect(withoutValue, isNot(contains('服务方：')));

    final String withValue = LedgerBuilder.build(
      exampleTask(
        airline: '中国国际航空',
        flightNo: 'CA1234',
        groundStaff: '窦某',
      ),
    );
    expect(withValue, endsWith('服务方：窦某'));
  });

  test('manual service line override wins over airline defaults', () {
    final String included = LedgerBuilder.build(
      exampleTask(
        airline: '深圳航空',
        groundStaff: '',
        mode: ServiceStaffMode.include,
      ),
    );
    expect(included, endsWith('服务方：'));

    final String excluded = LedgerBuilder.build(
      exampleTask(
        airline: '中国国际航空',
        flightNo: 'CA1234',
        groundStaff: '窦某',
        mode: ServiceStaffMode.exclude,
      ),
    );
    expect(excluded, isNot(contains('服务方：')));
  });

  test('blank baggage count remains blank and never becomes zero', () {
    final LedgerTask task = exampleTask().copyWith(
      fields: exampleTask().fields.copyWith(baggageCount: null),
    );
    expect(
      () => LedgerBuilder.build(task),
      throwsA(
        isA<LedgerBuildException>().having(
          (LedgerBuildException error) => error.errors,
          'errors',
          contains('开箱件数待确认'),
        ),
      ),
    );
    final String preview = LedgerBuilder.buildPreview(task);
    expect(preview, isNot(contains('共检查开箱0件')));
    expect(preview, isNot(contains('未开包检查')));
  });

  test('explicit zero baggage uses exact no-luggage template', () {
    final LedgerTask task = LedgerTask(
      id: 'no-luggage',
      notifyTime: DateTime(2026, 12, 15, 16, 26).millisecondsSinceEpoch,
      arriveTime: DateTime(2026, 12, 15, 16, 30).millisecondsSinceEpoch,
      leaveTime: DateTime(2026, 12, 15, 17, 3).millisecondsSinceEpoch,
      fields: const TaskFields(
        airline: '中国南方航空',
        gate: '529A',
        taskType: '溢出行李安检',
        baggageCount: 0,
        securityStaff: <String>['黄冠智', '王旭'],
        flightNo: 'CZ3561',
        aircraftNo: 'B-32GE',
        carrierRep: '邱婷',
      ),
    );
    const String expected =
        '2026年12月15日1626时接调度通知，前往529A登机口进行溢出行李安检，'
        '1630时到达现场。未开包检查，1703时撤岗。\n\n'
        '检查人：黄冠智、王旭\n'
        '航班号：CZ3561\n'
        '机号：B-32GE\n'
        '承运方：邱婷';
    expect(LedgerBuilder.build(task), expected);
  });

  test('luggage template supports all note and battery combinations', () {
    final TaskFields base = exampleTask().fields.copyWith(
      boxNote: '',
      batteryItems: const <BatteryItem>[],
      checkResult: TaskFields.defaultCheckResult,
    );
    final LedgerTask task = exampleTask().copyWith(fields: base);
    final String noNoteNoBattery = LedgerBuilder.build(task);
    expect(
      noNoteNoBattery,
      contains(
        '共检查开箱7件，未检查出锂电池设备（含锂电池设备），1247时开箱检查完毕',
      ),
    );

    final LedgerTask noteNoBattery = task.copyWith(
      fields: base.copyWith(
        boxNote: '（其中一件婴儿车）',
        checkResult: TaskFields.defaultCheckResult,
      ),
    );
    expect(
      LedgerBuilder.build(noteNoBattery),
      contains('共检查开箱7件（其中一件婴儿车），未检查出锂电池设备（含锂电池设备）'),
    );

    final LedgerTask noNoteBattery = task.copyWith(
      fields: base.copyWith(
        boxNote: '',
        batteryItems: const <BatteryItem>[BatteryItem(name: '充电宝')],
        checkResult: '检查出1个充电宝已让旅客随身携带',
      ),
    );
    expect(
      LedgerBuilder.build(noNoteBattery),
      contains('共检查开箱7件，检查出1个充电宝已让旅客随身携带'),
    );

    final LedgerTask both = task.copyWith(
      fields: base.copyWith(
        boxNote: '（其中一件婴儿车）',
        batteryItems: const <BatteryItem>[BatteryItem(name: '充电宝')],
        checkResult: '检查出1个充电宝已让旅客随身携带',
      ),
    );
    expect(
      LedgerBuilder.build(both),
      contains('共检查开箱7件（其中一件婴儿车），检查出1个充电宝已让旅客随身携带'),
    );
  });

  test('arrival sentence includes year and 登机口 exactly', () {
    expect(
      LedgerBuilder.buildArrivalSentence(exampleTask()),
      '2026年12月19日1213时接调度通知，前往568A登机口进行溢出行李安检，'
      '1218时到达现场。',
    );
  });

  test('ledger date belongs to notification time across midnight', () {
    final LedgerTask task = exampleTask().copyWith(
      notifyTime: DateTime(2026, 12, 19, 23, 55).millisecondsSinceEpoch,
      arriveTime: DateTime(2026, 12, 20, 0, 5).millisecondsSinceEpoch,
      startCheckTime: DateTime(2026, 12, 20, 0, 7).millisecondsSinceEpoch,
      checkCompleteTime: DateTime(2026, 12, 20, 0, 18).millisecondsSinceEpoch,
      leaveTime: DateTime(2026, 12, 20, 0, 20).millisecondsSinceEpoch,
    );
    expect(LedgerBuilder.build(task), startsWith('2026年12月19日2355时'));
    expect(LedgerBuilder.build(task), contains('0005时到达现场'));
  });
}
