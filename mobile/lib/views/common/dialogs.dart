import 'package:material_ui/material_ui.dart';

import '../../core/errors/api_exception.dart';
import '../../core/text/app_text.dart';
import '../../core/theme/app_colors.dart';
import 'error_text.dart';

/// Asks "are you sure?" before something that cannot be undone easily.
/// Returns true only when the user confirms.
Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String? cancelLabel,
  bool danger = false,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      final palette = dialogContext.palette;
      return AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(cancelLabel ?? dialogContext.tr('Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: danger ? palette.danger : palette.link,
            ),
            child: Text(confirmLabel),
          ),
        ],
      );
    },
  );
  return confirmed ?? false;
}

/// A message the user has to acknowledge.
Future<void> messageDialog(
  BuildContext context, {
  required String title,
  required String message,
  String? buttonLabel,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: Text(buttonLabel ?? dialogContext.tr('OK')),
        ),
      ],
    ),
  );
}

/// A short confirmation at the bottom of the screen ("Saved").
void showSuccessSnack(BuildContext context, String message) =>
    _showSnack(context, message, Icons.check_circle_rounded, isError: false);

/// A short error at the bottom of the screen.
void showErrorSnack(BuildContext context, String message) =>
    _showSnack(context, message, Icons.error_outline_rounded, isError: true);

/// The error snack for a failed request.
void showApiErrorSnack(BuildContext context, ApiException error) =>
    showErrorSnack(context, context.errorMessage(error));

void _showSnack(
  BuildContext context,
  String message,
  IconData icon, {
  required bool isError,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        // Fixed colours: white text must stay readable in both themes.
        backgroundColor: isError ? AppColors.danger : AppColors.deepTeal,
        duration: Duration(seconds: isError ? 5 : 3),
        content: Row(
          children: [
            Icon(icon, color: Colors.white, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
}
