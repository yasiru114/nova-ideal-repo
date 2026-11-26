import 'package:material_ui/material_ui.dart';

import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../common/app_card.dart';
import '../../common/buttons.dart';
import 'home_cards.dart';

/// Home for a parent who has not added a child yet: what to do first and
/// how the service works.
class FirstRunCards extends StatelessWidget {
  const FirstRunCards({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSizes.pagePadding,
        8,
        AppSizes.pagePadding,
        24,
      ),
      children: [
        HeroCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.tr('Add your children'),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                context.tr(
                  'Tell us who travels, which school they go to and '
                  'where the van should pick them up.',
                ),
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.8),
                  fontSize: 13.5,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 16),
              PrimaryButton(
                label: context.tr('Add a child'),
                icon: Icons.add_rounded,
                tone: ButtonTone.accent,
                onPressed: () =>
                    Navigator.of(context).pushNamed(Routes.childAdd),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.tr('How it works'), style: theme.titleMedium),
              const SizedBox(height: 12),
              _Step(
                number: 1,
                text: context.tr('Choose a driver near your home'),
              ),
              _Step(
                number: 2,
                text: context.tr("Send your child's details and pickup point"),
              ),
              _Step(
                number: 3,
                text: context.tr(
                  'Driver accepts, and you can track every trip',
                ),
                last: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        const AssistantCard(),
      ],
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.number, required this.text, this.last = false});

  final int number;
  final String text;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 12),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: palette.soft,
              shape: BoxShape.circle,
            ),
            child: Text(
              '$number',
              style: TextStyle(
                color: palette.onSoft,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
