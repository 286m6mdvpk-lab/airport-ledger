import 'dart:convert';

const Object _notProvided = Object();

enum RecognitionStatus { idle, pending, recognizing, recognized }

enum RecognitionMergeMode { overwriteManual, preserveManual }

enum PhotoKind { sign, luggage, battery }

enum ServiceStaffMode { automatic, include, exclude }

class BatteryItem {
  const BatteryItem({
    required this.name,
    this.quantity = 1,
    this.unit = '个',
  });

  final String name;
  final int quantity;
  final String unit;

  factory BatteryItem.fromJson(Map<String, dynamic> json) {
    return BatteryItem(
      name: _asString(json['name']).trim(),
      quantity: (_nullableInt(json['quantity']) ?? 1).clamp(1, 999),
      unit: _asString(json['unit'], fallback: '个').trim().isEmpty
          ? '个'
          : _asString(json['unit']).trim(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'name': name,
      'quantity': quantity,
      'unit': unit,
    };
  }

  String toLedgerText() => '$quantity$unit$name';

  BatteryItem copyWith({String? name, int? quantity, String? unit}) {
    return BatteryItem(
      name: name ?? this.name,
      quantity: quantity ?? this.quantity,
      unit: unit ?? this.unit,
    );
  }
}

class TaskFields {
  const TaskFields({
    this.airline = '',
    this.flightDate = '',
    this.flightNo = '',
    this.aircraftNo = '',
    this.gate = '',
    this.baggageCount,
    this.staffCount,
    this.securityStaff = const <String>[],
    this.groundStaff = '',
    this.carrierRep = '',
    this.remark = '',
    this.taskType = defaultTaskType,
    this.checkResult = defaultCheckResult,
    this.boxNote = '',
    this.batteryItems = const <BatteryItem>[],
    this.batteryDisposition = defaultBatteryDisposition,
    this.serviceStaffMode = ServiceStaffMode.automatic,
  });

  static const String defaultTaskType = '溢出行李安检';
  static const String defaultCheckResult = '未检查出锂电池设备（含锂电池设备）';
  static const String defaultBatteryDisposition = '已让旅客随身携带';
  static const String pendingBaggageLabel = '件数待确认';
  static const String noLuggageCheckResult = '未开包检查';

  static const List<String> recognitionFieldKeys = <String>[
    'airline',
    'flightDate',
    'flightNo',
    'aircraftNo',
    'gate',
    'baggageCount',
    'staffCount',
    'securityStaff',
    'groundStaff',
    'carrierRep',
    'remark',
  ];

  static const Map<String, String> airlineByFlightPrefix = <String, String>{
    'CA': '中国国际航空',
    'CZ': '中国南方航空',
    'MU': '中国东方航空',
    'FM': '上海航空',
    'KN': '中国联合航空',
    'HU': '海南航空',
    'ZH': '深圳航空',
    'MF': '厦门航空',
    'SC': '山东航空',
    '3U': '四川航空',
    '9C': '春秋航空',
    'HO': '吉祥航空',
    'BK': '奥凯航空',
    'JD': '首都航空',
    'PN': '西部航空',
    'EU': '成都航空',
    'G5': '华夏航空',
    'KY': '昆明航空',
    'AQ': '九元航空',
    'TV': '西藏航空',
    'A6': '湖南航空',
  };

  static const List<String> batteryPresets = <String>[
    '充电宝',
    '暖手宝',
    '卷发棒',
    '手机',
    '平板',
    '笔记本电脑',
    '相机/无人机电池',
    '电动牙刷',
    '蓝牙耳机',
    '其他',
  ];

  final String airline;
  final String flightDate;
  final String flightNo;
  final String aircraftNo;
  final String gate;
  final int? baggageCount;
  final int? staffCount;
  final List<String> securityStaff;
  final String groundStaff;
  final String carrierRep;
  final String remark;
  final String taskType;
  final String checkResult;
  final String boxNote;
  final List<BatteryItem> batteryItems;
  final String batteryDisposition;
  final ServiceStaffMode serviceStaffMode;

  bool get hasNoLuggage => baggageCount == 0;
  bool get baggageCountPending => baggageCount == null;

  static String normalizeFlightNo(String value) {
    return value.replaceAll(RegExp(r'\s+'), '').trim().toUpperCase();
  }

  static bool isValidFlightNo(String value) {
    return RegExp(r'^[A-Z0-9]{2}\d{3,4}$').hasMatch(normalizeFlightNo(value));
  }

  static String airlineFromFlightNo(String value) {
    final String normalized = normalizeFlightNo(value);
    if (!isValidFlightNo(normalized)) {
      return '';
    }
    return airlineByFlightPrefix[normalized.substring(0, 2)] ?? '';
  }

  bool get isNoGroundServiceAirline {
    final String normalized = airline.replaceAll(' ', '');
    final String prefix = normalizeFlightNo(flightNo).padRight(2).substring(0, 2);
    return normalized == '深圳航空' ||
        normalized == '深航' ||
        normalized == '南方航空' ||
        normalized == '南航' ||
        prefix == 'ZH' ||
        prefix == 'CZ';
  }

  bool get includeServiceStaff {
    return switch (serviceStaffMode) {
      ServiceStaffMode.include => true,
      ServiceStaffMode.exclude => false,
      ServiceStaffMode.automatic => !isNoGroundServiceAirline && groundStaff.trim().isNotEmpty,
    };
  }

  String get batteryInspectionSentence {
    if (batteryItems.isEmpty) {
      return defaultCheckResult;
    }
    final String items = batteryItems
        .where((BatteryItem item) => item.name.trim().isNotEmpty)
        .map((BatteryItem item) => item.toLedgerText())
        .join();
    if (items.isEmpty) {
      return defaultCheckResult;
    }
    return '检查出$items$batteryDisposition';
  }

  factory TaskFields.fromVisionJson(Map<String, dynamic> json) {
    final String flightNo = normalizeFlightNo(_asString(json['flightNo']));
    final String derivedAirline = airlineFromFlightNo(flightNo);
    return TaskFields(
      airline: derivedAirline.isEmpty ? _asString(json['airline']).trim() : derivedAirline,
      flightDate: normalizeFlightDate(_asString(json['flightDate'])),
      flightNo: flightNo,
      aircraftNo: normalizeAircraftNo(_asString(json['aircraftNo'])),
      gate: _asString(json['gate']).trim(),
      baggageCount: _nullableCount(json['baggageCount']),
      staffCount: _nullableCount(json['staffCount']),
      securityStaff: _asStringList(json['securityStaff']),
      groundStaff: _asString(json['groundStaff']).trim(),
      carrierRep: _asString(json['carrierRep']).trim(),
      remark: _asString(json['remark']).trim(),
    );
  }

  factory TaskFields.fromJson(Map<String, dynamic> json) {
    final String taskType = _asString(json['taskType']).trim();
    final String checkResult = _asString(json['checkResult']).trim();
    final String disposition = _asString(json['batteryDisposition']).trim();
    final String flightNo = normalizeFlightNo(_asString(json['flightNo']));
    final String derivedAirline = airlineFromFlightNo(flightNo);
    return TaskFields(
      airline: derivedAirline.isEmpty ? _asString(json['airline']).trim() : derivedAirline,
      flightDate: normalizeFlightDate(_asString(json['flightDate'])),
      flightNo: flightNo,
      aircraftNo: normalizeAircraftNo(_asString(json['aircraftNo'])),
      gate: _asString(json['gate']).trim(),
      baggageCount: _nullableCount(json['baggageCount']),
      staffCount: _nullableCount(json['staffCount']),
      securityStaff: _asStringList(json['securityStaff']),
      groundStaff: _asString(json['groundStaff']).trim(),
      carrierRep: _asString(json['carrierRep']).trim(),
      remark: _asString(json['remark']).trim(),
      taskType: taskType.isEmpty ? defaultTaskType : taskType,
      checkResult: checkResult.isEmpty ? defaultCheckResult : checkResult,
      boxNote: _asString(json['boxNote']).trim(),
      batteryItems: _batteryItemsFromObject(json['batteryItems']),
      batteryDisposition: disposition.isEmpty ? defaultBatteryDisposition : disposition,
      serviceStaffMode: serviceStaffModeFromString(
        _asString(json['serviceStaffMode']),
      ),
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
      'boxNote': boxNote,
      'batteryItems': batteryItems.map((BatteryItem item) => item.toJson()).toList(growable: false),
      'batteryDisposition': batteryDisposition,
      'serviceStaffMode': serviceStaffMode.name,
    };
  }

  Set<String> changedRecognitionFields(TaskFields next) {
    final Set<String> changed = <String>{};
    if (airline != next.airline) {
      changed.add('airline');
    }
    if (flightDate != next.flightDate) {
      changed.add('flightDate');
    }
    if (flightNo != next.flightNo) {
      changed.add('flightNo');
    }
    if (aircraftNo != next.aircraftNo) {
      changed.add('aircraftNo');
    }
    if (gate != next.gate) {
      changed.add('gate');
    }
    if (baggageCount != next.baggageCount) {
      changed.add('baggageCount');
    }
    if (staffCount != next.staffCount) {
      changed.add('staffCount');
    }
    if (!_sameStringList(securityStaff, next.securityStaff)) {
      changed.add('securityStaff');
    }
    if (groundStaff != next.groundStaff) {
      changed.add('groundStaff');
    }
    if (carrierRep != next.carrierRep) {
      changed.add('carrierRep');
    }
    if (remark != next.remark) {
      changed.add('remark');
    }
    return changed;
  }

  TaskFields mergeRecognized(
    TaskFields recognized, {
    required Set<String> manualFields,
    required RecognitionMergeMode mode,
  }) {
    final bool preserve = mode == RecognitionMergeMode.preserveManual && manualFields.isNotEmpty;
    bool update(String key) => !preserve || !manualFields.contains(key);

    TaskFields next = this;
    if (update('flightNo')) {
      next = next.copyWith(flightNo: recognized.flightNo);
    }
    if (update('airline')) {
      next = next.copyWith(airline: recognized.airline);
    }
    if (update('flightDate')) {
      next = next.copyWith(flightDate: recognized.flightDate);
    }
    if (update('aircraftNo')) {
      next = next.copyWith(aircraftNo: recognized.aircraftNo);
    }
    if (update('gate')) {
      next = next.copyWith(gate: recognized.gate);
    }
    if (update('baggageCount')) {
      next = next.copyWith(baggageCount: recognized.baggageCount);
    }
    if (update('staffCount')) {
      next = next.copyWith(staffCount: recognized.staffCount);
    }
    if (update('securityStaff')) {
      next = next.copyWith(securityStaff: recognized.securityStaff);
    }
    if (update('groundStaff')) {
      next = next.copyWith(groundStaff: recognized.groundStaff);
    }
    if (update('carrierRep')) {
      next = next.copyWith(carrierRep: recognized.carrierRep);
    }
    if (update('remark')) {
      next = next.copyWith(remark: recognized.remark);
    }
    return next.copyWith(serviceStaffMode: ServiceStaffMode.automatic);
  }

  TaskFields copyWith({
    String? airline,
    String? flightDate,
    String? flightNo,
    String? aircraftNo,
    String? gate,
    Object? baggageCount = _notProvided,
    Object? staffCount = _notProvided,
    List<String>? securityStaff,
    String? groundStaff,
    String? carrierRep,
    String? remark,
    String? taskType,
    String? checkResult,
    String? boxNote,
    List<BatteryItem>? batteryItems,
    String? batteryDisposition,
    Object? serviceStaffMode = _notProvided,
  }) {
    final String nextFlightNo = normalizeFlightNo(flightNo ?? this.flightNo);
    final String derivedAirline = airlineFromFlightNo(nextFlightNo);
    final String nextAirline = (airline ?? (derivedAirline.isEmpty ? this.airline : derivedAirline))
        .trim();
    final String nextTaskType = (taskType ?? this.taskType).trim();
    final String nextCheckResult = (checkResult ?? this.checkResult).trim();
    final String nextBoxNote = (boxNote ?? this.boxNote).trim();
    final String nextDisposition = (batteryDisposition ?? this.batteryDisposition).trim();
    final bool airlineChanged = airline != null && airline.trim() != this.airline.trim();
    final ServiceStaffMode nextServiceMode = identical(serviceStaffMode, _notProvided)
        ? (airlineChanged ? ServiceStaffMode.automatic : this.serviceStaffMode)
        : serviceStaffMode! as ServiceStaffMode;

    return TaskFields(
      airline: nextAirline,
      flightDate: normalizeFlightDate(flightDate ?? this.flightDate),
      flightNo: nextFlightNo,
      aircraftNo: normalizeAircraftNo(aircraftNo ?? this.aircraftNo),
      gate: (gate ?? this.gate).trim(),
      baggageCount: identical(baggageCount, _notProvided)
          ? this.baggageCount
          : baggageCount as int?,
      staffCount: identical(staffCount, _notProvided) ? this.staffCount : staffCount as int?,
      securityStaff: List<String>.unmodifiable(
        securityStaff ?? this.securityStaff,
      ),
      groundStaff: (groundStaff ?? this.groundStaff).trim(),
      carrierRep: (carrierRep ?? this.carrierRep).trim(),
      remark: (remark ?? this.remark).trim(),
      taskType: nextTaskType.isEmpty ? defaultTaskType : nextTaskType,
      checkResult: nextCheckResult.isEmpty ? defaultCheckResult : nextCheckResult,
      boxNote: nextBoxNote,
      batteryItems: List<BatteryItem>.unmodifiable(
        batteryItems ?? this.batteryItems,
      ),
      batteryDisposition: nextDisposition.isEmpty ? defaultBatteryDisposition : nextDisposition,
      serviceStaffMode: nextServiceMode,
    );
  }
}

/// Immutable domain task backed by the local `tasks` table.
class Task {
  factory Task({
    required String id,
    String? status,
    int? notifyTime,
    int? arriveTime,
    int? startCheckTime,
    int? leaveTime,
    int? endCheckTime,
    int? checkCompleteTime,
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
    String? boxNote,
    Object? batteryItemsJson = _notProvided,
    String? batteryDisposition,
    ServiceStaffMode? serviceStaffMode,
    String? photosJson,
    RecognitionStatus? recognitionStatus,
    int? createdAt,
    int? updatedAt,
    String? recognitionError,
    int? notifiedAtMillis,
    int? arrivedAtMillis,
    int? startCheckAtMillis,
    int? withdrawAtMillis,
    int? checkCompleteAtMillis,
    int? createdAtMillis,
    TaskFields? fields,
    String? photoPath,
    bool? sentToGroup,
    bool? photosCleared,
    int? growthLevel,
    bool? startCheckManual,
    bool? checkCompleteManual,
    Set<String> manualRecognizedFields = const <String>{},
  }) {
    final TaskFields source = fields ?? const TaskFields();
    final int? resolvedNotify = notifyTime ?? notifiedAtMillis;
    final int? resolvedArrive = arriveTime ?? arrivedAtMillis;
    final int? resolvedStart = startCheckTime ?? startCheckAtMillis;
    final int? resolvedLeave = leaveTime ?? withdrawAtMillis;
    final int? resolvedEnd =
        endCheckTime ??
        checkCompleteTime ??
        checkCompleteAtMillis ??
        (resolvedLeave == null ? null : resolvedLeave - 120000);
    final int resolvedCreated =
        createdAt ?? createdAtMillis ?? DateTime.now().millisecondsSinceEpoch;
    final List<BatteryItem> resolvedBatteryItems = List<BatteryItem>.unmodifiable(
      identical(batteryItemsJson, _notProvided)
          ? source.batteryItems
          : _batteryItemsFromObject(batteryItemsJson),
    );
    final String resolvedCheckResult = (checkResult ?? source.checkResult).trim();
    final String resolvedTaskType = (taskType ?? source.taskType).trim();
    final String resolvedFlightNo = TaskFields.normalizeFlightNo(
      flightNo ?? source.flightNo,
    );
    final String derivedAirline = TaskFields.airlineFromFlightNo(resolvedFlightNo);
    final String resolvedAirline = derivedAirline.isEmpty
        ? (airline ?? source.airline).trim()
        : derivedAirline;
    final String resolvedPhotos = photosJson != null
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
      airline: resolvedAirline,
      flightDate: normalizeFlightDate(flightDate ?? source.flightDate),
      flightNo: resolvedFlightNo,
      aircraftNo: normalizeAircraftNo(aircraftNo ?? source.aircraftNo),
      gate: (gate ?? source.gate).trim(),
      baggageCount: baggageCount ?? source.baggageCount,
      staffCount: staffCount ?? source.staffCount,
      inspector: (inspector ?? source.securityStaff.join('、')).trim(),
      carrierRep: (carrierRep ?? source.carrierRep).trim(),
      groundStaff: (groundStaff ?? source.groundStaff).trim(),
      remark: (remark ?? source.remark).trim(),
      checkResult: resolvedCheckResult.isEmpty
          ? TaskFields.defaultCheckResult
          : resolvedCheckResult,
      taskType: resolvedTaskType.isEmpty ? TaskFields.defaultTaskType : resolvedTaskType,
      boxNote: (boxNote ?? source.boxNote).trim(),
      batteryItemsJson: jsonEncode(
        resolvedBatteryItems.map((BatteryItem item) => item.toJson()).toList(growable: false),
      ),
      batteryDisposition: (batteryDisposition ?? source.batteryDisposition).trim().isEmpty
          ? TaskFields.defaultBatteryDisposition
          : (batteryDisposition ?? source.batteryDisposition).trim(),
      serviceStaffMode: serviceStaffMode ?? source.serviceStaffMode,
      photosJson: resolvedPhotos,
      recognitionStatus: recognitionStatus ?? RecognitionStatus.idle,
      createdAt: resolvedCreated,
      updatedAt: updatedAt ?? resolvedCreated,
      recognitionError: recognitionError,
      sentToGroup: sentToGroup ?? false,
      photosCleared: photosCleared ?? false,
      growthLevel: (growthLevel ?? 0).clamp(0, 4),
      startCheckManual: startCheckManual ?? false,
      checkCompleteManual: checkCompleteManual ?? false,
      manualRecognizedFieldsJson: jsonEncode(
        manualRecognizedFields.toList()..sort(),
      ),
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
    required this.boxNote,
    required this.batteryItemsJson,
    required this.batteryDisposition,
    required this.serviceStaffMode,
    required this.photosJson,
    required this.recognitionStatus,
    required this.createdAt,
    required this.updatedAt,
    required this.recognitionError,
    required this.sentToGroup,
    required this.photosCleared,
    required this.growthLevel,
    required this.startCheckManual,
    required this.checkCompleteManual,
    required this.manualRecognizedFieldsJson,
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
      fields: const TaskFields(gate: ''),
      growthLevel: 1,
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
      photosJson: _nullableString(json['photos_json']) ?? _nullableString(json['photosJson']),
      photoPath: _nullableString(json['photoPath']),
      recognitionStatus: parseRecognitionStatus(
        _nullableString(json['recognition_status']) ?? _nullableString(json['photoStatus']),
      ),
      createdAt: _nullableInt(json['created_at']) ?? _nullableInt(json['createdAtMillis']),
      updatedAt: _nullableInt(json['updated_at']),
      recognitionError: _nullableString(json['recognitionError']),
      sentToGroup: _nullableBool(json['sentToGroup']),
      photosCleared: _nullableBool(json['photosCleared']),
      growthLevel: _nullableInt(json['growthLevel']),
      manualRecognizedFields: _stringSetFromObject(
        json['manualRecognizedFields'] ?? json['manual_ocr_fields_json'],
      ),
    );
  }

  factory Task.fromDatabaseMap(Map<String, Object?> row) {
    return Task(
      id: _asString(row['id']),
      status: _asString(row['status'], fallback: '待通知'),
      notifyTime: _nullableInt(row['notify_time']),
      arriveTime: _nullableInt(row['arrive_time']),
      startCheckTime: _nullableInt(row['start_check_time']),
      leaveTime: _nullableInt(row['leave_time']),
      endCheckTime: _nullableInt(row['end_check_time']),
      airline: _asString(row['airline']),
      flightDate: _asString(row['flight_date']),
      flightNo: _asString(row['flight_no']),
      aircraftNo: _asString(row['aircraft_no']),
      gate: _asString(row['gate']),
      baggageCount: _nullableColumnCount(row['baggage_count']),
      staffCount: _nullableColumnCount(row['staff_count']),
      inspector: _asString(row['inspector']),
      carrierRep: _asString(row['carrier_rep']),
      groundStaff: _asString(row['ground_staff']),
      remark: _asString(row['remark']),
      checkResult: _asString(row['check_result']),
      taskType: _asString(row['task_type']),
      boxNote: _asString(row['box_note']),
      batteryItemsJson: _asString(row['battery_items_json'], fallback: '[]'),
      batteryDisposition: _asString(row['battery_disposition']),
      serviceStaffMode: serviceStaffModeFromString(
        _asString(row['service_staff_mode']),
      ),
      photosJson: _normalizePhotosJson(row['photos_json']),
      recognitionStatus: parseRecognitionStatus(
        _nullableString(row['recognition_status']),
      ),
      createdAt: _asInt(row['created_at']),
      updatedAt: _asInt(row['updated_at']),
      sentToGroup: _asInt(row['sent_to_group']) == 1,
      photosCleared: _asInt(row['photos_cleared']) == 1,
      growthLevel: _asInt(row['growth_level']),
      startCheckManual: _asInt(row['start_check_manual']) == 1,
      checkCompleteManual: _asInt(row['check_complete_manual']) == 1,
      manualRecognizedFields: _stringSetFromObject(
        row['manual_ocr_fields_json'],
      ),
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
  final int? baggageCount;
  final int? staffCount;
  final String inspector;
  final String carrierRep;
  final String groundStaff;
  final String remark;
  final String checkResult;
  final String taskType;
  final String boxNote;
  final String batteryItemsJson;
  final String batteryDisposition;
  final ServiceStaffMode serviceStaffMode;
  final String photosJson;
  final RecognitionStatus recognitionStatus;
  final int createdAt;
  final int updatedAt;
  final String? recognitionError;
  final bool sentToGroup;
  final bool photosCleared;
  final int growthLevel;
  final bool startCheckManual;
  final bool checkCompleteManual;
  final String manualRecognizedFieldsJson;

  int? get notifiedAtMillis => notifyTime;
  int? get arrivedAtMillis => arriveTime;
  int? get startCheckAtMillis => startCheckTime;
  int? get withdrawAtMillis => leaveTime;
  int? get checkCompleteAtMillis => endCheckTime;
  int? get checkCompleteTime => endCheckTime;
  int get createdAtMillis => createdAt;

  DateTime get businessDate => DateTime.fromMillisecondsSinceEpoch(notifyTime ?? createdAt);
  bool get isWithdrawn => leaveTime != null;
  bool get hasPhoto => photos.isNotEmpty;
  String? get photoPath => photos.isEmpty ? null : photos.first;
  int get decorationSeed => id.codeUnits.fold<int>(0, (int sum, int value) => sum + value);

  List<BatteryItem> get batteryItems {
    return _batteryItemsFromObject(batteryItemsJson);
  }

  Set<String> get manualRecognizedFields {
    return _stringSetFromObject(manualRecognizedFieldsJson);
  }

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
    taskType: taskType,
    checkResult: checkResult,
    boxNote: boxNote,
    batteryItems: batteryItems,
    batteryDisposition: batteryDisposition,
    serviceStaffMode: serviceStaffMode,
  );

  List<String> get photos {
    try {
      final Object? decoded = jsonDecode(photosJson);
      if (decoded is List<dynamic>) {
        return decoded
            .map((Object? item) => item?.toString().trim() ?? '')
            .where((String item) => item.isNotEmpty)
            .toList(growable: false);
      }
    } on FormatException {
      // Corrupt photo metadata is treated as an empty local list.
    }
    return const <String>[];
  }

  String get statusLabel {
    if (isWithdrawn) {
      return '已撤岗';
    }
    if (arriveTime != null || startCheckTime != null) {
      return '进行中';
    }
    if (notifyTime != null) {
      return '已接通知';
    }
    return '待通知';
  }

  String get displayGate => gate.trim().isEmpty ? '未选机位' : gate.trim();
  String get displayFlight => flightNo.trim().isEmpty ? '未识别航班' : flightNo.trim();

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
      'box_note': boxNote,
      'battery_items_json': batteryItemsJson,
      'battery_disposition': batteryDisposition,
      'service_staff_mode': serviceStaffMode.name,
      'photos_json': photosJson,
      'recognition_status': recognitionStatus.name,
      'sent_to_group': sentToGroup ? 1 : 0,
      'photos_cleared': photosCleared ? 1 : 0,
      'growth_level': growthLevel,
      'start_check_manual': startCheckManual ? 1 : 0,
      'check_complete_manual': checkCompleteManual ? 1 : 0,
      'manual_ocr_fields_json': manualRecognizedFieldsJson,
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
      'photosJson': photosJson,
      'photoStatus': recognitionStatus.name,
      'recognitionError': recognitionError,
      'sentToGroup': sentToGroup,
      'photosCleared': photosCleared,
      'growthLevel': growthLevel,
      'manualRecognizedFields': manualRecognizedFields.toList()..sort(),
    };
  }

  Task copyWith({
    String? status,
    Object? notifyTime = _notProvided,
    Object? arriveTime = _notProvided,
    Object? startCheckTime = _notProvided,
    Object? leaveTime = _notProvided,
    Object? endCheckTime = _notProvided,
    Object? checkCompleteTime = _notProvided,
    TaskFields? fields,
    Object? photosJson = _notProvided,
    RecognitionStatus? recognitionStatus,
    int? createdAt,
    int? updatedAt,
    Object? recognitionError = _notProvided,
    bool? sentToGroup,
    bool? photosCleared,
    int? growthLevel,
    bool? startCheckManual,
    bool? checkCompleteManual,
    Set<String>? manualRecognizedFields,
    Object? notifiedAtMillis = _notProvided,
    Object? arrivedAtMillis = _notProvided,
    Object? startCheckAtMillis = _notProvided,
    Object? withdrawAtMillis = _notProvided,
    Object? checkCompleteAtMillis = _notProvided,
    Object? photoPath = _notProvided,
  }) {
    int? chooseTime(Object? primary, Object? legacy, int? current) {
      if (!identical(primary, _notProvided)) {
        return primary as int?;
      }
      if (!identical(legacy, _notProvided)) {
        return legacy as int?;
      }
      return current;
    }

    final int? nextNotify = chooseTime(
      notifyTime,
      notifiedAtMillis,
      this.notifyTime,
    );
    final int? nextArrive = chooseTime(
      arriveTime,
      arrivedAtMillis,
      this.arriveTime,
    );
    final int? nextStart = chooseTime(
      startCheckTime,
      startCheckAtMillis,
      this.startCheckTime,
    );
    final int? nextLeave = chooseTime(
      leaveTime,
      withdrawAtMillis,
      this.leaveTime,
    );
    final int? nextEnd = !identical(checkCompleteTime, _notProvided)
        ? checkCompleteTime as int?
        : chooseTime(
            endCheckTime,
            checkCompleteAtMillis,
            this.endCheckTime,
          );
    final TaskFields nextFields = fields ?? this.fields;
    final String nextPhotosJson;
    if (!identical(photosJson, _notProvided)) {
      nextPhotosJson = _normalizePhotosJson(photosJson);
    } else if (!identical(photoPath, _notProvided)) {
      nextPhotosJson = _photosJsonForPath(photoPath as String?);
    } else {
      nextPhotosJson = this.photosJson;
    }
    final String? nextError = identical(recognitionError, _notProvided)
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
      fields: nextFields,
      photosJson: nextPhotosJson,
      recognitionStatus: recognitionStatus ?? this.recognitionStatus,
      recognitionError: nextError,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? DateTime.now().millisecondsSinceEpoch,
      sentToGroup: sentToGroup ?? this.sentToGroup,
      photosCleared: photosCleared ?? this.photosCleared,
      growthLevel: growthLevel ?? this.growthLevel,
      startCheckManual: startCheckManual ?? this.startCheckManual,
      checkCompleteManual: checkCompleteManual ?? this.checkCompleteManual,
      manualRecognizedFields: manualRecognizedFields ?? this.manualRecognizedFields,
    );
  }
}

typedef LedgerTask = Task;

class TaskPhoto {
  const TaskPhoto({
    required this.id,
    required this.taskId,
    required this.path,
    required this.createdAt,
    this.kind = PhotoKind.sign,
  });

  factory TaskPhoto.fromDatabaseMap(Map<String, Object?> row) {
    return TaskPhoto(
      id: _asInt(row['id']),
      taskId: _asString(row['task_id']),
      path: _asString(row['path']),
      kind: photoKindFromString(_asString(row['kind'])),
      createdAt: _asInt(row['created_at']),
    );
  }

  final int id;
  final String taskId;
  final String path;
  final PhotoKind kind;
  final int createdAt;
}

class AuditLog {
  const AuditLog({
    required this.id,
    required this.taskId,
    required this.fieldName,
    required this.oldValue,
    required this.newValue,
    required this.changedAt,
  });

  factory AuditLog.fromDatabaseMap(Map<String, Object?> row) {
    return AuditLog(
      id: _asInt(row['id']),
      taskId: _asString(row['task_id']),
      fieldName: _asString(row['field_name']),
      oldValue: _asString(row['old_value']),
      newValue: _asString(row['new_value']),
      changedAt: _asInt(row['changed_at']),
    );
  }

  final int id;
  final String taskId;
  final String fieldName;
  final String oldValue;
  final String newValue;
  final int changedAt;
}

class DiagnosticLog {
  const DiagnosticLog({
    required this.id,
    this.taskId,
    required this.category,
    required this.message,
    required this.createdAt,
  });

  factory DiagnosticLog.fromDatabaseMap(Map<String, Object?> row) {
    return DiagnosticLog(
      id: _asInt(row['id']),
      taskId: _nullableString(row['task_id']),
      category: _asString(row['category']),
      message: _asString(row['message']),
      createdAt: _asInt(row['created_at']),
    );
  }

  final int id;
  final String? taskId;
  final String category;
  final String message;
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
    return '${match.group(1)}.'
        '${match.group(2)!.padLeft(2, '0')}.'
        '${match.group(3)!.padLeft(2, '0')}';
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
  if (value.isEmpty) {
    return '';
  }
  value = value.replaceAll('—', '-').replaceAll('−', '-');
  if (value.startsWith('8-')) {
    value = 'B-${value.substring(2)}';
  } else if (value.startsWith('B') && !value.startsWith('B-')) {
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

RecognitionStatus parseRecognitionStatus(String? value) {
  return switch (value) {
    'pending' => RecognitionStatus.pending,
    'recognizing' => RecognitionStatus.recognizing,
    'recognized' => RecognitionStatus.recognized,
    _ => RecognitionStatus.idle,
  };
}

PhotoKind photoKindFromString(String? value) {
  return switch (value) {
    'luggage' => PhotoKind.luggage,
    'battery' => PhotoKind.battery,
    _ => PhotoKind.sign,
  };
}

ServiceStaffMode serviceStaffModeFromString(String? value) {
  return switch (value) {
    'include' => ServiceStaffMode.include,
    'exclude' => ServiceStaffMode.exclude,
    _ => ServiceStaffMode.automatic,
  };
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

List<BatteryItem> _batteryItemsFromObject(Object? value) {
  if (value is List<dynamic>) {
    final List<BatteryItem> result = <BatteryItem>[];
    for (final Object? item in value) {
      if (item is Map<dynamic, dynamic>) {
        final BatteryItem parsed = BatteryItem.fromJson(
          Map<String, dynamic>.from(item),
        );
        if (parsed.name.isNotEmpty) {
          result.add(parsed);
        }
      }
    }
    return result;
  }
  if (value is String) {
    final String trimmed = value.trim();
    if (trimmed.isEmpty || trimmed == '[]') {
      return const <BatteryItem>[];
    }
    try {
      return _batteryItemsFromObject(jsonDecode(trimmed));
    } on FormatException {
      return const <BatteryItem>[];
    }
  }
  return const <BatteryItem>[];
}

String _normalizePhotosJson(Object? value) {
  if (value is List<dynamic>) {
    return jsonEncode(
      value
          .map((Object? item) => item?.toString().trim() ?? '')
          .where((String item) => item.isNotEmpty)
          .toList(growable: false),
    );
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

int? _nullableCount(Object? value) {
  if (value == null) {
    return null;
  }
  if (value is String && value.trim().isEmpty) {
    return null;
  }
  if (value is String && value.trim() == '零') {
    return 0;
  }
  final RegExpMatch? match = RegExp(
    r'^\s*(\d{1,3})',
  ).firstMatch(value.toString());
  final int? parsed = int.tryParse(match?.group(1) ?? '');
  if (parsed == null || parsed < 0) {
    return null;
  }
  return parsed.clamp(0, 999);
}

int? _nullableColumnCount(Object? value) {
  final int? parsed = _nullableCount(value);
  if (parsed == null) {
    return null;
  }
  return parsed;
}

String _asString(Object? value, {String fallback = ''}) {
  if (value == null) {
    return fallback;
  }
  return value is String ? value : value.toString();
}

String? _nullableString(Object? value) {
  if (value == null) {
    return null;
  }
  final String result = value.toString().trim();
  return result.isEmpty ? null : result;
}

int _asInt(Object? value, {int fallback = 0}) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  if (value is String) {
    return int.tryParse(value.trim()) ?? fallback;
  }
  return fallback;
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

bool? _nullableBool(Object? value) {
  if (value is bool) {
    return value;
  }
  if (value is num) {
    return value != 0;
  }
  if (value is String) {
    return value == '1' || value.toLowerCase() == 'true';
  }
  return null;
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

Set<String> _stringSetFromObject(Object? value) {
  if (value is List<dynamic>) {
    return _asStringList(value).toSet();
  }
  if (value is String) {
    final String trimmed = value.trim();
    if (trimmed.isEmpty) {
      return const <String>{};
    }
    try {
      final Object? decoded = jsonDecode(trimmed);
      if (decoded is List<dynamic>) {
        return _asStringList(decoded).toSet();
      }
    } on FormatException {
      return const <String>{};
    }
  }
  return const <String>{};
}

bool _sameStringList(List<String> left, List<String> right) {
  if (left.length != right.length) {
    return false;
  }
  for (int index = 0; index < left.length; index += 1) {
    if (left[index] != right[index]) {
      return false;
    }
  }
  return true;
}
