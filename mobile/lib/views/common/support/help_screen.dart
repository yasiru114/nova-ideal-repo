import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/auth_controller.dart';
import '../../../controllers/support_controller.dart';
import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/enums.dart';
import '../app_card.dart';
import '../app_top_bar.dart';
import '../buttons.dart';
import '../load_on_start.dart';
import '../skeleton.dart';
import '../state_views.dart';
import '../status_chip.dart';
import 'assistant_chat_screen.dart';
import 'ticket_tile.dart';

/// "Help & support": topic shortcuts, the user's tickets and the way into
/// the assistant chat. Used by parents and drivers.
class HelpScreen extends StatefulWidget {
  const HelpScreen({super.key});

  @override
  State<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends State<HelpScreen> with LoadOnStart<HelpScreen> {
  final _search = TextEditingController();

  @override
  void onStart() => context.read<SupportController>().load();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// A typed question goes straight to the assistant.
  void _ask(String question) {
    final text = question.trim();
    if (text.isEmpty) return;
    startAssistant(context);
    context.read<SupportController>().sendChat(text);
    _search.clear();
    Navigator.of(context).pushNamed(Routes.assistant);
  }

  void _openForm(TicketFormArgs args) =>
      Navigator.of(context).pushNamed(Routes.ticketNew, arguments: args);

  @override
  Widget build(BuildContext context) {
    final support = context.watch<SupportController>();
    final isDriver =
        context.watch<AuthController>().user?.role == UserRole.driver;
    return Scaffold(
      body: Column(
        children: [
          _HelpHeader(search: _search, onSubmitted: _ask),
          Expanded(
            child: RefreshIndicator(
              onRefresh: context.read<SupportController>().load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                children: [
                  _TopicGrid(isDriver: isDriver, onOpen: _openForm),
                  const SizedBox(height: 18),
                  SectionHeader(
                    title: context.tr('My tickets'),
                    actionLabel: context.tr('New complaint'),
                    onAction: () => _openForm(
                      const TicketFormArgs(kind: TicketKind.complaint),
                    ),
                  ),
                  const SizedBox(height: 4),
                  ..._tickets(context, support),
                  const SizedBox(height: 8),
                  SecondaryButton(
                    label: context.tr('New service request'),
                    icon: Icons.add_rounded,
                    onPressed: () => _openForm(
                      const TicketFormArgs(kind: TicketKind.serviceRequest),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomBar(
        child: PrimaryButton(
          label: context.tr('Ask the assistant'),
          icon: Icons.chat_bubble_outline_rounded,
          onPressed: () => Navigator.of(context).pushNamed(Routes.assistant),
        ),
      ),
    );
  }

  List<Widget> _tickets(BuildContext context, SupportController support) {
    if (!support.loaded) {
      final error = support.error;
      if (error != null && !support.loading) {
        return [
          ErrorState(
            error: error,
            onRetry: context.read<SupportController>().load,
          ),
        ];
      }
      return [
        Semantics(
          label: context.tr('Loading'),
          child: const Column(
            children: [
              SkeletonCard(avatar: false),
              SizedBox(height: 10),
              SkeletonCard(avatar: false),
            ],
          ),
        ),
      ];
    }
    if (support.tickets.isEmpty) {
      return [
        InfoBanner(
          tone: StatusTone.neutral,
          message: context.tr(
            'You have no tickets. Complaints and service '
            'requests you send appear here with the reply from NovaSys.',
          ),
        ),
      ];
    }
    return [
      if (support.error != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: InfoBanner(
            tone: StatusTone.warning,
            message: context.tr(
              'Could not refresh. Showing the last loaded '
              'information.',
            ),
          ),
        ),
      for (final ticket in support.tickets)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: TicketTile(ticket: ticket),
        ),
    ];
  }
}

/// The deep-teal top of the screen with the search box.
class _HelpHeader extends StatelessWidget {
  const _HelpHeader({required this.search, required this.onSubmitted});

  final TextEditingController search;
  final ValueChanged<String> onSubmitted;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: palette.hero,
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(22)),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (Navigator.canPop(context))
                Transform.translate(
                  offset: const Offset(-4, 0),
                  child: SquareIconButton(
                    icon: Icons.arrow_back_ios_new_rounded,
                    label: context.tr('Back'),
                    background: Colors.white.withValues(alpha: 0.14),
                    foreground: Colors.white,
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                ),
              const SizedBox(height: 6),
              Semantics(
                header: true,
                child: Text(
                  context.tr('Help & support'),
                  style: Theme.of(context).textTheme.headlineSmall
                      ?.copyWith(color: palette.onHero),
                ),
              ),
              const SizedBox(height: 12),
              Semantics(
                label: context.tr('Ask a question'),
                child: TextField(
                  controller: search,
                  textInputAction: TextInputAction.search,
                  onSubmitted: onSubmitted,
                  decoration: InputDecoration(
                    hintText: context.tr('Search e.g. change pickup point'),
                    prefixIcon: const Icon(Icons.search_rounded),
                    filled: true,
                    fillColor: palette.card,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The six shortcuts. Each opens the form that fits the topic.
class _TopicGrid extends StatelessWidget {
  const _TopicGrid({required this.isDriver, required this.onOpen});

  final bool isDriver;
  final ValueChanged<TicketFormArgs> onOpen;

  @override
  Widget build(BuildContext context) {
    final topics = [
      (
        Icons.account_balance_wallet_outlined,
        'Payment',
        StatusTone.danger,
        const TicketFormArgs(kind: TicketKind.complaint, category: 'Payment'),
      ),
      (
        Icons.directions_bus_outlined,
        'Driver & route',
        StatusTone.info,
        const TicketFormArgs(
          kind: TicketKind.complaint,
          category: 'Driver & route',
        ),
      ),
      (
        Icons.place_outlined,
        'Pickup / drop',
        StatusTone.success,
        TicketFormArgs(
          kind: TicketKind.serviceRequest,
          requestType: isDriver
              ? ServiceRequestType.scheduleChange
              : ServiceRequestType.pickupChange,
        ),
      ),
      (
        Icons.person_outline_rounded,
        'Account',
        StatusTone.neutral,
        const TicketFormArgs(kind: TicketKind.complaint, category: 'Account'),
      ),
      (
        Icons.report_gmailerrorred_rounded,
        'Complaint',
        StatusTone.danger,
        const TicketFormArgs(kind: TicketKind.complaint),
      ),
      (
        Icons.chat_outlined,
        'Other',
        StatusTone.neutral,
        const TicketFormArgs(
          kind: TicketKind.serviceRequest,
          requestType: ServiceRequestType.other,
        ),
      ),
    ];
    return Column(
      children: [
        for (var row = 0; row < 2; row++) ...[
          if (row > 0) const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var column = 0; column < 3; column++) ...[
                if (column > 0) const SizedBox(width: 10),
                Expanded(
                  child: _TopicTile(
                    icon: topics[row * 3 + column].$1,
                    label: context.tr(topics[row * 3 + column].$2),
                    tone: topics[row * 3 + column].$3,
                    onTap: () => onOpen(topics[row * 3 + column].$4),
                  ),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

class _TopicTile extends StatelessWidget {
  const _TopicTile({
    required this.icon,
    required this.label,
    required this.tone,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final StatusTone tone;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = toneColors(context.palette, tone);
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 14),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 64),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: colors.background,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, size: 20, color: colors.foreground),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
