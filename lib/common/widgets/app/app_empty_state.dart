
import 'package:flutter/material.dart';

import '../../../utils/theme/tokens/app_insets.dart';
import 'app_button.dart';

class AppEmptyState extends StatelessWidget {
  const AppEmptyState({
    super.key,
    required this.title,
    this.message,
    this.icon = Icons.inbox_outlined,
    this.actionLabel,
    this.onAction,
  }) : assert((actionLabel == null) == (onAction == null));

  final String title;
  final String? message;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final insets = AppInsets.of(context);
    final description = message;
    final action = actionLabel;
    return Center(
      child: Padding(
        padding: EdgeInsets.all(insets.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: insets.xxl, color: theme.colorScheme.onSurfaceVariant),
            SizedBox(height: insets.md),
            Semantics(
              header: true,
              child: Text(
                title,
                style: theme.textTheme.headlineMedium,
                textAlign: TextAlign.center,
              ),
            ),
            if (description != null) ...[
              SizedBox(height: insets.sm),
              Text(
                description,
                style: theme.textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
            ],
            if (action != null) ...[
              SizedBox(height: insets.lg),
              AppButton(label: action, onPressed: onAction),
            ],
          ],
        ),
      ),
    );
  }
}
