import 'package:flutter/material.dart';
import 'package:live2share/core/models/application.dart';

class ApplicationStatusChip extends StatelessWidget {
  const ApplicationStatusChip({super.key, required this.status});

  final ApplicationStatus status;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = switch (status) {
      ApplicationStatus.pending => (Colors.orange[100]!, Colors.orange[900]!),
      ApplicationStatus.approved => (Colors.green[100]!, Colors.green[900]!),
      ApplicationStatus.rejected => (Colors.red[100]!, Colors.red[900]!),
      ApplicationStatus.cancelled => (Colors.grey[300]!, Colors.grey[800]!),
    };
    return Chip(
      label: Text(status.displayName, style: TextStyle(color: foreground)),
      backgroundColor: background,
      visualDensity: VisualDensity.compact,
      side: BorderSide.none,
    );
  }
}
