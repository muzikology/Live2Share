import 'package:flutter/material.dart';
import 'package:live2share/core/theme/app_theme.dart';
import 'package:live2share/core/widgets/marketplace_ui.dart';

class AuthCanvas extends StatelessWidget {
  const AuthCanvas(
      {super.key,
      required this.title,
      required this.detail,
      required this.child});
  final String title;
  final String detail;
  final Widget child;

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: MarketWidth(
              maxWidth: 900,
              child: LayoutBuilder(builder: (context, constraints) {
                final wide = constraints.maxWidth >= 740;
                final theme = Theme.of(context);
                final form = Card(
                  child: Padding(
                    padding: EdgeInsets.all(wide ? 32 : 20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        MarketHeading(title: title, detail: detail),
                        const SizedBox(height: 22),
                        child,
                      ],
                    ),
                  ),
                );
                final brand = Container(
                  width: double.infinity,
                  padding: EdgeInsets.all(wide ? 32 : 20),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryColor,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Live2Share',
                          style: theme.textTheme.titleLarge
                              ?.copyWith(color: AppTheme.tealTint)),
                      const SizedBox(height: 12),
                      Text('Find your space.\nMeet your people.',
                          style: (wide
                                  ? theme.textTheme.displaySmall
                                  : theme.textTheme.headlineSmall)
                              ?.copyWith(color: Colors.white)),
                      if (wide) ...[
                        const SizedBox(height: 16),
                        Text(
                            'Places, rooms and compatible roommates, starting in Johannesburg.',
                            style: theme.textTheme.bodyLarge
                                ?.copyWith(color: AppTheme.tealTint)),
                      ],
                    ],
                  ),
                );
                return wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                            Expanded(child: brand),
                            const SizedBox(width: 20),
                            Expanded(child: form),
                          ])
                    : Column(mainAxisSize: MainAxisSize.min, children: [
                        brand,
                        const SizedBox(height: 12),
                        form,
                      ]);
              }),
            ),
          ),
        ),
      );
}
