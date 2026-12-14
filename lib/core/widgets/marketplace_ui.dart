import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

class MarketWidth extends StatelessWidget {
  const MarketWidth({super.key, required this.child, this.maxWidth = 1120});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: child,
        ),
      );
}

class MarketHeading extends StatelessWidget {
  const MarketHeading(
      {super.key, required this.title, this.detail, this.kicker});

  final String title;
  final String? detail;
  final String? kicker;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (kicker != null) ...[
          Text(kicker!,
              style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.primary, letterSpacing: 1.4)),
          const SizedBox(height: 8),
        ],
        Semantics(
            header: true,
            child: Text(title, style: theme.textTheme.headlineSmall)),
        if (detail != null) ...[
          const SizedBox(height: 6),
          Text(detail!, style: theme.textTheme.bodyMedium),
        ],
      ],
    );
  }
}

class MarketState extends StatelessWidget {
  const MarketState(
      {super.key,
      required this.icon,
      required this.title,
      required this.detail,
      this.actionLabel,
      this.onAction});

  final IconData icon;
  final String title;
  final String detail;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            backgroundColor: theme.colorScheme.primaryContainer,
            foregroundColor: theme.colorScheme.onPrimaryContainer,
            radius: 25,
            child: Icon(icon),
          ),
          const SizedBox(height: 12),
          Semantics(
              header: true,
              child: Text(title,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge)),
          const SizedBox(height: 6),
          Text(detail,
              textAlign: TextAlign.center, style: theme.textTheme.bodyMedium),
          if (onAction != null && actionLabel != null) ...[
            const SizedBox(height: 12),
            OutlinedButton(onPressed: onAction, child: Text(actionLabel!)),
          ],
        ],
      ),
    );
  }
}

class MarketPhoto extends StatelessWidget {
  const MarketPhoto({super.key, this.url, this.icon = Icons.apartment_rounded});
  final String? url;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final placeholder = ColoredBox(
      color: scheme.primaryContainer,
      child: Center(child: Icon(icon, size: 36, color: scheme.primary)),
    );
    return ExcludeSemantics(
      child: url == null || url!.isEmpty
          ? placeholder
          : CachedNetworkImage(
              imageUrl: url!,
              fit: BoxFit.cover,
              placeholder: (context, url) => placeholder,
              errorWidget: (context, url, error) => placeholder,
            ),
    );
  }
}

class MarketSkeleton extends StatelessWidget {
  const MarketSkeleton({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Loading',
        child: ExcludeSemantics(
          child: Column(
            children: [
              for (final height in [128.0, 20.0, 20.0])
                Container(
                  height: height,
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
            ],
          ),
        ),
      );
}
