import 'package:material_ui/material_ui.dart';

import '../../../core/formatters/formatters.dart';
import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/tracking.dart';
import '../../../models/trip_detail.dart';
import '../../common/app_card.dart';
import '../../common/app_top_bar.dart';
import '../../common/buttons.dart';
import '../../common/call_button.dart';
import '../../common/status_chip.dart';

/// After "No one at home": the child stays on board, and this says what
/// to do next.
class NobodyHomeView extends StatelessWidget {
  const NobodyHomeView({
    super.key,
    required this.entry,
    required this.onGuardianArrived,
    required this.onContinue,
  });

  final RosterEntry entry;
  final VoidCallback onGuardianArrived;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final name = entry.firstName;
    final parent = entry.parentName ?? context.tr('the parent');
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            children: [
              InfoBanner(
                tone: StatusTone.danger,
                icon: Icons.warning_amber_rounded,
                title: context.tr('Do not leave {name} alone', {'name': name}),
                message: context.tr(
                  '{name} stays on board until a safe handover is '
                  'recorded. The parent has been told that nobody was home.',
                  {'name': name},
                ),
              ),
              const SizedBox(height: 14),
              SectionHeader(title: context.tr('What happens next')),
              _Step(
                number: 1,
                title: context.tr('Call {name}', {'name': parent}),
                detail: context.tr(
                  'Ask who can receive the child and when.',
                ),
                trailing: CallButton(phone: entry.parentPhone, name: parent),
              ),
              for (final person in entry.pickupPeople)
                if ((person.phone ?? '').isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(left: 44, bottom: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            [
                              person.name,
                              if ((person.relation ?? '').isNotEmpty)
                                person.relation!,
                            ].join(' · '),
                            style: theme.bodyMedium,
                          ),
                        ),
                        CallButton(phone: person.phone, name: person.name),
                      ],
                    ),
                  ),
              _Step(
                number: 2,
                title: context.tr('Continue the route'),
                detail: context.tr(
                  'Hand over the other children, then come back here at '
                  'the end. The stop stays on your list.',
                ),
              ),
              _Step(
                number: 3,
                title: context.tr('Still nobody? Contact NovaSys'),
                detail: context.tr(
                  'If nobody can be reached, take the child back to the '
                  'school office and tell NovaSys support.',
                ),
                trailing: IconButton(
                  tooltip: context.tr('Help & support'),
                  onPressed: () => Navigator.of(context).pushNamed(Routes.help),
                  icon: const Icon(Icons.support_agent_rounded),
                ),
              ),
            ],
          ),
        ),
        BottomBar(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PrimaryButton(
                label: context.tr('Guardian arrived · verify now'),
                icon: Icons.verified_user_outlined,
                onPressed: onGuardianArrived,
              ),
              const SizedBox(height: 8),
              SecondaryButton(
                label: context.tr('Continue route with {name} on board', {
                  'name': name,
                }),
                onPressed: onContinue,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.number,
    required this.title,
    required this.detail,
    this.trailing,
  });

  final int number;
  final String title;
  final String detail;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final theme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.titleSmall?.copyWith(fontSize: 15)),
                  const SizedBox(height: 2),
                  Text(detail, style: theme.bodyMedium),
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
          ],
        ),
      ),
    );
  }
}

/// "Handed over safely": who received the child and when.
class HandedOverView extends StatelessWidget {
  const HandedOverView({
    super.key,
    required this.entry,
    required this.next,
    required this.onContinue,
  });

  final RosterEntry entry;

  /// The next stop with something to do, or null when this was the last.
  final Stop? next;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final palette = context.palette;
    final receivedBy = (entry.receivedBy ?? '').trim();
    final parent = (entry.parentName ?? '').trim();
    return Column(
      children: [
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 88,
                    height: 88,
                    decoration: BoxDecoration(
                      color: palette.successSoft,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.check_rounded,
                      size: 50,
                      color: palette.success,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      context.tr('Handed over safely'),
                      style: theme.headlineSmall,
                      textAlign: TextAlign.center,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    receivedBy.isEmpty
                        ? context.tr('{child} was dropped off at {time}.', {
                            'child': entry.studentName ?? '',
                            'time': Fmt.time(entry.droppedAt),
                          })
                        : context.tr('{child} → {adult} at {time}.', {
                            'child': entry.studentName ?? '',
                            'adult': receivedBy,
                            'time': Fmt.time(entry.droppedAt),
                          }),
                    style: theme.bodyLarge,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    parent.isEmpty
                        ? context.tr('The parent has been notified.')
                        : context.tr('{name} has been notified.', {
                            'name': parent,
                          }),
                    style: theme.bodyMedium?.copyWith(
                      color: palette.textSecondary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
        BottomBar(
          child: PrimaryButton(
            label: next == null
                ? context.tr('Back to the trip')
                : context.tr('Next stop · {name}', {'name': next!.name ?? ''}),
            icon: Icons.arrow_forward_rounded,
            onPressed: onContinue,
          ),
        ),
      ],
    );
  }
}
