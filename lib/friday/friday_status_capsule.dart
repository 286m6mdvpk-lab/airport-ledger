import 'package:material_ui/material_ui.dart';

import '../theme/app_themes.dart';
import 'friday_assistant_controller.dart';
import 'friday_assistant_panel.dart';
import 'friday_models.dart';
import 'friday_scope.dart';

class FridayStatusCapsule extends StatelessWidget {
  const FridayStatusCapsule({super.key});

  @override
  Widget build(BuildContext context) {
    final FridayAssistantController? controller = FridayScope.maybeOf(context);
    if (controller == null) {
      return const SizedBox.shrink();
    }
    final AppThemeSpec spec = AppThemeScope.of(context);
    return Semantics(
      button: true,
      label: controller.stateLabel,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: const Key('friday-status-capsule'),
          borderRadius: BorderRadius.circular(999),
          onTap: () {
            showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              useSafeArea: true,
              backgroundColor: Colors.transparent,
              builder: (BuildContext context) {
                return FractionallySizedBox(
                  heightFactor: 0.9,
                  child: FridayAssistantPanel(controller: controller),
                );
              },
            );
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
            decoration: BoxDecoration(
              color: spec.surface.withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color:
                    controller.state == FridayAssistantState.monitoring ||
                        controller.state == FridayAssistantState.speaking
                    ? spec.primary
                    : spec.border,
                width:
                    controller.state == FridayAssistantState.monitoring ||
                        controller.state == FridayAssistantState.speaking
                    ? 1.5
                    : spec.borderWidth,
              ),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.12),
                  blurRadius: 12,
                  offset: Offset(0, spec.shadowOffset),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                _StatusDot(color: _stateColor(spec, controller.state)),
                const SizedBox(width: 7),
                Icon(
                  controller.state == FridayAssistantState.speaking
                      ? Icons.graphic_eq_rounded
                      : Icons.mic_none_rounded,
                  size: 16,
                  color: spec.primary,
                ),
                const SizedBox(width: 5),
                Text(
                  controller.stateLabel,
                  style: TextStyle(
                    color: spec.text,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static Color _stateColor(
    AppThemeSpec spec,
    FridayAssistantState state,
  ) {
    return switch (state) {
      FridayAssistantState.monitoring => spec.success,
      FridayAssistantState.recognizing => spec.warning,
      FridayAssistantState.conversing => spec.primary,
      FridayAssistantState.speaking => spec.accent,
      FridayAssistantState.standby => spec.muted,
    };
  }
}

class _StatusDot extends StatelessWidget {
  const _StatusDot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 7,
      height: 7,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: <BoxShadow>[
          BoxShadow(color: color.withValues(alpha: 0.45), blurRadius: 6),
        ],
      ),
    );
  }
}
