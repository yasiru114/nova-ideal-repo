import 'package:material_ui/material_ui.dart';

import '../../core/text/app_text.dart';
import '../../core/theme/app_colors.dart';
import 'app_top_bar.dart';
import 'buttons.dart';
import 'state_views.dart';

/// Shown for a route that does not exist, or when a screen is opened for a
/// record that is no longer there (a removed child, a cancelled request).
class NotFoundScreen extends StatelessWidget {
  const NotFoundScreen({super.key, this.message});

  final String? message;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppTopBar(title: context.tr('Not found')),
      body: SafeArea(
        child: EmptyState(
          icon: Icons.search_off_rounded,
          title: context.tr('We could not find that'),
          message:
              message ??
              context.tr('This page or record does not exist any more.'),
          actionLabel: context.tr('Back to home'),
          onAction: () =>
              Navigator.of(context).popUntil((route) => route.isFirst),
        ),
      ),
    );
  }
}

/// Shown when the app hits an error it did not expect. It always offers a
/// way back so the user is never stuck.
class SomethingWentWrongScreen extends StatelessWidget {
  const SomethingWentWrongScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final navigator = Navigator.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                EmptyState(
                  icon: Icons.sentiment_dissatisfied_rounded,
                  title: context.tr('Something went wrong'),
                  message: context.tr(
                    'The app ran into a problem. Your '
                    'information is safe. Go back and try again.',
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: Column(
                    children: [
                      PrimaryButton(
                        label: context.tr('Go back'),
                        onPressed: () => navigator.maybePop(),
                      ),
                      const SizedBox(height: 10),
                      SecondaryButton(
                        label: context.tr('Back to home'),
                        onPressed: () =>
                            navigator.popUntil((route) => route.isFirst),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Replaces Flutter's red error box when one widget fails to build. The
/// rest of the screen (including the Back button) keeps working.
class BrokenWidgetNotice extends StatelessWidget {
  const BrokenWidgetNotice({super.key});

  @override
  Widget build(BuildContext context) {
    // This widget must never fail itself, so it uses fixed colours and
    // needs nothing from the tree above it except a text direction.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Container(
        color: AppColors.amberSoft,
        padding: const EdgeInsets.all(16),
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.warning_amber_rounded,
              color: AppColors.amber,
              size: 30,
            ),
            const SizedBox(height: 8),
            Text(
              context.tr('Something went wrong'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.text,
                fontSize: 15,
                fontWeight: FontWeight.w800,
                decoration: TextDecoration.none,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              context.tr(
                'This part of the screen could not be shown. '
                'Go back and try again.',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
                fontWeight: FontWeight.w500,
                decoration: TextDecoration.none,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
