import 'package:material_ui/material_ui.dart';

class TimeButton extends StatelessWidget {
  const TimeButton({
    super.key,
    required this.icon,
    required this.title,
    required this.time,
    required this.hint,
    required this.onPressed,
    this.enabled = true,
    this.accentColor,
  });

  final IconData icon;
  final String title;
  final String time;
  final String hint;
  final VoidCallback onPressed;
  final bool enabled;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color accent = accentColor ?? theme.colorScheme.primary;
    final Color cardColor = enabled
        ? Color.alphaBlend(
            accent.withValues(alpha: 0.07),
            theme.colorScheme.surface,
          )
        : theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.55);
    final Color foreground = enabled ? accent : theme.colorScheme.onSurfaceVariant;

    return Semantics(
      button: true,
      enabled: enabled,
      label: '$title，$time，$hint',
      child: Material(
        color: cardColor,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: enabled ? onPressed : null,
          onLongPress: enabled ? onPressed : null,
          child: Container(
            constraints: const BoxConstraints(minHeight: 128),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: enabled ? accent.withValues(alpha: 0.34) : theme.colorScheme.outlineVariant,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: foreground.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(icon, color: foreground, size: 22),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: foreground,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  time,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: foreground,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  hint,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.25,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
