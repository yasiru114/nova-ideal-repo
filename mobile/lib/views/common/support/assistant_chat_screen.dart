import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../controllers/auth_controller.dart';
import '../../../controllers/support_controller.dart';
import '../../../core/formatters/formatters.dart';
import '../../../core/routing/routes.dart';
import '../../../core/text/app_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../models/enums.dart';
import '../../../models/support.dart';
import '../app_top_bar.dart';
import '../choices.dart';
import '../dialogs.dart';
import '../load_on_start.dart';

/// The suggestion the server uses to offer a hand-over to a person.
const String talkToAdmin = 'Talk to an admin';

/// Puts the assistant's greeting into an empty chat. Does nothing when a
/// conversation is already going.
void startAssistant(BuildContext context) {
  final user = context.read<AuthController>().user;
  final isDriver = user?.role == UserRole.driver;
  context.read<SupportController>().startChat(
    context.tr(
      'Hi {name}! I’m the NovaSys assistant. What do you need '
      'help with?',
      {'name': Fmt.firstName(user?.fullName)},
    ),
    isDriver
        ? const ['When is my payout?', 'I can’t drive', talkToAdmin]
        : const ['Change pickup point', 'Payment not showing', 'Change driver'],
  );
}

/// The assistant chat: automated answers with suggestion chips, and
/// "Talk to an admin" to hand the question over to a person.
class AssistantChatScreen extends StatefulWidget {
  const AssistantChatScreen({super.key});

  @override
  State<AssistantChatScreen> createState() => _AssistantChatScreenState();
}

class _AssistantChatScreenState extends State<AssistantChatScreen>
    with LoadOnStart<AssistantChatScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();

  @override
  void onStart() => startAssistant(context);

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send(String text) async {
    if (text.trim().isEmpty) return;
    _input.clear();
    final error = await context.read<SupportController>().sendChat(text);
    if (!mounted) return;
    if (error != null) showApiErrorSnack(context, error);
  }

  /// Opens a service request for an administrator, carrying the last
  /// question so the user does not have to type it again.
  void _talkToAdmin() {
    final chat = context.read<SupportController>().chat;
    final lastQuestion = chat.lastWhere(
      (message) => message.fromUser,
      orElse: () => const ChatMessage(text: '', fromUser: true),
    );
    Navigator.of(context).pushNamed(
      Routes.ticketNew,
      arguments: TicketFormArgs(
        kind: TicketKind.serviceRequest,
        requestType: ServiceRequestType.adminAssistance,
        message: lastQuestion.text,
      ),
    );
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final support = context.watch<SupportController>();
    final palette = context.palette;
    _scrollToEnd();
    return Scaffold(
      appBar: AppTopBar(
        title: context.tr('NovaSys assistant'),
        subtitle: context.tr('Automated answers · 24/7'),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                children: [
                  for (final message in support.chat)
                    _Bubble(
                      message: message,
                      // Only the newest answer keeps its chips tappable.
                      showChips: identical(message, support.chat.last),
                      onSuggestion: _send,
                      onTalkToAdmin: _talkToAdmin,
                      onRetry: () => _send(message.text),
                    ),
                  if (support.chatBusy) const _Typing(),
                ],
              ),
            ),
            Material(
              color: palette.card,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  12,
                  8,
                  12,
                  8 + MediaQuery.viewInsetsOf(context).bottom,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        label: context.tr('Type a message'),
                        child: TextField(
                          controller: _input,
                          maxLength: 500,
                          minLines: 1,
                          maxLines: 3,
                          textInputAction: TextInputAction.send,
                          onSubmitted: _send,
                          decoration: InputDecoration(
                            hintText: context.tr('Type a message'),
                            counterText: '',
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Semantics(
                      button: true,
                      label: context.tr('Send'),
                      child: Material(
                        color: palette.primary,
                        borderRadius: BorderRadius.circular(12),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: support.chatBusy
                              ? null
                              : () => _send(_input.text),
                          child: const SizedBox(
                            width: AppSizes.tapTarget,
                            height: AppSizes.tapTarget,
                            child: Icon(
                              Icons.send_rounded,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.message,
    required this.showChips,
    required this.onSuggestion,
    required this.onTalkToAdmin,
    required this.onRetry,
  });

  final ChatMessage message;
  final bool showChips;
  final ValueChanged<String> onSuggestion;
  final VoidCallback onTalkToAdmin;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final mine = message.fromUser;
    final suggestions = [
      for (final suggestion in message.suggestions)
        if (suggestion != talkToAdmin) suggestion,
    ];
    final offersAdmin =
        message.escalate || message.suggestions.contains(talkToAdmin);
    return Column(
      crossAxisAlignment: mine
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        Container(
          margin: const EdgeInsets.only(top: 8),
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * 0.78,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: mine ? palette.primary : palette.card,
            borderRadius: BorderRadius.circular(16),
            border: mine ? null : Border.all(color: palette.border),
          ),
          child: Text(
            message.text,
            style: TextStyle(
              color: mine ? Colors.white : palette.text,
              fontSize: 14,
              height: 1.4,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        if (message.failed)
          TextButton.icon(
            onPressed: onRetry,
            style: TextButton.styleFrom(foregroundColor: palette.danger),
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: Text(context.tr('Not sent. Tap to retry')),
          ),
        if (!mine && showChips && (suggestions.isNotEmpty || offersAdmin))
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final suggestion in suggestions)
                  ChoicePill(
                    label: context.tr(suggestion),
                    selected: false,
                    onTap: () => onSuggestion(suggestion),
                  ),
                if (offersAdmin)
                  ChoicePill(
                    label: context.tr(talkToAdmin),
                    selected: false,
                    dark: true,
                    onTap: onTalkToAdmin,
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// "The assistant is typing": three dots in a bubble.
class _Typing extends StatelessWidget {
  const _Typing();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Align(
      alignment: Alignment.centerLeft,
      child: Semantics(
        label: context.tr('The assistant is typing'),
        child: Container(
          margin: const EdgeInsets.only(top: 8),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: palette.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: palette.border),
          ),
          child: Text(
            '• • •',
            style: TextStyle(
              color: palette.textSecondary,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }
}
