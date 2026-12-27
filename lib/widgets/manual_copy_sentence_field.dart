import 'package:material_ui/material_ui.dart';

/// Read-only text field that can focus and select all when a browser blocks
/// programmatic clipboard access.
class ManualCopySentenceField extends StatefulWidget {
  const ManualCopySentenceField({
    super.key,
    required this.text,
    required this.selectForManualCopy,
  });

  final String text;
  final bool selectForManualCopy;

  @override
  State<ManualCopySentenceField> createState() => _ManualCopySentenceFieldState();
}

class _ManualCopySentenceFieldState extends State<ManualCopySentenceField> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.text);
    _focusNode = FocusNode();
    if (widget.selectForManualCopy) {
      _selectAllSoon();
    }
  }

  @override
  void didUpdateWidget(covariant ManualCopySentenceField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_controller.text != widget.text) {
      _controller.value = TextEditingValue(
        text: widget.text,
        selection: TextSelection(
          baseOffset: widget.selectForManualCopy ? 0 : widget.text.length,
          extentOffset: widget.text.length,
        ),
      );
    }
    if (!oldWidget.selectForManualCopy && widget.selectForManualCopy) {
      _selectAllSoon();
    }
  }

  void _selectAllSoon() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      _focusNode.requestFocus();
      _controller.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _controller.text.length,
      );
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      focusNode: _focusNode,
      readOnly: true,
      maxLines: null,
      style: const TextStyle(height: 1.5, fontWeight: FontWeight.w600),
      decoration: const InputDecoration(
        isDense: true,
        border: InputBorder.none,
        contentPadding: EdgeInsets.zero,
      ),
    );
  }
}
