
import 'package:flutter/material.dart';

import '../../../utils/theme/tokens/app_insets.dart';

enum AppButtonVariant { primary, secondary, text }

class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final onTap = loading ? null : onPressed;
    final text = Text(label, textAlign: TextAlign.center);
    final insets = AppInsets.of(context);
    final child = loading
        ? Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox.square(
                dimension: insets.lg,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  semanticsLabel: 'Đang xử lý',
                ),
              ),
              SizedBox(width: insets.sm),
              Flexible(child: text),
            ],
          )
        : text;

    return switch (variant) {
      AppButtonVariant.primary =>
        ElevatedButton(onPressed: onTap, child: child),
      AppButtonVariant.secondary =>
        OutlinedButton(onPressed: onTap, child: child),
      AppButtonVariant.text => TextButton(onPressed: onTap, child: child),
    };
  }
}
