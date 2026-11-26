import 'package:material_ui/material_ui.dart';

import '../../core/errors/api_exception.dart';
import '../../core/text/app_text.dart';
import '../../core/theme/app_colors.dart';
import 'buttons.dart';
import 'error_text.dart';

/// "Nothing here yet": an icon, a sentence and, when useful, the button
/// that fixes it.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
    this.secondaryLabel,
    this.onSecondary,
  });

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return _StateLayout(
      icon: icon,
      iconColor: palette.onSoft,
      iconBackground: palette.soft,
      title: title,
      message: message,
      children: [
        if (actionLabel != null)
          PrimaryButton(label: actionLabel!, onPressed: onAction),
        if (secondaryLabel != null) ...[
          const SizedBox(height: 8),
          TextButton(onPressed: onSecondary, child: Text(secondaryLabel!)),
        ],
      ],
    );
  }
}

/// A failed load, explained in plain words, with Retry.
///
/// The icon and wording depend on what went wrong: no connection, a
/// timeout, a missing record or a server problem.
class ErrorState extends StatelessWidget {
  const ErrorState({
    super.key,
    required this.error,
    required this.onRetry,
    this.retrying = false,
    this.secondaryLabel,
    this.onSecondary,
  });

  final ApiException error;

  /// Null hides the Retry button (for example for a missing record).
  final VoidCallback? onRetry;
  final bool retrying;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  static IconData iconFor(ApiErrorKind kind) => switch (kind) {
    ApiErrorKind.noConnection => Icons.wifi_off_rounded,
    ApiErrorKind.timeout => Icons.hourglass_bottom_rounded,
    ApiErrorKind.notFound => Icons.search_off_rounded,
    ApiErrorKind.forbidden => Icons.lock_outline_rounded,
    ApiErrorKind.server => Icons.cloud_off_rounded,
    _ => Icons.error_outline_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final connectivity = error.isConnectivity;
    return _StateLayout(
      icon: iconFor(error.kind),
      iconColor: connectivity ? palette.warning : palette.danger,
      iconBackground: connectivity ? palette.warningSoft : palette.dangerSoft,
      title: context.errorTitle(error),
      message: context.errorMessage(error),
      children: [
        if (onRetry != null)
          PrimaryButton(
            label: context.tr('Retry'),
            icon: Icons.refresh_rounded,
            busy: retrying,
            onPressed: onRetry,
          ),
        if (secondaryLabel != null) ...[
          const SizedBox(height: 8),
          TextButton(onPressed: onSecondary, child: Text(secondaryLabel!)),
        ],
      ],
    );
  }
}

class _StateLayout extends StatelessWidget {
  const _StateLayout({
    required this.icon,
    required this.iconColor,
    required this.iconBackground,
    required this.title,
    required this.message,
    required this.children,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBackground;
  final String title;
  final String? message;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final palette = context.palette;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: iconBackground,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 34, color: iconColor),
            ),
            const SizedBox(height: 16),
            Text(title, style: theme.titleLarge, textAlign: TextAlign.center),
            if (message != null) ...[
              const SizedBox(height: 8),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: theme.bodyMedium?.copyWith(color: palette.textSecondary),
              ),
            ],
            if (children.isNotEmpty) const SizedBox(height: 20),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// Fills the screen with [child] and still lets the user pull down to
/// refresh, which a plain centred widget would not allow.
class ScrollableFill extends StatelessWidget {
  const ScrollableFill({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Center(child: child),
        ),
      ),
    );
  }
}
