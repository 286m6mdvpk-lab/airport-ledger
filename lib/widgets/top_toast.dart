import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../theme/app_themes.dart';

class TopToast {
  const TopToast._();

  static OverlayEntry? _current;
  static Timer? _timer;

  static void show(
    BuildContext context,
    String message, {
    bool error = false,
  }) {
    _timer?.cancel();
    _current?.remove();
    final OverlayState overlay = Overlay.of(context, rootOverlay: true);
    final OverlayEntry entry = OverlayEntry(
      builder: (BuildContext context) {
        final AppThemeSpec spec = AppThemeScope.of(context);
        final Color background = error ? spec.danger : spec.surfaceAlt;
        final Color foreground = error ? Colors.white : spec.text;
        return Positioned(
          left: 12,
          right: 12,
          top: MediaQuery.paddingOf(context).top + 8,
          child: SafeArea(
            bottom: false,
            child: Material(
              color: Colors.transparent,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: background,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: error ? spec.danger : spec.primary,
                    width: 1.5,
                  ),
                  boxShadow: const <BoxShadow>[
                    BoxShadow(
                      color: Color(0x33000000),
                      blurRadius: 14,
                      offset: Offset(0, 5),
                    ),
                  ],
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  child: Text(
                    message,
                    key: const Key('top-toast-message'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: foreground,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
    _current = entry;
    overlay.insert(entry);
    _timer = Timer(const Duration(seconds: 3), () {
      if (_current == entry) {
        entry.remove();
        _current = null;
      }
    });
  }
}
