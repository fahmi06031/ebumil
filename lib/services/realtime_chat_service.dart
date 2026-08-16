import 'dart:async';
import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'backend_api_client.dart';

/// Satu pengelola subscription untuk sesi aktif.
///
/// Jika Supabase tersedia, perubahan yang sudah difilter RLS memicu catch-up
/// sync dan chat privat memakai Broadcast/Presence. WebSocket lama tetap hanya
/// sebagai fallback development agar mode offline tidak rusak.
class RealtimeChatService {
  RealtimeChatService(this.api, {this.supabase});

  final BackendApiClient api;
  final SupabaseClient? supabase;
  WebSocketChannel? _legacyChannel;
  StreamSubscription? _legacySubscription;
  RealtimeChannel? _dataChannel;
  RealtimeChannel? _chatChannel;
  String? _chatThreadId;
  bool _connected = false;
  final _events = StreamController<Map<String, dynamic>>.broadcast();

  Stream<Map<String, dynamic>> get events => _events.stream;
  bool get connected => _connected;

  void connect() {
    disconnect();
    final client = supabase;
    final userId = client?.auth.currentUser?.id;
    if (client != null && userId != null) {
      var channel = client.channel('sip-bumil-data-$userId');
      for (final table in const [
        'chat_messages',
        'notifications',
        'appointments',
        'checkups',
        'anc_schedules',
        'referrals',
        'pregnancy_profiles',
        'pregnancy_assignments',
        'postpartum_followups',
        'education_articles',
      ]) {
        channel = channel.onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: table,
          callback: (payload) => _events.add({
            'type': 'database_change',
            'table': payload.table,
            'event': payload.eventType.name,
            'committedAt': payload.commitTimestamp.toUtc().toIso8601String(),
            'new': payload.newRecord,
            'old': payload.oldRecord,
          }),
        );
      }
      _dataChannel = channel;
      channel.subscribe((status, error) {
        _connected = status == RealtimeSubscribeStatus.subscribed;
        if (_connected) {
          _events.add({'type': 'realtime_connected'});
        } else if (status == RealtimeSubscribeStatus.channelError ||
            status == RealtimeSubscribeStatus.closed ||
            status == RealtimeSubscribeStatus.timedOut) {
          _events.add({'type': 'realtime_disconnected', 'error': '$error'});
        }
      });
      return;
    }
    if (api.accessToken == null) return;
    try {
      _legacyChannel = WebSocketChannel.connect(api.chatUri());
      _connected = true;
      _legacySubscription = _legacyChannel!.stream.listen(
        (raw) {
          try {
            _events.add(
              Map<String, dynamic>.from(jsonDecode(raw as String) as Map),
            );
          } catch (_) {}
        },
        onDone: disconnect,
        onError: (_) => disconnect(),
      );
    } catch (_) {
      disconnect();
    }
  }

  Future<void> joinConversation(String remoteThreadId) async {
    final client = supabase;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null || remoteThreadId == _chatThreadId)
      return;
    await leaveConversation();
    _chatThreadId = remoteThreadId;
    final channel = client.channel(
      'chat:$remoteThreadId',
      opts: RealtimeChannelConfig(key: userId, enabled: true, private: true),
    );
    channel.onBroadcast(
      event: 'typing',
      callback: (payload) => _events.add({
        'type': 'typing',
        'threadId': remoteThreadId,
        ...Map<String, dynamic>.from(payload['payload'] as Map? ?? payload),
      }),
    );
    channel.onPresenceSync((_) {
      final onlineIds = <String>[];
      for (final state in channel.presenceState()) {
        onlineIds.add(state.key);
      }
      _events.add({
        'type': 'presence',
        'threadId': remoteThreadId,
        'onlineUserIds': onlineIds,
      });
    });
    _chatChannel = channel;
    channel.subscribe((status, error) async {
      if (status == RealtimeSubscribeStatus.subscribed) {
        await channel.track({
          'user_id': userId,
          'online_at': DateTime.now().toUtc().toIso8601String(),
        });
      }
    });
  }

  Future<void> sendTyping(bool typing) async {
    final userId = supabase?.auth.currentUser?.id;
    if (_chatChannel == null || userId == null) return;
    await _chatChannel!.sendBroadcastMessage(
      event: 'typing',
      payload: {
        'userId': userId,
        'typing': typing,
        'at': DateTime.now().toUtc().toIso8601String(),
      },
    );
  }

  Future<void> leaveConversation() async {
    final channel = _chatChannel;
    _chatChannel = null;
    _chatThreadId = null;
    if (channel != null) await supabase?.removeChannel(channel);
  }

  void send({
    required String messageId,
    required String receiverEmail,
    required String body,
    required DateTime sentAt,
  }) {
    _legacyChannel?.sink.add(
      jsonEncode({
        'type': 'message',
        'messageId': messageId,
        'receiverEmail': receiverEmail,
        'body': body,
        'sentAt': sentAt.toUtc().toIso8601String(),
      }),
    );
  }

  void disconnect() {
    _connected = false;
    unawaited(leaveConversation());
    final data = _dataChannel;
    _dataChannel = null;
    if (data != null) unawaited(supabase?.removeChannel(data));
    _legacySubscription?.cancel();
    _legacySubscription = null;
    _legacyChannel?.sink.close();
    _legacyChannel = null;
  }

  Future<void> dispose() async {
    disconnect();
    await _events.close();
  }
}
