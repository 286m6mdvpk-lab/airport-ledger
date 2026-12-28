import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/task.dart';
import 'photo_storage.dart';

class AccountUser {
  const AccountUser({
    required this.id,
    required this.username,
    required this.displayName,
    required this.role,
    required this.active,
  });

  factory AccountUser.fromJson(Map<String, dynamic> json) {
    return AccountUser(
      id: _intValue(json['id']),
      username: json['username']?.toString() ?? '',
      displayName: json['displayName']?.toString() ?? '',
      role: json['role']?.toString() ?? 'staff',
      active: json['active'] == true,
    );
  }

  final int id;
  final String username;
  final String displayName;
  final String role;
  final bool active;

  bool get isAdmin => role == 'admin';

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'username': username,
    'displayName': displayName,
    'role': role,
    'active': active,
  };
}

class AccountSession {
  const AccountSession({required this.token, required this.user});

  factory AccountSession.fromJson(Map<String, dynamic> json) {
    return AccountSession(
      token: json['token']?.toString() ?? '',
      user: AccountUser.fromJson(
        Map<String, dynamic>.from(
          json['user'] as Map<dynamic, dynamic>? ?? const <dynamic, dynamic>{},
        ),
      ),
    );
  }

  final String token;
  final AccountUser user;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'token': token,
    'user': user.toJson(),
  };
}

class RemoteLedgerTask {
  const RemoteLedgerTask({
    required this.task,
    required this.ownerName,
    required this.ownerId,
  });

  final Task task;
  final String ownerName;
  final int? ownerId;
}

class AccountService extends ChangeNotifier {
  AccountService({
    http.Client? client,
    this.photoLoader,
  }) : _client = client ?? http.Client();

  static const String _baseUrlKey = 'ledger_account_base_url';
  static const String _sessionKey = 'ledger_account_session';
  static const String defaultCloudBaseUrl = 'https://airport-ocr-pages.pages.dev';

  final http.Client _client;
  final Future<List<TaskPhoto>> Function(String taskId)? photoLoader;
  final Map<String, Future<void>> _syncQueues = <String, Future<void>>{};
  String _baseUrl = '';
  AccountSession? _session;

  String get baseUrl => _baseUrl;
  AccountSession? get session => _session;
  bool get isLoggedIn => _session != null;
  bool get isAdmin => _session?.user.isAdmin ?? false;

  Future<void> load() async {
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    String? storedBase = preferences.getString(_baseUrlKey);
    final String normalizedStored = _normalizeBaseUrl(storedBase ?? '');
    if (normalizedStored.isEmpty || _isLegacyLocalBaseUrl(normalizedStored)) {
      _baseUrl = defaultCloudBaseUrl;
      await preferences.setString(_baseUrlKey, _baseUrl);
    } else {
      _baseUrl = normalizedStored;
    }
    final String? sessionJson = preferences.getString(_sessionKey);
    if (sessionJson != null && sessionJson.isNotEmpty) {
      try {
        _session = AccountSession.fromJson(
          jsonDecode(sessionJson) as Map<String, dynamic>,
        );
      } catch (_) {
        _session = null;
      }
    }
  }

  Future<void> setBaseUrl(String value) async {
    _baseUrl = _normalizeBaseUrl(value);
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    await preferences.setString(_baseUrlKey, _baseUrl);
    notifyListeners();
  }

  Future<AccountSession> login(String username, String password) async {
    if (_baseUrl.isEmpty) {
      throw StateError('请先填写同步服务器地址');
    }
    final Map<String, dynamic> body = await _jsonRequest(
      '/api/login',
      method: 'POST',
      body: <String, dynamic>{
        'username': username.trim(),
        'password': password,
      },
      authenticated: false,
    );
    final AccountSession session = AccountSession.fromJson(body);
    if (session.token.isEmpty || session.user.id <= 0) {
      throw StateError('服务器返回的登录信息不完整');
    }
    _session = session;
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    await preferences.setString(_sessionKey, jsonEncode(session.toJson()));
    notifyListeners();
    return session;
  }

  Future<void> logout() async {
    if (_session != null) {
      try {
        await _jsonRequest(
          '/api/logout',
          method: 'POST',
          authenticated: true,
          allowEmpty: true,
        );
      } catch (_) {
        // Local logout still succeeds when the server is offline.
      }
    }
    _session = null;
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    await preferences.remove(_sessionKey);
    notifyListeners();
  }

  Future<List<RemoteLedgerTask>> listAllVisibleTasks() async {
    if (_session == null) {
      throw StateError('请先登录账号');
    }
    final Object? decoded = await _jsonRequestRaw('/api/tasks');
    if (decoded is! List<dynamic>) {
      throw StateError('任务列表格式不正确');
    }
    final List<RemoteLedgerTask> tasks = decoded
        .whereType<Map<dynamic, dynamic>>()
        .map((Map<dynamic, dynamic> raw) {
          final Map<String, dynamic> json = Map<String, dynamic>.from(raw);
          return RemoteLedgerTask(
            task: _taskFromServerJson(json),
            ownerName: json['ownerName']?.toString() ?? '',
            ownerId: _nullableInt(json['ownerId']),
          );
        })
        .where((RemoteLedgerTask item) => item.task.id.isNotEmpty)
        .toList(growable: false);
    tasks.sort((RemoteLedgerTask a, RemoteLedgerTask b) {
      final int byDate = b.task.businessDate.compareTo(a.task.businessDate);
      if (byDate != 0) {
        return byDate;
      }
      return b.task.updatedAt.compareTo(a.task.updatedAt);
    });
    return tasks;
  }

  Future<void> syncTaskIfNeeded(Task task) async {
    if (_session == null) {
      return;
    }
    final Future<void> previous = _syncQueues[task.id] ?? Future<void>.value();
    final Future<void> next = previous.catchError((Object _) {}).then((_) => _syncTaskNow(task));
    _syncQueues[task.id] = next;
    try {
      await next;
    } finally {
      if (identical(_syncQueues[task.id], next)) {
        _syncQueues.remove(task.id);
      }
    }
  }

  Future<void> _syncTaskNow(Task task) async {
    final List<Map<String, dynamic>> photos = <Map<String, dynamic>>[];
    final List<TaskPhoto> taskPhotos = await _loadPhotos(task.id);
    final Set<PhotoKind> usedKinds = <PhotoKind>{};
    for (final TaskPhoto photo
        in task.isWithdrawn ? taskPhotos.reversed : const Iterable<TaskPhoto>.empty()) {
      if (usedKinds.contains(photo.kind)) {
        continue;
      }
      final Uint8List? bytes = await PhotoStorage.readBytes(photo.path);
      if (bytes == null || bytes.isEmpty) {
        continue;
      }
      usedKinds.add(photo.kind);
      photos.add(<String, dynamic>{
        'id': '${task.id}_${photo.id}',
        'kind': photo.kind.name,
        'dataUrl': 'data:image/jpeg;base64,${base64Encode(bytes)}',
      });
    }
    final Map<String, dynamic> payload = <String, dynamic>{
      'id': task.id,
      'ownerId': _session!.user.id,
      'status': task.statusLabel,
      'gate': task.gate,
      'taskType': task.taskType,
      'notifyTime': task.notifyTime,
      'arriveTime': task.arriveTime,
      'startCheckTime': task.startCheckTime,
      'endCheckTime': task.endCheckTime,
      'leaveTime': task.leaveTime,
      'startCheckManual': task.startCheckManual,
      'checkCompleteManual': task.checkCompleteManual,
      'fields': task.fields.toJson(),
      'boxNote': task.boxNote,
      'checkResult': task.checkResult,
      'batteryItems': task.batteryItems
          .map((BatteryItem item) => item.toJson())
          .toList(growable: false),
      'manualFields': task.manualRecognizedFields.toList()..sort(),
      'recognitionStatus': task.recognitionStatus.name,
      'recognitionError': task.recognitionError ?? '',
      'photoIds': photos.map((Map<String, dynamic> item) => item['id']).toList(),
      'sentToGroup': task.sentToGroup,
      'submitted': task.isWithdrawn,
      'createdAt': task.createdAt,
      'updatedAt': task.updatedAt,
    };
    await _jsonRequestRaw(
      '/api/tasks/${Uri.encodeComponent(task.id)}',
      method: 'PUT',
      body: <String, dynamic>{'task': payload, 'photos': photos},
    );
  }

  Future<List<TaskPhoto>> _loadPhotos(String taskId) async {
    // Account sync is triggered after ViewModel has persisted photos. The
    // ViewModel passes the required data through the repository-backed helper
    // below when available.
    final Future<List<TaskPhoto>> Function(String taskId)? loader = photoLoader;
    return loader == null ? const <TaskPhoto>[] : loader(taskId);
  }

  Future<Map<String, dynamic>> _jsonRequest(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? body,
    bool authenticated = true,
    bool allowEmpty = false,
  }) async {
    final Object? result = await _jsonRequestRaw(
      path,
      method: method,
      body: body,
      authenticated: authenticated,
      allowEmpty: allowEmpty,
    );
    if (result is Map<dynamic, dynamic>) {
      return Map<String, dynamic>.from(result);
    }
    if (allowEmpty && result == null) {
      return <String, dynamic>{};
    }
    throw StateError('服务器响应格式不正确');
  }

  Future<Object?> _jsonRequestRaw(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? body,
    bool authenticated = true,
    bool allowEmpty = false,
  }) async {
    final Uri uri = Uri.parse('$_baseUrl$path');
    final Map<String, String> headers = <String, String>{
      'Accept': 'application/json',
      if (authenticated && _session != null) 'Authorization': 'Bearer ${_session!.token}',
      if (body != null) 'Content-Type': 'application/json; charset=utf-8',
    };
    late final http.Response response;
    switch (method) {
      case 'POST':
        response = await _client
            .post(uri, headers: headers, body: jsonEncode(body ?? const <String, dynamic>{}))
            .timeout(const Duration(seconds: 15));
        break;
      case 'PUT':
        response = await _client
            .put(uri, headers: headers, body: jsonEncode(body ?? const <String, dynamic>{}))
            .timeout(const Duration(seconds: 20));
        break;
      default:
        response = await _client.get(uri, headers: headers).timeout(const Duration(seconds: 15));
        break;
    }
    if (response.statusCode == 204) {
      return null;
    }
    Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      decoded = null;
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final String message = decoded is Map<dynamic, dynamic>
          ? decoded['error']?.toString() ?? ''
          : '';
      throw StateError(
        message.isEmpty ? '服务器请求失败（HTTP ${response.statusCode}）' : message,
      );
    }
    if (decoded == null && !allowEmpty) {
      throw StateError('服务器没有返回有效数据');
    }
    return decoded;
  }

  static Task _taskFromServerJson(Map<String, dynamic> json) {
    final Map<String, dynamic> fields = json['fields'] is Map<dynamic, dynamic>
        ? Map<String, dynamic>.from(json['fields'] as Map<dynamic, dynamic>)
        : <String, dynamic>{};
    fields['taskType'] ??= json['taskType'];
    fields['boxNote'] ??= json['boxNote'];
    fields['checkResult'] ??= json['checkResult'];
    fields['batteryItems'] ??= json['batteryItems'];
    fields['batteryDisposition'] ??= json['batteryDisposition'];
    return Task.fromJson(<String, dynamic>{
      ...json,
      'fields': fields,
      'notify_time': json['notifyTime'],
      'arrive_time': json['arriveTime'],
      'start_check_time': json['startCheckTime'],
      'leave_time': json['leaveTime'],
      'end_check_time': json['endCheckTime'],
      'created_at': json['createdAt'],
      'updated_at': json['updatedAt'],
      'recognition_status': json['recognitionStatus'],
      'manual_recognized_fields': json['manualFields'],
    });
  }

  String _normalizeBaseUrl(String value) {
    String trimmed = value.trim();
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    if (trimmed.endsWith('/api')) {
      trimmed = trimmed.substring(0, trimmed.length - 4);
    }
    return trimmed;
  }

  static bool _isLegacyLocalBaseUrl(String value) {
    final Uri? uri = Uri.tryParse(value);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      return false;
    }
    if (uri.port == 8443 || uri.port == 8787) {
      return true;
    }
    final String host = uri.host.toLowerCase();
    if (host == 'localhost' || host == '127.0.0.1' || host == '::1' || host.endsWith('.local')) {
      return true;
    }
    final List<int> parts = host
        .split('.')
        .map((String part) => int.tryParse(part) ?? -1)
        .toList(growable: false);
    if (parts.length != 4 || parts.any((int part) => part < 0 || part > 255)) {
      return false;
    }
    return parts[0] == 10 ||
        parts[0] == 127 ||
        (parts[0] == 192 && parts[1] == 168) ||
        (parts[0] == 172 && parts[1] >= 16 && parts[1] <= 31);
  }
}

int _intValue(Object? value) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

int? _nullableInt(Object? value) {
  if (value == null) {
    return null;
  }
  return _intValue(value);
}
