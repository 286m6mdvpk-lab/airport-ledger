import 'dart:io';

import 'package:airport_ledger/models/task.dart';
import 'package:airport_ledger/services/pdf_export_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('write reviewable structured PDF artifact', () async {
    final Task normal = Task(
      id: 'preview-normal',
      notifyTime: DateTime(2026, 12, 19, 12, 13).millisecondsSinceEpoch,
      arriveTime: DateTime(2026, 12, 19, 12, 18).millisecondsSinceEpoch,
      startCheckTime: DateTime(2026, 12, 19, 12, 22).millisecondsSinceEpoch,
      checkCompleteTime: DateTime(2026, 12, 19, 12, 47).millisecondsSinceEpoch,
      leaveTime: DateTime(2026, 12, 19, 12, 48).millisecondsSinceEpoch,
      fields: const TaskFields(
        airline: '中国南方航空',
        flightDate: '2026.12.19',
        flightNo: 'CZ3561',
        aircraftNo: 'B-32GE',
        gate: '568A',
        baggageCount: 7,
        staffCount: 2,
        securityStaff: <String>['黄冠智', '王旭'],
        carrierRep: '邱婷',
        boxNote: '（其中一件婴儿车）',
        batteryItems: <BatteryItem>[
          BatteryItem(name: '充电宝'),
          BatteryItem(name: '卷发棒'),
        ],
        checkResult: '检查出1个充电宝1个卷发棒已让旅客随身携带',
      ),
    );
    final Task noLuggage = Task(
      id: 'preview-zero',
      notifyTime: DateTime(2026, 12, 15, 16, 26).millisecondsSinceEpoch,
      arriveTime: DateTime(2026, 12, 15, 16, 30).millisecondsSinceEpoch,
      leaveTime: DateTime(2026, 12, 15, 17, 3).millisecondsSinceEpoch,
      fields: const TaskFields(
        airline: '深圳航空',
        flightDate: '2026.12.15',
        flightNo: 'ZH9521',
        aircraftNo: 'B-5778',
        gate: '529A',
        baggageCount: 0,
        staffCount: 2,
        securityStaff: <String>['黄冠智', '楚浩天'],
        carrierRep: '张权',
      ),
    );
    final Task fmZero = Task(
      id: 'preview-fm-zero',
      notifyTime: DateTime(2026, 12, 15, 17, 0).millisecondsSinceEpoch,
      arriveTime: DateTime(2026, 12, 15, 17, 4).millisecondsSinceEpoch,
      leaveTime: DateTime(2026, 12, 15, 17, 28).millisecondsSinceEpoch,
      fields: const TaskFields(
        airline: '上海航空',
        flightDate: '2026.12.15',
        flightNo: 'FM9334',
        aircraftNo: 'B-226F',
        gate: '566A',
        baggageCount: 0,
        staffCount: 2,
        securityStaff: <String>['黄冠智', '楚浩天'],
        carrierRep: '靳晴',
      ),
    );
    final List<int> bytes = await const PdfExportService().buildStructuredPdfBytes(<Task>[
      normal,
      noLuggage,
      fmZero,
    ]);
    final File output = File(
      r'D:\ppt\out\结构化台账PDF_预览.pdf',
    );
    await output.writeAsBytes(bytes, flush: true);
    expect(bytes.take(4), <int>[37, 80, 68, 70]);
    expect(await output.length(), greaterThan(1000));
  });
}
