import 'package:material_ui/material_ui.dart';

import '../../../core/text/app_text.dart';
import '../app_top_bar.dart';
import '../status_chip.dart';

/// Which legal page to show.
enum LegalPage { terms, privacy }

/// Terms & conditions or the privacy policy.
///
/// The text is SAMPLE TEXT written for the university project so the
/// screens are complete. It has not been reviewed by a lawyer and must be
/// replaced before the app is offered to real customers. The banner at the
/// top of the page says the same to the reader.
class LegalScreen extends StatelessWidget {
  const LegalScreen({super.key, required this.page});

  final LegalPage page;

  static const _terms = [
    (
      '1. The service',
      'NovaSys connects parents with verified school transport drivers, '
          'shows where the school van is during a trip and collects the '
          'monthly transport fee. NovaSys does not itself drive children.',
    ),
    (
      '2. Your account',
      'You sign in with your mobile number and a password. Keep the '
          'password to yourself and tell NovaSys support if you think '
          'someone else has used your account.',
    ),
    (
      '3. Children and pickup people',
      'You confirm that you are the parent or guardian of the children you '
          'add, and that the people you list may receive them. At the '
          'afternoon drop-off the driver records the name of the adult who '
          'received the child.',
    ),
    (
      '4. Seat requests and fees',
      'A seat is reserved when the driver accepts your request. The monthly '
          'fee shown at that moment applies until NovaSys tells you about a '
          'change. Invoices are due on the date shown in the app.',
    ),
    (
      '5. Absences',
      'Report an absence before the cutoff time shown in the app so the '
          'driver does not wait. Absences do not reduce the monthly fee '
          'unless NovaSys agrees otherwise.',
    ),
    (
      '6. Live tracking',
      'The van position comes from the driver’s phone. It can be late or '
          'missing where the mobile signal is weak, and the arrival time is '
          'an estimate. Do not rely on it for the safety of your child.',
    ),
    (
      '7. Ending the service',
      'You can ask NovaSys support to end a transport assignment at any '
          'time. Fees for a month that has already started remain due.',
    ),
  ];

  static const _privacy = [
    (
      '1. What we collect',
      'Your name, mobile number and optional email; your children’s names, '
          'school, pickup point, health notes and pickup people; trip and '
          'attendance records; invoices and payment records.',
    ),
    (
      '2. Who can see it',
      'A child’s details are shown only to the driver assigned to that '
          'child and to NovaSys administrators. Health notes are shown to '
          'the same people so they can act in an emergency. Reviews show '
          'your first name but never your child’s name or address.',
    ),
    (
      '3. Location',
      'The app uses your phone’s location only when you ask it to place '
          'the pickup pin. Drivers share the van’s location only while a '
          'trip is running.',
    ),
    (
      '4. Payments',
      'This version simulates payments: no money is taken. A card number '
          'typed at the checkout stays on your phone. Only its last 4 digits '
          'are sent, to show on your receipt, and the number is never '
          'stored.',
    ),
    (
      '5. How long we keep it',
      'Records are kept while your account is active. Ask NovaSys support '
          'to remove a child or to close your account.',
    ),
    (
      '6. Contact',
      'Questions about your data can be sent through Help & support in '
          'the app.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final sections = page == LegalPage.terms ? _terms : _privacy;
    return AppPage(
      title: page == LegalPage.terms
          ? context.tr('Terms & conditions')
          : context.tr('Privacy policy'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          InfoBanner(
            tone: StatusTone.warning,
            title: context.tr('Sample text'),
            message: context.tr(
              'This page is placeholder text for the '
              'university project. It is not legal advice and must be '
              'replaced with reviewed terms before real use.',
            ),
          ),
          for (final (heading, body) in sections) ...[
            const SizedBox(height: 18),
            Text(context.tr(heading), style: theme.titleMedium),
            const SizedBox(height: 6),
            Text(context.tr(body), style: theme.bodyMedium),
          ],
        ],
      ),
    );
  }
}
