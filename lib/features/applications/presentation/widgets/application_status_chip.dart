import 'package:flutter/material.dart';
import 'package:live2share/core/models/application.dart';
import 'package:live2share/core/theme/app_theme.dart';

class ApplicationStatusChip extends StatelessWidget {
  const ApplicationStatusChip({super.key, required this.status});

  final ApplicationStatus status;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = scheme.brightness == Brightness.dark;
    final (foreground, tint) = switch (status) {
      ApplicationStatus.pending => (
          isDark ? const Color(0xFFF2C281) : const Color(0xFF754B14),
          AppTheme.warningColor
        ),
      ApplicationStatus.approved => (
          isDark ? const Color(0xFF9DDBB9) : const Color(0xFF236447),
          AppTheme.successColor
        ),
      ApplicationStatus.rejected => (scheme.onErrorContainer, scheme.error),
      ApplicationStatus.cancelled => (
          scheme.onSurfaceVariant,
          scheme.onSurfaceVariant
        ),
    };
    return Chip(
      label: Text(status.displayName, style: TextStyle(color: foreground)),
      backgroundColor: status == ApplicationStatus.rejected
          ? scheme.errorContainer
          : Color.alphaBlend(tint.withValues(alpha: 0.14), scheme.surface),
      visualDensity: VisualDensity.compact,
      side: BorderSide.none,
    );
  }
}
