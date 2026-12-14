import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Calm loading state with a plain-language message and a polite
/// screen-reader announcement. Use it instead of a bare spinner whenever the
/// user is waiting on a computed result (for example matching).
class ActionProgress extends StatelessWidget {
  const ActionProgress({super.key, required this.message, this.detail});

  final String message;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Semantics(
        liveRegion: true,
        label: message,
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              ),
              const SizedBox(height: 16),
              Text(message,
                  style: theme.textTheme.titleMedium,
                  textAlign: TextAlign.center),
              if (detail != null) ...[
                const SizedBox(height: 6),
                Text(detail!,
                    style: theme.textTheme.bodySmall,
                    textAlign: TextAlign.center),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Inline result of an action: neutral card with a subtle accent icon.
class ActionResultBanner extends StatelessWidget {
  const ActionResultBanner({
    super.key,
    required this.message,
    this.isError = false,
    this.onRetry,
  });

  final String message;
  final bool isError;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final accent = isError ? AppTheme.errorColor : AppTheme.successColor;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: accent.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: accent.withValues(alpha: 0.25)),
        ),
        child: Row(
          children: [
            Icon(isError ? Icons.error_outline : Icons.check_circle_outline,
                color: accent, size: 20),
            const SizedBox(width: 10),
            Expanded(child: Text(message)),
            if (onRetry != null)
              TextButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}
