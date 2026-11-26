import 'package:material_ui/material_ui.dart';

import '../../core/routing/routes.dart';
import '../../core/text/app_text.dart';
import '../../core/theme/app_colors.dart';
import '../common/buttons.dart';
import 'auth_hero.dart';

/// The first screen for someone who is not signed in.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final palette = context.palette;
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: IntrinsicHeight(
              child: Column(
                children: [
                  AuthHero(
                    height: constraints.maxHeight * 0.48,
                    child: SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: Row(
                            children: const [
                              AppLogo(size: 44),
                              SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'NovaSys',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              context.tr('Safe rides to school, every day'),
                              style: theme.headlineSmall,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              context.tr(
                                'Follow the school van live, tell the '
                                'driver when your child stays home, and pay '
                                'the monthly fee in one place.',
                              ),
                              style: theme.bodyLarge?.copyWith(
                                color: palette.textSecondary,
                              ),
                            ),
                            const Spacer(),
                            const SizedBox(height: 24),
                            PrimaryButton(
                              label: context.tr('Create an account'),
                              tone: ButtonTone.accent,
                              onPressed: () =>
                                  Navigator.of(context).pushNamed(Routes.role),
                            ),
                            const SizedBox(height: 10),
                            SecondaryButton(
                              label: context.tr('Sign in'),
                              onPressed: () =>
                                  Navigator.of(context)
                                      .pushNamed(Routes.signIn),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
