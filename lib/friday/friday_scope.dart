import 'package:material_ui/material_ui.dart';

import 'friday_assistant_controller.dart';

class FridayScope extends InheritedNotifier<FridayAssistantController> {
  const FridayScope({
    super.key,
    required FridayAssistantController controller,
    required super.child,
  }) : super(notifier: controller);

  static FridayAssistantController? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<FridayScope>()?.notifier;
  }

  static FridayAssistantController of(BuildContext context) {
    final FridayAssistantController? controller = maybeOf(context);
    if (controller == null) {
      throw FlutterError('FridayScope is not available in this subtree.');
    }
    return controller;
  }
}
