import 'package:airport_ledger/models/gate_selection.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('defaults gate to 562 and supports the requested step values', () {
    const GateSelection initial = GateSelection(
      number: GateSelection.defaultNumber,
    );

    expect(initial.value, '562');
    expect(initial.step(-1).value, '561');
    expect(initial.withSuffix('A').value, '562A');
    expect(initial.step(-15).withSuffix('B').value, '547B');
  });

  test('only allows no suffix, A, or B', () {
    expect(GateSelection.suffixes, <String>['', 'A', 'B']);
    expect(GateSelection.tryParse('562')?.value, '562');
    expect(GateSelection.tryParse('562a')?.value, '562A');
    expect(GateSelection.tryParse('547B')?.value, '547B');
    expect(GateSelection.tryParse('562C'), isNull);
    expect(GateSelection.tryParse('562AB'), isNull);
    expect(GateSelection.tryParse('499'), isNull);
    expect(GateSelection.tryParse('600'), isNull);
  });

  test('clamps step movement inside the 500 to 599 range', () {
    const GateSelection low = GateSelection(number: 500);
    const GateSelection high = GateSelection(number: 599);

    expect(low.step(-10).value, '500');
    expect(high.step(10).value, '599');
    expect(low.withNumber(599).value, '599');
    expect(() => low.withNumber(600), throwsRangeError);
  });

  test('rejects unsupported suffixes', () {
    const GateSelection gate = GateSelection(number: 562);

    expect(() => gate.withSuffix('C'), throwsArgumentError);
    expect(() => gate.withSuffix('AB'), throwsArgumentError);
  });
}
