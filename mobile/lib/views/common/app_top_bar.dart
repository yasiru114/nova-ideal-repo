import 'package:material_ui/material_ui.dart';

import '../../core/text/app_text.dart';
import '../../core/theme/app_colors.dart';
import 'buttons.dart';

/// The header of every pushed screen: a rounded-square Back button, the
/// title, an optional second line and optional actions on the right.
class AppTopBar extends StatelessWidget implements PreferredSizeWidget {
  const AppTopBar({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
    this.showBack = true,
    this.onBack,
    this.bottom,
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final bool showBack;

  /// Replaces the default "go back one screen".
  final VoidCallback? onBack;

  /// For example a TabBar.
  final PreferredSizeWidget? bottom;

  @override
  Size get preferredSize =>
      Size.fromHeight(64 + (bottom?.preferredSize.height ?? 0));

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final theme = Theme.of(context).textTheme;
    final canGoBack = showBack && (onBack != null || Navigator.canPop(context));
    return Material(
      color: palette.background,
      child: SafeArea(
        bottom: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 64,
              child: Padding(
                padding: EdgeInsets.only(left: canGoBack ? 10 : 20, right: 10),
                child: Row(
                  children: [
                    if (canGoBack) ...[
                      SquareIconButton(
                        icon: Icons.arrow_back_ios_new_rounded,
                        label: context.tr('Back'),
                        onPressed:
                            onBack ?? () => Navigator.of(context).maybePop(),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.titleLarge?.copyWith(fontSize: 18),
                            ),
                            if (subtitle != null)
                              Text(
                                subtitle!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.bodySmall,
                              ),
                          ],
                        ),
                      ),
                    ),
                    ...actions,
                  ],
                ),
              ),
            ),
            ?bottom,
          ],
        ),
      ),
    );
  }
}

/// The standard page frame: a top bar, a scrolling body with the page
/// padding, and an optional button bar pinned to the bottom.
class AppPage extends StatelessWidget {
  const AppPage({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
    required this.body,
    this.bottomBar,
    this.onBack,
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final Widget body;

  /// Usually the submit button; it stays above the keyboard.
  final Widget? bottomBar;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppTopBar(
        title: title,
        subtitle: subtitle,
        actions: actions,
        onBack: onBack,
      ),
      body: SafeArea(top: false, bottom: bottomBar == null, child: body),
      bottomNavigationBar: bottomBar == null
          ? null
          : BottomBar(child: bottomBar!),
    );
  }
}

/// Holds the buttons pinned to the bottom of a form or a detail screen and
/// lifts them above the on-screen keyboard.
class BottomBar extends StatelessWidget {
  const BottomBar({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Material(
        color: palette.background,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
            child: child,
          ),
        ),
      ),
    );
  }
}
