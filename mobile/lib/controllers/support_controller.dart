import '../core/errors/api_exception.dart';
import '../models/support.dart';
import '../services/support_api.dart';
import 'base_controller.dart';

/// Help & support: the user's tickets and the assistant chat.
/// Shared by parents and drivers (the endpoints are the same).
class SupportController extends BaseController {
  SupportController(this._api);

  final SupportApi _api;

  /// Complaints and service requests, newest first.
  List<Ticket> tickets = [];

  /// The assistant conversation. It lives on the device only and is
  /// cleared at sign-out.
  List<ChatMessage> chat = [];
  bool chatBusy = false;

  Ticket? byRef(String ref) {
    for (final ticket in tickets) {
      if (ticket.ref == ref) return ticket;
    }
    return null;
  }

  Future<void> load() => runLoad(() async {
    tickets = await _api.tickets();
  });

  Future<ActionResult<Ticket>> createTicket(TicketInput input) =>
      runAction(() async {
        final created = await _api.createTicket(input);
        tickets = [created, ...tickets];
        return created;
      });

  /// Opens the chat with the assistant's greeting, once. The view passes
  /// the text, like every sentence that is shown on screen.
  void startChat(String greeting, List<String> suggestions) {
    if (chat.isNotEmpty) return;
    chat = [
      ChatMessage(text: greeting, fromUser: false, suggestions: suggestions),
    ];
    notify();
  }

  /// Sends a question and appends the assistant's answer. Returns the
  /// error when the question could not be sent; it then stays in the list
  /// marked as failed so the user can retry.
  Future<ApiException?> sendChat(String text) async {
    final question = text.trim();
    if (question.isEmpty || chatBusy) return null;
    // Retrying a failed question replaces its bubble instead of adding one.
    chat = [
      for (final message in chat)
        if (!(message.failed && message.text == question)) message,
      ChatMessage(text: question, fromUser: true),
    ];
    chatBusy = true;
    notify();
    try {
      final reply = await _api.chat(question);
      chat = [
        ...chat,
        ChatMessage(
          text: reply.reply ?? '',
          fromUser: false,
          suggestions: reply.suggestions,
          escalate: reply.escalate,
        ),
      ];
      return null;
    } on ApiException catch (e) {
      chat = [
        ...chat.take(chat.length - 1),
        ChatMessage(text: question, fromUser: true, failed: true),
      ];
      return e;
    } finally {
      chatBusy = false;
      notify();
    }
  }
}
