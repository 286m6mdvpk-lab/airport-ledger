import '../models/task.dart';

class LedgerValidationResult {
  const LedgerValidationResult(this.errors);

  final List<String> errors;

  bool get isValid => errors.isEmpty;
}

class LedgerBuildException implements Exception {
  const LedgerBuildException(this.errors);

  final List<String> errors;

  @override
  String toString() => errors.join('\n');
}

class LedgerBuilder {
  const LedgerBuilder._();

  static const String _placeholder = '【待填】';

  /// Strict arrival short sentence copied immediately after arrival confirmation.
  static String buildArrivalSentence(LedgerTask task) {
    final int? notified = task.notifiedAtMillis;
    final int? arrived = task.arrivedAtMillis;
    if (notified == null || arrived == null) {
      throw const LedgerBuildException(<String>['缺少通知或到岗时间']);
    }
    final DateTime date = DateTime.fromMillisecondsSinceEpoch(notified);
    final String gate = task.fields.gate.trim().isEmpty ? '562' : task.fields.gate.trim();
    final String taskType = task.fields.taskType.trim().isEmpty
        ? TaskFields.defaultTaskType
        : task.fields.taskType.trim();
    return '${date.month}月${date.day}日${formatHHmm(notified)}时接调度通知，'
        '前往$gate进行$taskType，${formatHHmm(arrived)}时到达现场。';
  }

  static LedgerValidationResult validate(LedgerTask task) {
    final List<String> errors = <String>[];

    if (task.notifiedAtMillis == null) {
      errors.add('缺少通知时间');
    }
    if (task.arrivedAtMillis == null) {
      errors.add('缺少到岗时间');
    }
    if (task.startCheckAtMillis == null) {
      errors.add('缺少开始检查时间');
    }
    if (task.withdrawAtMillis == null) {
      errors.add('缺少撤岗时间');
    }

    final int? notified = task.notifiedAtMillis;
    final int? arrived = task.arrivedAtMillis;
    final int? start = task.startCheckAtMillis;
    final int? withdraw = task.withdrawAtMillis;

    if (notified != null && arrived != null && arrived < notified) {
      errors.add('到岗时间不能早于通知时间');
    }
    if (arrived != null && start != null && start < arrived) {
      errors.add('开始检查时间不能早于到岗时间');
    }
    if (start != null && withdraw != null) {
      const int twoMinutes = 2 * 60 * 1000;
      if (withdraw - twoMinutes < start) {
        errors.add('撤岗前 2 分钟必须不早于开始检查时间');
      }
    }

    if (task.fields.gate.trim().isEmpty) {
      errors.add('缺少登机口');
    }
    if (task.fields.securityStaff.isEmpty) {
      errors.add('缺少检查人');
    }
    if (task.fields.flightNo.trim().isEmpty) {
      errors.add('缺少航班号');
    }
    if (task.fields.aircraftNo.trim().isEmpty) {
      errors.add('缺少机号');
    }
    if (task.fields.carrierRep.trim().isEmpty) {
      errors.add('缺少承运方');
    }
    if (task.fields.baggageCount < 0) {
      errors.add('开箱件数不能为负数');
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

  static String _render(
    LedgerTask task, {
    required bool placeholder,
  }) {
    String orPlaceholder(String value) {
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

    DateTime? taskDate;
    if (task.notifiedAtMillis != null) {
      taskDate = DateTime.fromMillisecondsSinceEpoch(task.notifiedAtMillis!);
    } else if (task.arrivedAtMillis != null) {
      taskDate = DateTime.fromMillisecondsSinceEpoch(task.arrivedAtMillis!);
    } else {
      taskDate = DateTime.fromMillisecondsSinceEpoch(task.createdAtMillis);
    }

    final String month = taskDate.month.toString();
    final String day = taskDate.day.toString();
    final String gate = orPlaceholder(task.fields.gate);
    final String reviewer = task.fields.securityStaff
        .map((String item) => item.trim())
        .where((String item) => item.isNotEmpty)
        .join('、');
    final String inspector = reviewer.isEmpty && placeholder ? _placeholder : reviewer;
    final List<String> serviceStaff =
        <String>[
              ...task.fields.securityStaff,
              if (task.fields.groundStaff.trim().isNotEmpty) task.fields.groundStaff.trim(),
            ]
            .map((String item) => item.trim())
            .where((String item) => item.isNotEmpty)
            .toList(growable: false);
    final String serviceStaffText = serviceStaff.isEmpty && placeholder
        ? _placeholder
        : serviceStaff.join('、');
    final String baggageCount = task.fields.baggageCount < 0
        ? (placeholder ? _placeholder : '0')
        : task.fields.baggageCount.toString();
    final String checkResult = task.fields.checkResult.trim().isEmpty
        ? TaskFields.defaultCheckResult
        : task.fields.checkResult.trim();

    final String firstLine =
        '$month月$day日${timeOrPlaceholder(task.notifiedAtMillis)}时接调度通知，'
        '前往$gate进行${orPlaceholder(task.fields.taskType)}，'
        '${timeOrPlaceholder(task.arrivedAtMillis)}时到达现场。'
        '${timeOrPlaceholder(task.startCheckAtMillis)}时开始检查，'
        '共检查开箱$baggageCount件，$checkResult，'
        '${timeOrPlaceholder(task.checkCompleteAtMillis)}时开箱检查完毕，'
        '${timeOrPlaceholder(task.withdrawAtMillis)}时撤岗';

    return <String>[
      firstLine,
      '检查人：$inspector',
      '航班号：${orPlaceholder(task.fields.flightNo)}',
      '机号：${orPlaceholder(task.fields.aircraftNo)}',
      '承运方：${orPlaceholder(task.fields.carrierRep)}',
      '服务方工作人员：$serviceStaffText',
    ].join('\n');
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
