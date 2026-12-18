import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/task.dart';
import '../theme/minecraft_theme.dart';

class FieldEditSheet extends StatefulWidget {
  const FieldEditSheet({
    super.key,
    required this.initial,
  });

  final TaskFields initial;

  static Future<TaskFields?> show(
    BuildContext context, {
    required TaskFields initial,
  }) {
    return showModalBottomSheet<TaskFields>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      backgroundColor: Colors.transparent,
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

  late final TextEditingController _airline;
  late final TextEditingController _flightDate;
  late final TextEditingController _flightNo;
  late final TextEditingController _aircraftNo;
  late final TextEditingController _gate;
  late final TextEditingController _baggageCount;
  late final TextEditingController _staffCount;
  late final TextEditingController _securityStaff;
  late final TextEditingController _groundStaff;
  late final TextEditingController _carrierRep;
  late final TextEditingController _remark;
  late final TextEditingController _taskType;
  late final TextEditingController _checkResult;

  @override
  void initState() {
    super.initState();
    final TaskFields value = widget.initial;
    _airline = TextEditingController(text: value.airline);
    _flightDate = TextEditingController(text: value.flightDate);
    _flightNo = TextEditingController(text: value.flightNo);
    _aircraftNo = TextEditingController(text: value.aircraftNo);
    _gate = TextEditingController(text: value.gate);
    _baggageCount = TextEditingController(
      text: value.baggageCount.toString(),
    );
    _staffCount = TextEditingController(text: value.staffCount.toString());
    _securityStaff = TextEditingController(
      text: value.securityStaff.join('、'),
    );
    _groundStaff = TextEditingController(text: value.groundStaff);
    _carrierRep = TextEditingController(text: value.carrierRep);
    _remark = TextEditingController(text: value.remark);
    _taskType = TextEditingController(text: value.taskType);
    _checkResult = TextEditingController(text: value.checkResult);
  }

  @override
  void dispose() {
    _airline.dispose();
    _flightDate.dispose();
    _flightNo.dispose();
    _aircraftNo.dispose();
    _gate.dispose();
    _baggageCount.dispose();
    _staffCount.dispose();
    _securityStaff.dispose();
    _groundStaff.dispose();
    _carrierRep.dispose();
    _remark.dispose();
    _taskType.dispose();
    _checkResult.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PixelPanel(
      padding: EdgeInsets.zero,
      child: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 10),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text('修正签单信息', style: pixelText(size: 19)),
                      const SizedBox(height: 3),
                      Text(
                        '识别结果进入表单，人工确认后写入正式台账',
                        style: pixelText(
                          size: 10,
                          color: MinecraftColors.textSoft,
                          weight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: '关闭',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
          Container(height: 3, color: MinecraftColors.border),
          Expanded(
            child: Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 22),
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                children: <Widget>[
                  _field(
                    controller: _gate,
                    label: '登机口',
                    icon: Icons.door_sliding_outlined,
                    requiredField: true,
                  ),
                  _field(
                    controller: _securityStaff,
                    label: '检查人（多人用顿号或逗号分隔）',
                    icon: Icons.badge_outlined,
                    requiredField: true,
                  ),
                  _field(
                    controller: _flightNo,
                    label: '航班号',
                    icon: Icons.flight_takeoff_rounded,
                    requiredField: true,
                    textCapitalization: TextCapitalization.characters,
                  ),
                  _field(
                    controller: _flightDate,
                    label: '航班日期',
                    icon: Icons.calendar_today_outlined,
                    hint: 'YYYY.MM.DD',
                  ),
                  _field(
                    controller: _aircraftNo,
                    label: '机号',
                    icon: Icons.airplanemode_active_rounded,
                    requiredField: true,
                    hint: 'B-开头，缺横杠保存时自动补齐',
                    textCapitalization: TextCapitalization.characters,
                  ),
                  _field(
                    controller: _airline,
                    label: '航空公司',
                    icon: Icons.business_outlined,
                  ),
                  _field(
                    controller: _carrierRep,
                    label: '承运方',
                    icon: Icons.local_shipping_outlined,
                    requiredField: true,
                  ),
                  LayoutBuilder(
                    builder:
                        (
                          BuildContext context,
                          BoxConstraints constraints,
                        ) {
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Expanded(
                                child: _field(
                                  controller: _baggageCount,
                                  label: '开箱件数',
                                  icon: Icons.luggage_outlined,
                                  keyboardType: TextInputType.number,
                                  inputFormatters: <TextInputFormatter>[
                                    FilteringTextInputFormatter.digitsOnly,
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _field(
                                  controller: _staffCount,
                                  label: '保障人数',
                                  icon: Icons.groups_outlined,
                                  keyboardType: TextInputType.number,
                                  inputFormatters: <TextInputFormatter>[
                                    FilteringTextInputFormatter.digitsOnly,
                                  ],
                                ),
                              ),
                            ],
                          );
                        },
                  ),
                  _field(
                    controller: _groundStaff,
                    label: '服务方工作人员（地服代理，选填）',
                    icon: Icons.engineering_outlined,
                  ),
                  _field(
                    controller: _taskType,
                    label: '任务类型',
                    icon: Icons.assignment_outlined,
                    requiredField: true,
                  ),
                  _field(
                    controller: _checkResult,
                    label: '检查结果',
                    icon: Icons.fact_check_outlined,
                    requiredField: true,
                    maxLines: 2,
                  ),
                  _field(
                    controller: _remark,
                    label: '备注',
                    icon: Icons.notes_rounded,
                    maxLines: 3,
                  ),
                ],
              ),
            ),
          ),
          SafeArea(
            top: false,
            minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: MinecraftButton(
              title: '保存到当前任务',
              icon: Icons.check_rounded,
              height: 62,
              color: MinecraftColors.grass,
              onPressed: _submit,
            ),
          ),
        ],
      ),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    String? hint,
    bool requiredField = false,
    int maxLines = 1,
    TextInputType? keyboardType,
    TextCapitalization textCapitalization = TextCapitalization.none,
    List<TextInputFormatter>? inputFormatters,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        maxLines: maxLines,
        keyboardType: keyboardType,
        textCapitalization: textCapitalization,
        inputFormatters: inputFormatters,
        style: pixelText(size: 13, weight: FontWeight.w600),
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          prefixIcon: Icon(icon),
          filled: true,
          fillColor: MinecraftColors.white,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 14,
          ),
          enabledBorder: const OutlineInputBorder(
            borderRadius: BorderRadius.zero,
            borderSide: BorderSide(
              color: MinecraftColors.border,
              width: 2.5,
            ),
          ),
          focusedBorder: const OutlineInputBorder(
            borderRadius: BorderRadius.zero,
            borderSide: BorderSide(
              color: MinecraftColors.cyan,
              width: 3,
            ),
          ),
          errorBorder: const OutlineInputBorder(
            borderRadius: BorderRadius.zero,
            borderSide: BorderSide(
              color: MinecraftColors.danger,
              width: 2.5,
            ),
          ),
          focusedErrorBorder: const OutlineInputBorder(
            borderRadius: BorderRadius.zero,
            borderSide: BorderSide(
              color: MinecraftColors.danger,
              width: 3,
            ),
          ),
        ),
        validator: requiredField
            ? (String? value) {
                if (value == null || value.trim().isEmpty) {
                  return '请填写$label';
                }
                return null;
              }
            : null,
      ),
    );
  }

  void _submit() {
    if (_formKey.currentState?.validate() != true) {
      return;
    }
    final TaskFields value = TaskFields(
      airline: _airline.text.trim(),
      flightDate: normalizeFlightDate(_flightDate.text),
      flightNo: _flightNo.text.trim().toUpperCase(),
      aircraftNo: normalizeAircraftNo(_aircraftNo.text),
      gate: _gate.text.trim(),
      baggageCount: int.tryParse(_baggageCount.text.trim()) ?? 0,
      staffCount: int.tryParse(_staffCount.text.trim()) ?? 0,
      securityStaff: splitStaffNames(_securityStaff.text),
      groundStaff: _groundStaff.text.trim(),
      carrierRep: _carrierRep.text.trim(),
      remark: _remark.text.trim(),
      taskType: _taskType.text.trim(),
      checkResult: _checkResult.text.trim(),
    );
    Navigator.of(context).pop(value);
  }
}
