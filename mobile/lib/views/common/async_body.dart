import 'package:material_ui/material_ui.dart';

import '../../core/errors/api_exception.dart';
import '../../core/text/app_text.dart';
import '../../core/theme/app_colors.dart';
import 'error_text.dart';
import 'skeleton.dart';
import 'state_views.dart';

/// Chooses what a data screen shows, so every screen handles the same four
/// situations the same way:
///
///  * loading for the first time  -> skeleton
///  * first load failed           -> full error state with Retry
///  * loaded but nothing to show  -> [empty]
///  * loaded                      -> [builder], with pull to refresh
///
/// When a later refresh fails the data stays on screen and a strip on top
/// says it could not be refreshed.
class AsyncBody extends StatelessWidget {
  const AsyncBody({
    super.key,
    required this.loading,
    required this.loaded,
    required this.error,
    required this.onRetry,
    required this.builder,
    this.isEmpty = false,
    this.empty,
    this.skeleton,
  });

  /// Reads the three flags from any controller built on BaseController.
  final bool loading;
  final bool loaded;
  final ApiException? error;

  /// Reloads the data; used by Retry and by pull to refresh.
  final Future<void> Function() onRetry;

  /// Builds the content. It must return a scrollable (a ListView), so
  /// that pulling down works.
  final WidgetBuilder builder;
  final bool isEmpty;
  final Widget? empty;
  final Widget? skeleton;

  @override
  Widget build(BuildContext context) {
    if (!loaded) {
      if (error != null && !loading) {
        return ScrollableFill(
          child: ErrorState(error: error!, onRetry: onRetry),
        );
      }
      return skeleton ?? const SkeletonList();
    }
    final content = isEmpty && empty != null
        ? ScrollableFill(child: empty!)
        : builder(context);
    return Column(
      children: [
        if (error != null) RefreshFailedStrip(error: error!, onRetry: onRetry),
        Expanded(
          child: RefreshIndicator(onRefresh: onRetry, child: content),
        ),
      ],
    );
  }
}

/// Shown above data that could not be refreshed: the screen keeps what it
/// had and says so.
class RefreshFailedStrip extends StatelessWidget {
  const RefreshFailedStrip({
    super.key,
    required this.error,
    required this.onRetry,
  });

  final ApiException error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final text = error.isConnectivity
        ? context.tr('Could not refresh. Showing the last loaded information.')
        : context.errorMessage(error);
    return Material(
      color: palette.warningSoft,
      child: Padding(
        padding: const EdgeInsets.only(left: 16, right: 4),
        child: Row(
          children: [
            Icon(Icons.sync_problem_rounded, size: 18, color: palette.warning),
            const SizedBox(width: 8),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  text,
                  style: TextStyle(
                    color: palette.warning,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(foregroundColor: palette.warning),
              child: Text(context.tr('Retry')),
            ),
          ],
        ),
      ),
    );
  }
}
