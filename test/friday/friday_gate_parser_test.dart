import 'package:airport_ledger/friday/friday_gate_parser.dart';
import 'package:airport_ledger/friday/friday_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('normalizes radio pronunciation and Arabic gate numbers', () {
    expect(FridayGateParser.findGate('五两幺有溢出行李')?.gate, '521');
    expect(FridayGateParser.findGate('五洞九到岗')?.gate, '509');
    expect(FridayGateParser.findGate('五六拐撤岗')?.gate, '567');
    expect(FridayGateParser.findGate('509')?.gate, '509');
    expect(FridayGateParser.findGate('521A')?.gate, '521A');
    expect(FridayGateParser.findGate('567B')?.gate, '567B');
  });

  test('does not turn filler sounds into an A suffix', () {
    final utterance = FridayGateParser.findGate('五两幺啊有溢出行李');
    expect(utterance?.gate, '521');
    expect(utterance?.suffix, isNull);
    expect(utterance?.suffixUncertain, isTrue);
  });

  test('detects notification, arrival and withdrawal events', () {
    final DateTime at = DateTime(2026, 12, 28, 9, 30);
    final notification = FridayGateParser.detectRadioEvent(
      '五两幺有溢出行李',
      now: at,
    );
    final arrival = FridayGateParser.detectRadioEvent(
      '调度，五两幺溢出行李已到岗',
      now: at,
    );
    final withdrawal = FridayGateParser.detectRadioEvent(
      '五两幺撤岗',
      now: at,
    );
    expect(notification?.type, FridayPendingActionType.notification);
    expect(arrival?.type, FridayPendingActionType.arrival);
    expect(withdrawal?.type, FridayPendingActionType.withdrawal);
    expect(FridayGateParser.hasStrongArrivalContext('调度，五两幺已到岗'), isTrue);
  });
}
