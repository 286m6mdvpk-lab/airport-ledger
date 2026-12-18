import 'package:airport_ledger/widgets/time_button.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('TimeButton invokes callback on tap', (
    WidgetTester tester,
  ) async {
    int taps = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TimeButton(
            icon: Icons.schedule_rounded,
            title: '通知',
            time: '--',
            hint: '取手机当前时间',
            onPressed: () {
              taps += 1;
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('通知'));
    await tester.pump();

    expect(taps, 1);
  });
}
