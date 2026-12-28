import 'dart:convert';

import 'package:airport_ledger/services/account_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('admin account lists every user task with newest date first', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final MockClient client = MockClient((http.Request request) async {
      if (request.url.path == '/api/login') {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'token': 'token-1',
            'user': <String, dynamic>{
              'id': 1,
              'username': 'admin',
              'displayName': '管理员',
              'role': 'admin',
              'active': true,
            },
          }),
          200,
          headers: <String, String>{
            'content-type': 'application/json; charset=utf-8',
          },
        );
      }
      if (request.url.path == '/api/tasks') {
        expect(request.headers['authorization'], 'Bearer token-1');
        return http.Response(
          jsonEncode(<Map<String, dynamic>>[
            _serverTask(
              id: 'old',
              notifyTime: DateTime(2026, 12, 25, 8).millisecondsSinceEpoch,
              ownerName: '甲',
            ),
            _serverTask(
              id: 'new',
              notifyTime: DateTime(2026, 12, 27, 18).millisecondsSinceEpoch,
              ownerName: '乙',
            ),
          ]),
          200,
          headers: <String, String>{
            'content-type': 'application/json; charset=utf-8',
          },
        );
      }
      return http.Response(jsonEncode(<String, dynamic>{}), 404);
    });
    final AccountService service = AccountService(client: client);
    await service.load();
    await service.setBaseUrl('https://ledger.test/');
    final AccountSession session = await service.login('admin', 'secret');

    final List<RemoteLedgerTask> tasks = await service.listAllVisibleTasks();

    expect(session.user.isAdmin, isTrue);
    expect(tasks.map((RemoteLedgerTask item) => item.task.id), <String>[
      'new',
      'old',
    ]);
    expect(tasks.first.ownerName, '乙');
    expect(tasks.first.task.fields.flightNo, 'CZ3561');
    expect(tasks.first.task.fields.gate, '568A');
  });

  test('migrates a local sync address to the cloud without logging out', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'ledger_account_base_url': 'https://192.168.1.12:8443',
      'ledger_account_session': jsonEncode(<String, dynamic>{
        'token': 'existing-token',
        'user': <String, dynamic>{
          'id': 1,
          'username': 'admin',
          'displayName': '管理员',
          'role': 'admin',
          'active': true,
        },
      }),
    });
    final AccountService service = AccountService();

    await service.load();

    expect(service.baseUrl, AccountService.defaultCloudBaseUrl);
    expect(service.isLoggedIn, isTrue);
    expect(service.session?.token, 'existing-token');
  });
}

Map<String, dynamic> _serverTask({
  required String id,
  required int notifyTime,
  required String ownerName,
}) {
  return <String, dynamic>{
    'id': id,
    'ownerId': 2,
    'ownerName': ownerName,
    'status': '已撤岗',
    'gate': '568A',
    'taskType': '溢出行李安检',
    'notifyTime': notifyTime,
    'arriveTime': notifyTime + 3 * 60000,
    'startCheckTime': notifyTime + 5 * 60000,
    'endCheckTime': notifyTime + 30 * 60000,
    'leaveTime': notifyTime + 32 * 60000,
    'fields': <String, dynamic>{
      'airline': '中国南方航空',
      'flightDate': '2026.12.27',
      'flightNo': 'cz3561',
      'aircraftNo': 'b32ge',
      'gate': '568A',
      'baggageCount': 3,
      'staffCount': 2,
      'securityStaff': <String>['张三', '李四'],
      'groundStaff': '',
      'carrierRep': '王五',
      'remark': '',
    },
    'boxNote': '',
    'checkResult': '未检查出锂电池设备（含锂电池设备）',
    'batteryItems': <dynamic>[],
    'manualFields': <String>[],
    'recognitionStatus': 'recognized',
    'sentToGroup': true,
    'submitted': true,
    'createdAt': notifyTime,
    'updatedAt': notifyTime + 32 * 60000,
  };
}
