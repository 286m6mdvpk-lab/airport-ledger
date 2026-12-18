import 'dart:convert';

const Object _notProvided = Object();

enum RecognitionStatus {
  idle,
  pending,
  recognizing,
  recognized,
}

class TaskFields {
  const TaskFields({
    this.airline = '',
    this.flightDate = '',
    this.flightNo = '',
    this.aircraftNo = '',
    this.gate = '562',
    this.baggageCount = 0,
    this.staffCount = 0,
    this.securityStaff = const <String>[],
    this.groundStaff = '',
    this.carrierRep = '',
    this.remark = '',
    this.taskType = defaultTaskType,
    this.checkResult = defaultCheckResult,
  });

  static const String defaultTaskType = '溢出行李安检';
  static const String defaultCheckResult = '未检查出锂电池设备（含锂电池设备）';

  final String airline;
  final String flightDate;
  final String flightNo;
  final String aircraftNo;
  final String gate;
  final int baggageCount;
  final int staffCount;
  final List<String> securityStaff;
  final String groundStaff;
  final String carrierRep;
  final String remark;
  final String taskType;
  final String checkResult;

  factory TaskFields.fromVisionJson(Map<String, dynamic> json) {
    return TaskFields(
      airline: _asString(json['airline']).trim(),
      flightDate: normalizeFlightDate(_asString(json['flightDate'])),
      flightNo: _asString(json['flightNo']).trim().toUpperCase(),
      aircraftNo: normalizeAircraftNo(_asString(json['aircraftNo'])),
      gate: _asString(json['gate']).trim(),
      baggageCount: _asInt(json['baggageCount']),
      staffCount: _asInt(json['staffCount']),
      securityStaff: _asStringList(json['securityStaff']),
      groundStaff: _asString(json['groundStaff']).trim(),
      carrierRep: _asString(json['carrierRep']).trim(),
      remark: _asString(json['remark']).trim(),
    );
  }

  factory TaskFields.fromJson(Map<String, dynamic> json) {
    final String taskType = _asString(json['taskType']).trim();
    final String checkResult = _asString(json['checkResult']).trim();
    return TaskFields(
      airline: _asString(json['airline']),
      flightDate: normalizeFlightDate(_asString(json['flightDate'])),
      flightNo: _asString(json['flightNo']).trim().toUpperCase(),
      aircraftNo: normalizeAircraftNo(_asString(json['aircraftNo'])),
      gate: _asString(json['gate']).trim(),
      baggageCount: _asInt(json['baggageCount']),
      staffCount: _asInt(json['staffCount']),
      securityStaff: _asStringList(json['securityStaff']),
      groundStaff: _asString(json['groundStaff']).trim(),
      carrierRep: _asString(json['carrierRep']).trim(),
      remark: _asString(json['remark']).trim(),
      taskType: taskType.isEmpty ? defaultTaskType : taskType,
      checkResult: checkResult.isEmpty ? defaultCheckResult : checkResult,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'airline': airline,
      'flightDate': flightDate,
      'flightNo': flightNo,
      'aircraftNo': aircraftNo,
      'gate': gate,
      'baggageCount': baggageCount,
      'staffCount': staffCount,
      'securityStaff': securityStaff,
      'groundStaff': groundStaff,
      'carrierRep': carrierRep,
      'remark': remark,
      'taskType': taskType,
      'checkResult': checkResult,
    };
  }

  TaskFields copyWith({
    String? airline,
    String? flightDate,
    String? flightNo,
    String? aircraftNo,
    String? gate,
    int? baggageCount,
    int? staffCount,
    List<String>? securityStaff,
    String? groundStaff,
    String? carrierRep,
    String? remark,
    String? taskType,
    String? checkResult,
  }) {
    final String nextTaskType = (taskType ?? this.taskType).trim();
    final String nextCheckResult = (checkResult ?? this.checkResult).trim();
    return TaskFields(
      airline: airline ?? this.airline,
      flightDate: normalizeFlightDate(flightDate ?? this.flightDate),
      flightNo: (flightNo ?? this.flightNo).trim().toUpperCase(),
      aircraftNo: normalizeAircraftNo(aircraftNo ?? this.aircraftNo),
      gate: (gate ?? this.gate).trim(),
      baggageCount: baggageCount ?? this.baggageCount,
      staffCount: staffCount ?? this.staffCount,
      securityStaff: List<String>.unmodifiable(
        securityStaff ?? this.securityStaff,
      ),
      groundStaff: (groundStaff ?? this.groundStaff).trim(),
      carrierRep: (carrierRep ?? this.carrierRep).trim(),
      remark: (remark ?? this.remark).trim(),
      taskType: nextTaskType.isEmpty ? defaultTaskType : nextTaskType,
      checkResult: nextCheckResult.isEmpty ? defaultCheckResult : nextCheckResult,
    );
  }
}

/// Data-layer task model mapped one-to-one to the `tasks` SQLite table.
class Task {
  factory Task({
    required String id,
    String? status,
    int? notifyTime,
    int? arriveTime,
    int? startCheckTime,
    int? leaveTime,
    int? endCheckTime,
    String? airline,
    String? flightDate,
    String? flightNo,
    String? aircraftNo,
    String? gate,
    int? baggageCount,
    int? staffCount,
    String? inspector,
    String? carrierRep,
    String? groundStaff,
    String? remark,
    String? checkResult,
    String? taskType,
    String? photosJson,
    RecognitionStatus? recognitionStatus,
    int? createdAt,
    int? updatedAt,
    String? recognitionError,
    // Compatibility inputs used by the existing presentation/service layers.
    int? notifiedAtMillis,
    int? arrivedAtMillis,
    int? startCheckAtMillis,
    int? withdrawAtMillis,
    int? checkCompleteAtMillis,
    int? createdAtMillis,
    TaskFields? fields,
    String? photoPath,
  }) {
    final int? resolvedNotify = _nullableInt(notifyTime ?? notifiedAtMillis);
    final int? resolvedArrive = _nullableInt(arriveTime ?? arrivedAtMillis);
    final int? resolvedStart = _nullableInt(
      startCheckTime ?? startCheckAtMillis,
    );
    final int? resolvedLeave = _nullableInt(leaveTime ?? withdrawAtMillis);
    final int? resolvedEnd = _nullableInt(
      endCheckTime ??
          checkCompleteAtMillis ??
          (resolvedLeave == null ? null : resolvedLeave - 120000),
    );
    final int resolvedCreatedAt =
        createdAt ?? createdAtMillis ?? DateTime.now().millisecondsSinceEpoch;
    final TaskFields source = fields ?? const TaskFields();
    final String resolvedPhotosJson = photosJson != null
        ? _normalizePhotosJson(photosJson)
        : _photosJsonForPath(photoPath);

    return Task._(
      id: id,
      status:
          status ??
          _deriveStatus(
            notifyTime: resolvedNotify,
            arriveTime: resolvedArrive,
            startCheckTime: resolvedStart,
            leaveTime: resolvedLeave,
          ),
      notifyTime: resolvedNotify,
      arriveTime: resolvedArrive,
      startCheckTime: resolvedStart,
      leaveTime: resolvedLeave,
      endCheckTime: resolvedEnd,
      airline: (airline ?? source.airline).trim(),
      flightDate: normalizeFlightDate(flightDate ?? source.flightDate),
      flightNo: (flightNo ?? source.flightNo).trim().toUpperCase(),
      aircraftNo: normalizeAircraftNo(aircraftNo ?? source.aircraftNo),
      gate: (gate ?? source.gate).trim(),
      baggageCount: baggageCount ?? source.baggageCount,
      staffCount: staffCount ?? source.staffCount,
      inspector: (inspector ?? source.securityStaff.join('、')).trim(),
      carrierRep: (carrierRep ?? source.carrierRep).trim(),
      groundStaff: (groundStaff ?? source.groundStaff).trim(),
      remark: (remark ?? source.remark).trim(),
      checkResult: (checkResult ?? source.checkResult).trim().isEmpty
          ? TaskFields.defaultCheckResult
          : (checkResult ?? source.checkResult).trim(),
      taskType: (taskType ?? source.taskType).trim().isEmpty
          ? TaskFields.defaultTaskType
          : (taskType ?? source.taskType).trim(),
      photosJson: resolvedPhotosJson,
      recognitionStatus: recognitionStatus ?? RecognitionStatus.idle,
      createdAt: resolvedCreatedAt,
      updatedAt: updatedAt ?? resolvedCreatedAt,
      recognitionError: recognitionError,
    );
  }

  const Task._({
    required this.id,
    required this.status,
    required this.notifyTime,
    required this.arriveTime,
    required this.startCheckTime,
    required this.leaveTime,
    required this.endCheckTime,
    required this.airline,
    required this.flightDate,
    required this.flightNo,
    required this.aircraftNo,
    required this.gate,
    required this.baggageCount,
    required this.staffCount,
    required this.inspector,
    required this.carrierRep,
    required this.groundStaff,
    required this.remark,
    required this.checkResult,
    required this.taskType,
    required this.photosJson,
    required this.recognitionStatus,
    required this.createdAt,
    required this.updatedAt,
    required this.recognitionError,
  });

  static int _sequence = 0;

  factory Task.create() {
    final DateTime now = DateTime.now();
    final int sequence = _sequence++;
    return Task(
      id: 'task_${now.microsecondsSinceEpoch}_$sequence',
      status: '待通知',
      createdAt: now.millisecondsSinceEpoch,
      updatedAt: now.millisecondsSinceEpoch,
    );
  }

  factory Task.fromJson(Map<String, dynamic> json) {
    final TaskFields? fields = json['fields'] is Map<dynamic, dynamic>
        ? TaskFields.fromJson(
            Map<String, dynamic>.from(json['fields'] as Map<dynamic, dynamic>),
          )
        : null;
    return Task(
      id: _asString(json['id']),
      status: _nullableString(json['status']),
      notifyTime: _nullableInt(json['notify_time']) ?? _nullableInt(json['notifiedAtMillis']),
      arriveTime: _nullableInt(json['arrive_time']) ?? _nullableInt(json['arrivedAtMillis']),
      startCheckTime:
          _nullableInt(json['start_check_time']) ?? _nullableInt(json['startCheckAtMillis']),
      leaveTime: _nullableInt(json['leave_time']) ?? _nullableInt(json['withdrawAtMillis']),
      endCheckTime:
          _nullableInt(json['end_check_time']) ?? _nullableInt(json['checkCompleteAtMillis']),
      fields: fields,
      airline: _nullableString(json['airline']),
      flightDate: _nullableString(json['flight_date']),
      flightNo: _nullableString(json['flight_no']),
      aircraftNo: _nullableString(json['aircraft_no']),
      gate: _nullableString(json['gate']),
      baggageCount: _nullableInt(json['baggage_count']),
      staffCount: _nullableInt(json['staff_count']),
      inspector: _nullableString(json['inspector']),
      carrierRep: _nullableString(json['carrier_rep']),
      groundStaff: _nullableString(json['ground_staff']),
      remark: _nullableString(json['remark']),
      checkResult: _nullableString(json['check_result']),
      taskType: _nullableString(json['task_type']),
      photosJson: _nullableString(json['photos_json']),
      photoPath: _nullableString(json['photoPath']),
      recognitionStatus: _parseRecognitionStatus(
        _nullableString(json['recognition_status']) ?? _nullableString(json['photoStatus']),
      ),
      createdAt: _nullableInt(json['created_at']),
      updatedAt: _nullableInt(json['updated_at']),
      createdAtMillis: _nullableInt(json['createdAtMillis']),
      recognitionError: _nullableString(json['recognitionError']),
    );
  }

  /// Maps a SQLite row from `tasks` to the immutable domain model.
  factory Task.fromDatabaseMap(Map<String, Object?> row) {
    return Task._(
      id: _asString(row['id']),
      status: _asString(row['status'], fallback: '待通知'),
      notifyTime: _nullableInt(row['notify_time']),
      arriveTime: _nullableInt(row['arrive_time']),
      startCheckTime: _nullableInt(row['start_check_time']),
      leaveTime: _nullableInt(row['leave_time']),
      endCheckTime: _nullableInt(row['end_check_time']),
      airline: _asString(row['airline']),
      flightDate: normalizeFlightDate(_asString(row['flight_date'])),
      flightNo: _asString(row['flight_no']).toUpperCase(),
      aircraftNo: normalizeAircraftNo(_asString(row['aircraft_no'])),
      gate: _asString(row['gate']),
      baggageCount: _asInt(row['baggage_count']),
      staffCount: _asInt(row['staff_count']),
      inspector: _asString(row['inspector']),
      carrierRep: _asString(row['carrier_rep']),
      groundStaff: _asString(row['ground_staff']),
      remark: _asString(row['remark']),
      checkResult: _asString(
        row['check_result'],
        fallback: TaskFields.defaultCheckResult,
      ),
      taskType: _asString(
        row['task_type'],
        fallback: TaskFields.defaultTaskType,
      ),
      photosJson: _normalizePhotosJson(row['photos_json']),
      recognitionStatus: _parseRecognitionStatus(
        _nullableString(row['recognition_status']),
      ),
      createdAt: _asInt(row['created_at']),
      updatedAt: _asInt(row['updated_at']),
      recognitionError: null,
    );
  }

  final String id;
  final String status;
  final int? notifyTime;
  final int? arriveTime;
  final int? startCheckTime;
  final int? leaveTime;
  final int? endCheckTime;
  final String airline;
  final String flightDate;
  final String flightNo;
  final String aircraftNo;
  final String gate;
  final int baggageCount;
  final int staffCount;
  final String inspector;
  final String carrierRep;
  final String groundStaff;
  final String remark;
  final String checkResult;
  final String taskType;
  final String photosJson;
  final RecognitionStatus recognitionStatus;
  final int createdAt;
  final int updatedAt;

  /// Runtime-only message; the requested SQLite schema has no error column.
  final String? recognitionError;

  int? get notifiedAtMillis => notifyTime;
  int? get arrivedAtMillis => arriveTime;
  int? get startCheckAtMillis => startCheckTime;
  int? get withdrawAtMillis => leaveTime;
  int? get checkCompleteAtMillis => endCheckTime;
  int get createdAtMillis => createdAt;

  bool get isWithdrawn => leaveTime != null;
  bool get hasPhoto => photos.isNotEmpty;
  String? get photoPath => photos.isEmpty ? null : photos.first;

  TaskFields get fields => TaskFields(
    airline: airline,
    flightDate: flightDate,
    flightNo: flightNo,
    aircraftNo: aircraftNo,
    gate: gate,
    baggageCount: baggageCount,
    staffCount: staffCount,
    securityStaff: splitStaffNames(inspector),
    groundStaff: groundStaff,
    carrierRep: carrierRep,
    remark: remark,
    checkResult: checkResult,
    taskType: taskType,
  );

  List<String> get photos {
    final Object? decoded = jsonDecode(photosJson);
    if (decoded is List<dynamic>) {
      return decoded
          .map((Object? item) => item?.toString().trim() ?? '')
          .where((String item) => item.isNotEmpty)
          .toList(growable: false);
    }
    return const <String>[];
  }

  String get statusLabel {
    return switch (status) {
      'pending' || '待通知' => '待通知',
      'notified' || '已接通知' => '已接通知',
      'arrived' || 'checking' || '已到岗' => '已到岗',
      'completed' || '已撤岗' => '已撤岗',
      _ => _deriveStatus(
        notifyTime: notifyTime,
        arriveTime: arriveTime,
        startCheckTime: startCheckTime,
        leaveTime: leaveTime,
      ),
    };
  }

  /// Exact column map for the `tasks` SQLite table.
  Map<String, Object?> toDatabaseMap() {
    return <String, Object?>{
      'id': id,
      'status': status,
      'notify_time': notifyTime,
      'arrive_time': arriveTime,
      'start_check_time': startCheckTime,
      'leave_time': leaveTime,
      'end_check_time': endCheckTime,
      'airline': airline,
      'flight_date': flightDate,
      'flight_no': flightNo,
      'aircraft_no': aircraftNo,
      'gate': gate,
      'baggage_count': baggageCount,
      'staff_count': staffCount,
      'inspector': inspector,
      'carrier_rep': carrierRep,
      'ground_staff': groundStaff,
      'remark': remark,
      'check_result': checkResult,
      'task_type': taskType,
      'photos_json': photosJson,
      'recognition_status': recognitionStatus.name,
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'status': status,
      'createdAtMillis': createdAt,
      'notifiedAtMillis': notifyTime,
      'arrivedAtMillis': arriveTime,
      'startCheckAtMillis': startCheckTime,
      'withdrawAtMillis': leaveTime,
      'checkCompleteAtMillis': endCheckTime,
      'fields': fields.toJson(),
      'photoPath': photoPath,
      'photoStatus': recognitionStatus.name,
      'recognitionError': recognitionError,
    };
  }

  Task copyWith({
    String? status,
    Object? notifyTime = _notProvided,
    Object? arriveTime = _notProvided,
    Object? startCheckTime = _notProvided,
    Object? leaveTime = _notProvided,
    Object? endCheckTime = _notProvided,
    String? airline,
    String? flightDate,
    String? flightNo,
    String? aircraftNo,
    String? gate,
    int? baggageCount,
    int? staffCount,
    String? inspector,
    String? carrierRep,
    String? groundStaff,
    String? remark,
    String? checkResult,
    String? taskType,
    Object? photosJson = _notProvided,
    RecognitionStatus? recognitionStatus,
    int? createdAt,
    int? updatedAt,
    Object? recognitionError = _notProvided,
    // Compatibility inputs used by the existing app layer.
    TaskFields? fields,
    Object? notifiedAtMillis = _notProvided,
    Object? arrivedAtMillis = _notProvided,
    Object? startCheckAtMillis = _notProvided,
    Object? withdrawAtMillis = _notProvided,
    Object? checkCompleteAtMillis = _notProvided,
    Object? photoPath = _notProvided,
    int? recognizedAtMillis,
  }) {
    final int? nextNotify = identical(notifyTime, _notProvided)
        ? (identical(notifiedAtMillis, _notProvided) ? this.notifyTime : notifiedAtMillis as int?)
        : notifyTime as int?;
    final int? nextArrive = identical(arriveTime, _notProvided)
        ? (identical(arrivedAtMillis, _notProvided) ? this.arriveTime : arrivedAtMillis as int?)
        : arriveTime as int?;
    final int? nextStart = identical(startCheckTime, _notProvided)
        ? (identical(startCheckAtMillis, _notProvided)
              ? this.startCheckTime
              : startCheckAtMillis as int?)
        : startCheckTime as int?;
    final int? nextLeave = identical(leaveTime, _notProvided)
        ? (identical(withdrawAtMillis, _notProvided) ? this.leaveTime : withdrawAtMillis as int?)
        : leaveTime as int?;
    final int? nextEnd = identical(endCheckTime, _notProvided)
        ? (identical(checkCompleteAtMillis, _notProvided)
              ? this.endCheckTime
              : checkCompleteAtMillis as int?)
        : endCheckTime as int?;

    final TaskFields mergedFields = (fields ?? this.fields).copyWith(
      airline: airline,
      flightDate: flightDate,
      flightNo: flightNo,
      aircraftNo: aircraftNo,
      gate: gate,
      baggageCount: baggageCount,
      staffCount: staffCount,
      securityStaff: inspector == null ? null : splitStaffNames(inspector),
      carrierRep: carrierRep,
      groundStaff: groundStaff,
      remark: remark,
      checkResult: checkResult,
      taskType: taskType,
    );

    final String nextPhotosJson;
    if (!identical(photosJson, _notProvided)) {
      nextPhotosJson = _normalizePhotosJson(photosJson);
    } else if (!identical(photoPath, _notProvided)) {
      nextPhotosJson = _photosJsonForPath(photoPath as String?);
    } else {
      nextPhotosJson = this.photosJson;
    }

    final String? nextRecognitionError = identical(recognitionError, _notProvided)
        ? this.recognitionError
        : recognitionError as String?;

    return Task(
      id: id,
      status: status,
      notifyTime: nextNotify,
      arriveTime: nextArrive,
      startCheckTime: nextStart,
      leaveTime: nextLeave,
      endCheckTime: nextEnd,
      fields: mergedFields,
      photosJson: nextPhotosJson,
      recognitionStatus: recognitionStatus ?? this.recognitionStatus,
      recognitionError: nextRecognitionError,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? DateTime.now().millisecondsSinceEpoch,
    );
  }
}

/// Backward-compatible name for existing callers while the canonical model is [Task].
typedef LedgerTask = Task;

class TaskPhoto {
  const TaskPhoto({
    required this.id,
    required this.taskId,
    required this.path,
    required this.createdAt,
  });

  factory TaskPhoto.fromDatabaseMap(Map<String, Object?> row) {
    return TaskPhoto(
      id: _asInt(row['id']),
      taskId: _asString(row['task_id']),
      path: _asString(row['path']),
      createdAt: _asInt(row['created_at']),
    );
  }

  final int id;
  final String taskId;
  final String path;
  final int createdAt;
}

String normalizeFlightDate(String input) {
  final String value = input.trim();
  if (value.isEmpty) {
    return '';
  }
  final RegExpMatch? match = RegExp(
    r'(\d{4})\D+(\d{1,2})\D+(\d{1,2})',
  ).firstMatch(value);
  if (match != null) {
    final String year = match.group(1)!;
    final String month = match.group(2)!.padLeft(2, '0');
    final String day = match.group(3)!.padLeft(2, '0');
    return '$year.$month.$day';
  }
  final String digits = value.replaceAll(RegExp(r'\D'), '');
  if (digits.length == 8) {
    return '${digits.substring(0, 4)}.'
        '${digits.substring(4, 6)}.'
        '${digits.substring(6, 8)}';
  }
  return value;
}

String normalizeAircraftNo(String input) {
  String value = input.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '');
  if (value.startsWith('B') && !value.startsWith('B-')) {
    value = 'B-${value.substring(1)}';
  }
  return value;
}

List<String> splitStaffNames(String input) {
  return input
      .split(RegExp(r'[、,，;；\n]+'))
      .map((String value) => value.trim())
      .where((String value) => value.isNotEmpty)
      .toList(growable: false);
}

String _deriveStatus({
  required int? notifyTime,
  required int? arriveTime,
  required int? startCheckTime,
  required int? leaveTime,
}) {
  if (leaveTime != null) {
    return '已撤岗';
  }
  if (arriveTime != null || startCheckTime != null) {
    return '已到岗';
  }
  if (notifyTime != null) {
    return '已接通知';
  }
  return '待通知';
}

RecognitionStatus _parseRecognitionStatus(String? value) {
  return switch (value) {
    'pending' => RecognitionStatus.pending,
    'recognizing' => RecognitionStatus.recognizing,
    'recognized' => RecognitionStatus.recognized,
    _ => RecognitionStatus.idle,
  };
}

String _normalizePhotosJson(Object? value) {
  if (value is List<dynamic>) {
    final List<String> photos = value
        .map((Object? item) => item?.toString().trim() ?? '')
        .where((String item) => item.isNotEmpty)
        .toList(growable: false);
    return jsonEncode(photos);
  }
  if (value is String) {
    final String trimmed = value.trim();
    if (trimmed.isEmpty) {
      return '[]';
    }
    try {
      final Object? decoded = jsonDecode(trimmed);
      if (decoded is List<dynamic>) {
        return _normalizePhotosJson(decoded);
      }
    } on FormatException {
      return jsonEncode(<String>[trimmed]);
    }
  }
  return '[]';
}

String _photosJsonForPath(String? path) {
  if (path == null || path.trim().isEmpty) {
    return '[]';
  }
  return jsonEncode(<String>[path.trim()]);
}

String _asString(Object? value, {String fallback = ''}) {
  if (value == null) {
    return fallback;
  }
  if (value is String) {
    return value;
  }
  return value.toString();
}

String? _nullableString(Object? value) {
  if (value == null) {
    return null;
  }
  final String result = value.toString().trim();
  return result.isEmpty ? null : result;
}

int _asInt(Object? value) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  if (value is String) {
    final RegExpMatch? match = RegExp(r'-?\d+').firstMatch(value);
    return int.tryParse(match?.group(0) ?? '') ?? 0;
  }
  return 0;
}

int? _nullableInt(Object? value) {
  if (value == null) {
    return null;
  }
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  return int.tryParse(value.toString());
}

List<String> _asStringList(Object? value) {
  if (value is List<dynamic>) {
    return value
        .map((Object? item) => item?.toString().trim() ?? '')
        .where((String item) => item.isNotEmpty)
        .toList(growable: false);
  }
  if (value is String) {
    return splitStaffNames(value);
  }
  return const <String>[];
}
