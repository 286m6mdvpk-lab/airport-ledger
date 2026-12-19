import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/task.dart';

class FieldEditSheet extends StatefulWidget {
  const FieldEditSheet({super.key, required this.initial});

  final TaskFields initial;

  static Future<TaskFields?> show(
    BuildContext context, {
    required TaskFields initial,
  }) {
    return showModalBottomSheet<TaskFields>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (BuildContext context) {
        return FractionallySizedBox(
          heightFactor: 0.94,
          child: FieldEditSheet(initial: initial),
        );
      },
    );
  }

  @override
  State<FieldEditSheet> createState() => _FieldEditSheetState();
}

class _FieldEditSheetState extends State<FieldEditSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final Map<String, TextEditingController> _controllers;
  late ServiceStaffMode _serviceMode;

  @override
  void initState() {
    super.initState();
    final TaskFields value = widget.initial;
    _controllers = <String, TextEditingController>{
      'airline': TextEditingController(text: value.airline),
      'flightDate': TextEditingController(text: value.flightDate),
      'flightNo': TextEditingController(text: value.flightNo),
      'aircraftNo': TextEditingController(text: value.aircraftNo),
      'gate': TextEditingController(text: value.gate),
      'baggageCount': TextEditingController(
        text: value.baggageCount?.toString() ?? '',
      ),
      'staffCount': TextEditingController(
        text: value.staffCount?.toString() ?? '',
      ),
      'securityStaff': TextEditingController(
        text: value.securityStaff.join('、'),
      ),
      'groundStaff': TextEditingController(text: value.groundStaff),
      'carrierRep': TextEditingController(text: value.carrierRep),
      'remark': TextEditingController(text: value.remark),
      'taskType': TextEditingController(text: value.taskType),
      'checkResult': TextEditingController(text: value.checkResult),
    };
    _serviceMode = value.serviceStaffMode;
  }

  @override
  void dispose() {
    for (final TextEditingController controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('编辑签单信息'),
        actions: <Widget>[
          IconButton(
            tooltip: '一键清空',
            onPressed: _clear,
            icon: const Icon(Icons.clear_all),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
          children: <Widget>[
            TextFormField(
              controller: _controllers['airline'],
              decoration: const InputDecoration(
                labelText: '航空公司',
                border: OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() {
                _serviceMode = ServiceStaffMode.automatic;
              }),
            ),
            const SizedBox(height: 10),
            _row('flightDate', 'flightNo', '航班日期', '航班号'),
            const SizedBox(height: 10),
            _row('aircraftNo', 'gate', '机号', '登机口'),
            const SizedBox(height: 10),
            _row(
              'baggageCount',
              'staffCount',
              '开箱件数（可留空）',
              '保障人数（可留空）',
              digits: true,
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _controllers['securityStaff'],
              decoration: const InputDecoration(
                labelText: '检查人（多人用顿号）',
                helperText: '只对应“服务方工作人员签字（安检）”',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _controllers['groundStaff'],
              decoration: const InputDecoration(
                labelText: '服务方（地服代理）',
                helperText: '只对应“仅限地服公司代理航班”签字栏',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _controllers['carrierRep'],
              decoration: const InputDecoration(
                labelText: '承运方代表',
                helperText: '只对应“承运方代表签字”栏',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<ServiceStaffMode>(
              initialValue: _serviceMode,
              decoration: const InputDecoration(
                labelText: '台账是否输出“服务方”行',
                border: OutlineInputBorder(),
              ),
              items: const <DropdownMenuItem<ServiceStaffMode>>[
                DropdownMenuItem(
                  value: ServiceStaffMode.automatic,
                  child: Text('自动：深航/南航隐藏，其他按值输出'),
                ),
                DropdownMenuItem(
                  value: ServiceStaffMode.include,
                  child: Text('始终输出'),
                ),
                DropdownMenuItem(
                  value: ServiceStaffMode.exclude,
                  child: Text('始终隐藏'),
                ),
              ],
              onChanged: (ServiceStaffMode? value) {
                if (value != null) {
                  setState(() => _serviceMode = value);
                }
              },
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _controllers['taskType'],
              decoration: const InputDecoration(
                labelText: '任务类型',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _controllers['checkResult'],
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: '检查结果',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _controllers['remark'],
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: '备注',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: FilledButton.icon(
          onPressed: _submit,
          icon: const Icon(Icons.save),
          label: const Text('保存并记录修改日志'),
        ),
      ),
    );
  }

  Widget _row(
    String leftKey,
    String rightKey,
    String leftLabel,
    String rightLabel, {
    bool digits = false,
  }) {
    return Row(
      children: <Widget>[
        Expanded(
          child: TextFormField(
            controller: _controllers[leftKey],
            keyboardType: digits ? TextInputType.number : TextInputType.text,
            inputFormatters: digits
                ? <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly]
                : null,
            decoration: InputDecoration(
              labelText: leftLabel,
              border: const OutlineInputBorder(),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: TextFormField(
            controller: _controllers[rightKey],
            keyboardType: digits ? TextInputType.number : TextInputType.text,
            inputFormatters: digits
                ? <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly]
                : null,
            decoration: InputDecoration(
              labelText: rightLabel,
              border: const OutlineInputBorder(),
            ),
          ),
        ),
      ],
    );
  }

  void _clear() {
    for (final TextEditingController controller in _controllers.values) {
      controller.clear();
    }
    _controllers['taskType']!.text = TaskFields.defaultTaskType;
    _controllers['checkResult']!.text = TaskFields.defaultCheckResult;
    setState(() => _serviceMode = ServiceStaffMode.automatic);
  }

  void _submit() {
    if (_formKey.currentState?.validate() != true) {
      return;
    }
    final TaskFields value = TaskFields(
      airline: _controllers['airline']!.text.trim(),
      flightDate: normalizeFlightDate(_controllers['flightDate']!.text),
      flightNo: _controllers['flightNo']!.text.trim().toUpperCase(),
      aircraftNo: normalizeAircraftNo(_controllers['aircraftNo']!.text),
      gate: _controllers['gate']!.text.trim(),
      baggageCount: int.tryParse(_controllers['baggageCount']!.text.trim()),
      staffCount: int.tryParse(_controllers['staffCount']!.text.trim()),
      securityStaff: splitStaffNames(_controllers['securityStaff']!.text),
      groundStaff: _controllers['groundStaff']!.text.trim(),
      carrierRep: _controllers['carrierRep']!.text.trim(),
      remark: _controllers['remark']!.text.trim(),
      taskType: _controllers['taskType']!.text.trim(),
      checkResult: _controllers['checkResult']!.text.trim(),
      boxNote: widget.initial.boxNote,
      batteryItems: widget.initial.batteryItems,
      batteryDisposition: widget.initial.batteryDisposition,
      serviceStaffMode: _serviceMode,
    );
    Navigator.of(context).pop(value);
  }
}
