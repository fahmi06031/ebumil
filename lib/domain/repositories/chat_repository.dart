import '../../data/app_database.dart';

/// Kontrak percakapan yang saat ini diimplementasikan oleh SQLite lokal.
/// Implementasi backend real-time dapat ditambahkan tanpa mengubah UI chat.
abstract interface class ChatRepository {
  Future<List<Message>> messagesFor(
    User actor,
    int peerId, {
    String query = '',
    DateTime? before,
    int limit = 50,
  });

  Future<Message> sendMessage({
    required User actor,
    required int to,
    required String body,
  });

  Future<int> unreadMessages(User actor);

  Future<void> markConversationRead(User actor, int peerId);

  Future<void> retryMessage(User actor, int messageId);
}
