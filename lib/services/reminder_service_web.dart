import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

class ReminderService {
  Timer? _timer;

  bool get usesInPageFallback => true;

  Future<bool> initialize() async => true;

  Future<void> scheduleArrivalReminder(int arrivedAtMillis) async {
    _timer?.cancel();
    final DateTime target = DateTime.fromMillisecondsSinceEpoch(
      arrivedAtMillis,
    ).add(const Duration(minutes: 2));
    final Duration wait = target.difference(DateTime.now());
    if (wait.isNegative) {
      return;
    }

    bool canNotify = false;
    try {
      if (web.Notification.permission == 'default') {
        final String permission = (await web.Notification.requestPermission().toDart).toDart;
        canNotify = permission == 'granted';
      } else {
        canNotify = web.Notification.permission == 'granted';
      }
    } catch (_) {
      // Permission errors never block the arrival workflow.
    }

    _timer = Timer(wait, () {
      // The Flutter page always shows an in-page reminder as a fallback.
      if (!canNotify) {
        return;
      }
      try {
        web.Notification(
          '到岗 2 分钟提醒',
          web.NotificationOptions(
            body: '请核对是否已开始检查，并记录开始检查时间。',
            tag: 'airport-ledger-arrival-reminder',
          ),
        );
      } catch (_) {
        // Browser notification failure is non-blocking.
      }
    });
  }

  Future<void> cancelArrivalReminder() async {
    _timer?.cancel();
    _timer = null;
  }
}
