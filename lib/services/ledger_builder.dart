import '../models/task.dart';

class LedgerTimingRules {
  const LedgerTimingRules._();

  static const Duration startCheckDelay = Duration(minutes: 2);
  static const Duration checkCompleteLead = Duration(minutes: 2);
}

class LedgerValidationResult {
  const LedgerValidationResult(this.errors);

  final List<String> errors;
  bool get isValid => errors.isEmpty;
}

class LedgerBuildException implements Exception {
  const LedgerBuildException(this.errors);

  final List<String> errors;

  @override
  String toString() => '台账暂不能生成：${errors.join('；')}';
}

class LedgerBuilder {
  const LedgerBuilder._();

  static const String _placeholder = '【待填】';

  static String buildArrivalSentence(LedgerTask task) {
    final int? notified = task.notifiedAtMillis;
    final int? arrived = task.arrivedAtMillis;
    if (notified == null || arrived == null) {
      throw const LedgerBuildException(<String>['缺少通知或到场时间']);
    }
    final DateTime date = DateTime.fromMillisecondsSinceEpoch(notified);
    return '${date.year}年${date.month}月${date.day}日'
        '${formatHHmm(notified)}时接调度通知，'
        '前往${task.fields.gate.trim()}登机口进行${task.fields.taskType}，'
        '${formatHHmm(arrived)}时到达现场。';
  }

  static LedgerValidationResult validate(LedgerTask task) {
    final List<String> errors = <String>[];
    if (task.notifiedAtMillis == null) {
      errors.add('缺少通知时间');
    }
    if (task.arrivedAtMillis == null) {
      errors.add('缺少到场时间');
    }
    if (task.withdrawAtMillis == null) {
      errors.add('缺少撤岗时间');
    }
    final int? baggageCount = task.fields.baggageCount;
    if (baggageCount == null) {
      errors.add('开箱件数待确认');
    } else if (baggageCount > 0) {
      if (task.startCheckAtMillis == null) {
        errors.add('缺少开始检查时间');
      }
      if (task.checkCompleteAtMillis == null) {
        errors.add('缺少检查完毕时间');
      }
    }

    final int? notified = task.notifiedAtMillis;
    final int? arrived = task.arrivedAtMillis;
    final int? start = task.startCheckAtMillis;
    final int? complete = task.checkCompleteAtMillis;
    final int? withdraw = task.withdrawAtMillis;
    if (notified != null && arrived != null && arrived < notified) {
      errors.add('到场时间不能早于通知时间');
    }
    if (baggageCount != null &&
        baggageCount > 0 &&
        arrived != null &&
        start != null &&
        start < arrived) {
      errors.add('开始检查时间不能早于到场时间');
    }
    if (baggageCount != null &&
        baggageCount > 0 &&
        start != null &&
        complete != null &&
        complete < start) {
      errors.add('检查完毕时间不能早于开始检查时间');
    }
    if (baggageCount != null &&
        baggageCount > 0 &&
        complete != null &&
        withdraw != null &&
        withdraw < complete) {
      errors.add('撤岗时间不能早于检查完毕时间');
    }
    return LedgerValidationResult(List<String>.unmodifiable(errors));
  }

  static String build(LedgerTask task) {
    final LedgerValidationResult validation = validate(task);
    if (!validation.isValid) {
      throw LedgerBuildException(validation.errors);
    }
    return _render(task, placeholder: false);
  }

  static String buildPreview(LedgerTask task) {
    return _render(task, placeholder: true);
  }

  static String _render(LedgerTask task, {required bool placeholder}) {
    String valueOrPlaceholder(String value) {
      final String trimmed = value.trim();
      if (trimmed.isNotEmpty) {
        return trimmed;
      }
      return placeholder ? _placeholder : '';
    }

    String timeOrPlaceholder(int? millis) {
      if (millis == null) {
        return placeholder ? _placeholder : '';
      }
      return formatHHmm(millis);
    }

    final int? notified = task.notifiedAtMillis;
    final DateTime businessDate = notified == null
        ? DateTime.fromMillisecondsSinceEpoch(task.createdAtMillis)
        : DateTime.fromMillisecondsSinceEpoch(notified);
    final TaskFields fields = task.fields;
    final String gate = valueOrPlaceholder(fields.gate);
    final String taskType = valueOrPlaceholder(fields.taskType);
    final String baggageCount =
        fields.baggageCount?.toString() ?? (placeholder ? _placeholder : '');
    final String boxNote = fields.boxNote.trim();
    final String checkResult = fields.checkResult.trim().isEmpty
        ? TaskFields.defaultCheckResult
        : fields.checkResult.trim();
    final String inspectors = fields.securityStaff.join('、');
    final String notificationAndArrival =
        '${businessDate.year}年${businessDate.month}月${businessDate.day}日'
        '${timeOrPlaceholder(task.notifiedAtMillis)}时接调度通知，'
        '前往$gate登机口进行$taskType，'
        '${timeOrPlaceholder(task.arrivedAtMillis)}时到达现场。';
    final String firstLine = fields.baggageCount == 0
        ? '$notificationAndArrival'
              '未开包检查，${timeOrPlaceholder(task.withdrawAtMillis)}时撤岗。'
        : '$notificationAndArrival'
              '${timeOrPlaceholder(task.startCheckAtMillis)}时开始检查，'
              '共检查开箱$baggageCount件$boxNote，$checkResult，'
              '${timeOrPlaceholder(task.checkCompleteAtMillis)}时开箱检查完毕，'
              '${timeOrPlaceholder(task.withdrawAtMillis)}时撤岗。';

    final List<String> lines = <String>[
      firstLine,
      '',
      '检查人：$inspectors',
      '航班号：${valueOrPlaceholder(fields.flightNo)}',
      '机号：${valueOrPlaceholder(fields.aircraftNo)}',
      '承运方：${valueOrPlaceholder(fields.carrierRep)}',
    ];
    if (fields.includeServiceStaff) {
      lines.add('服务方：${valueOrPlaceholder(fields.groundStaff)}');
    }
    return lines.join('\n');
  }
}

String formatHHmm(int millisecondsSinceEpoch) {
  final DateTime value = DateTime.fromMillisecondsSinceEpoch(
    millisecondsSinceEpoch,
  );
  return '${value.hour.toString().padLeft(2, '0')}'
      '${value.minute.toString().padLeft(2, '0')}';
}

String formatHm(int millisecondsSinceEpoch) {
  final DateTime value = DateTime.fromMillisecondsSinceEpoch(
    millisecondsSinceEpoch,
  );
  return '${value.hour.toString().padLeft(2, '0')}:'
      '${value.minute.toString().padLeft(2, '0')}';
}

String formatSmallDate(int millisecondsSinceEpoch) {
  final DateTime value = DateTime.fromMillisecondsSinceEpoch(
    millisecondsSinceEpoch,
  );
  return '${value.month}月${value.day}日';
}
