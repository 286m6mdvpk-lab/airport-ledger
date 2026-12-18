import 'package:material_ui/material_ui.dart';

class TimelineEntry {
  const TimelineEntry({
    required this.label,
    required this.time,
    required this.completed,
    this.active = false,
  });

  final String label;
  final String time;
  final bool completed;
  final bool active;
}

class TimelineBar extends StatelessWidget {
  const TimelineBar({
    super.key,
    required this.entries,
  });

  final List<TimelineEntry> entries;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool compact = constraints.maxWidth < 500;
        return SizedBox(
          height: compact ? 92 : 104,
          child: Stack(
            children: <Widget>[
              Positioned(
                left: 28,
                right: 28,
                top: 19,
                child: Row(
                  children: List<Widget>.generate(
                    entries.length - 1,
                    (int index) => Expanded(
                      child: Container(
                        height: 3,
                        color: entries[index + 1].completed || entries[index + 1].active
                            ? theme.colorScheme.primary
                            : theme.colorScheme.outlineVariant,
                      ),
                    ),
                  ),
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: entries
                    .map((TimelineEntry entry) {
                      final Color background = entry.completed
                          ? theme.colorScheme.primary
                          : entry.active
                          ? theme.colorScheme.primaryContainer
                          : theme.colorScheme.surfaceContainerHighest;
                      final Color foreground = entry.completed
                          ? theme.colorScheme.onPrimary
                          : entry.active
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurfaceVariant;
                      return Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 220),
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: background,
                                shape: BoxShape.circle,
                                border: entry.active
                                    ? Border.all(
                                        color: theme.colorScheme.primary,
                                        width: 2,
                                      )
                                    : null,
                              ),
                              child: Icon(
                                entry.completed
                                    ? Icons.check_rounded
                                    : entry.active
                                    ? Icons.radio_button_checked_rounded
                                    : Icons.circle_outlined,
                                color: foreground,
                                size: 20,
                              ),
                            ),
                            const SizedBox(height: 7),
                            Text(
                              entry.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: entry.completed || entry.active
                                    ? theme.colorScheme.onSurface
                                    : theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              entry.time,
                              maxLines: 1,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: entry.completed || entry.active
                                    ? theme.colorScheme.primary
                                    : theme.colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w700,
                                fontFeatures: const <FontFeature>[
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    })
                    .toList(growable: false),
              ),
            ],
          ),
        );
      },
    );
  }
}
