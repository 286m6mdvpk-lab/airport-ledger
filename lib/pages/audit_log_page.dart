import 'package:material_ui/material_ui.dart';

import '../models/task.dart';
import '../view_models/task_view_model.dart';

class AuditLogPage extends StatelessWidget {
  const AuditLogPage({super.key, required this.viewModel});

  final TaskViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('修改记录')),
      body: ListenableBuilder(
        listenable: viewModel,
        builder: (BuildContext context, Widget? child) {
          final List<AuditLog> logs = viewModel.taskAuditLogs;
          if (logs.isEmpty) {
            return const Center(child: Text('暂无手动修改记录'));
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
            itemCount: logs.length,
            separatorBuilder: (BuildContext context, int index) => const SizedBox(height: 7),
            itemBuilder: (BuildContext context, int index) {
              final AuditLog log = logs[index];
              final DateTime time = DateTime.fromMillisecondsSinceEpoch(
                log.changedAt,
              );
              return Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(11),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              log.fieldName,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          Text(
                            '${time.month}-${time.day} '
                            '${time.hour.toString().padLeft(2, '0')}:'
                            '${time.minute.toString().padLeft(2, '0')}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF607D8B),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Text('原值：${log.oldValue.isEmpty ? '（空）' : log.oldValue}'),
                      Text('新值：${log.newValue.isEmpty ? '（空）' : log.newValue}'),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
