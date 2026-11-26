import '../models/json.dart';
import '../models/support.dart';
import 'api_client.dart';

/// `/api/support/**`: tickets and the help assistant.
class SupportApi {
  SupportApi(this._client);

  final ApiClient _client;

  /// The signed-in user's complaints and service requests, newest first.
  Future<List<Ticket>> tickets() async =>
      asList(await _client.get('/api/support/tickets'), Ticket.fromJson);

  Future<Ticket> createTicket(TicketInput input) async => Ticket.fromJson(
    asMap(await _client.post('/api/support/tickets', body: input.toJson())),
  );

  /// Asks the rule-based assistant. Nothing is stored on the server.
  Future<ChatReply> chat(String message) async => ChatReply.fromJson(
    asMap(await _client.post('/api/support/chat', body: {'message': message})),
  );
}
