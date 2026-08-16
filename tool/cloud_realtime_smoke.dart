import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:supabase/supabase.dart';
import 'package:uuid/uuid.dart';

const _threadId = '30000000-0000-4000-8000-000000000001';

Map<String, String> _readEnv() {
  final file = File('.env');
  if (!file.existsSync()) {
    throw StateError(
      '.env tidak ditemukan. Salin dari .env.example terlebih dahulu.',
    );
  }
  final values = <String, String>{};
  for (final rawLine in file.readAsLinesSync()) {
    final line = rawLine.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    final separator = line.indexOf('=');
    if (separator <= 0) continue;
    values[line.substring(0, separator).trim()] = line
        .substring(separator + 1)
        .trim();
  }
  return values;
}

String _required(Map<String, String> env, String key) {
  final value = env[key];
  if (value == null || value.isEmpty) {
    throw StateError('$key belum dikonfigurasi di .env.');
  }
  return value;
}

Future<void> main() async {
  final env = _readEnv();
  final url = _required(env, 'SUPABASE_URL');
  final key = _required(env, 'SUPABASE_PUBLISHABLE_KEY');
  final mother = SupabaseClient(url, key);
  final midwife = SupabaseClient(url, key);
  RealtimeChannel? channel;

  try {
    final motherSession = await mother.auth.signInWithPassword(
      email: _required(env, 'SUPABASE_TEST_IBU_EMAIL'),
      password: _required(env, 'SUPABASE_TEST_IBU_PASSWORD'),
    );
    final midwifeSession = await midwife.auth.signInWithPassword(
      email: _required(env, 'SUPABASE_TEST_BIDAN_EMAIL'),
      password: _required(env, 'SUPABASE_TEST_BIDAN_PASSWORD'),
    );
    final motherId = motherSession.user?.id;
    final midwifeId = midwifeSession.user?.id;
    if (motherId == null || midwifeId == null) {
      throw StateError('Sesi akun pengujian tidak terbentuk.');
    }

    final joined = Completer<void>();
    final replicationReady = Completer<void>();
    final received = Completer<PostgresChangePayload>();
    var eventCount = 0;
    channel =
        mother
            .channel(
              'cloud-chat-smoke-${DateTime.now().microsecondsSinceEpoch}',
              opts: const RealtimeChannelConfig(replicationReady: true),
            )
            .onPostgresChanges(
              event: PostgresChangeEvent.insert,
              schema: 'public',
              table: 'chat_messages',
              filter: PostgresChangeFilter(
                type: PostgresChangeFilterType.eq,
                column: 'thread_id',
                value: _threadId,
              ),
              callback: (payload) {
                eventCount += 1;
                if (!received.isCompleted) received.complete(payload);
              },
            )
            .onSystemEvents((payload) {
              final system = RealtimeSystemPayload.fromJson(
                Map<String, dynamic>.from(payload as Map),
              );
              if (system.status == 'ok' && !replicationReady.isCompleted) {
                replicationReady.complete();
              } else if (system.status == 'error' &&
                  !replicationReady.isCompleted) {
                replicationReady.completeError(StateError(system.message));
              }
            })
          ..subscribe((status, error) {
            if (status == RealtimeSubscribeStatus.subscribed &&
                !joined.isCompleted) {
              joined.complete();
            } else if (status == RealtimeSubscribeStatus.channelError &&
                !joined.isCompleted) {
              joined.completeError(
                error ?? StateError('Realtime channel error.'),
              );
            }
          });

    await joined.future.timeout(const Duration(seconds: 25));
    await replicationReady.future.timeout(const Duration(seconds: 40));
    final messageId = const Uuid().v4();
    final clientMessageId = const Uuid().v4();
    final inserted = await midwife
        .from('chat_messages')
        .insert({
          'id': messageId,
          'thread_id': _threadId,
          'sender_id': midwifeId,
          'receiver_id': motherId,
          'body': 'Pesan uji realtime antarperangkat',
          'message_type': 'TEXT',
          'status': 'SENT',
          'client_message_id': clientMessageId,
          'created_by': midwifeId,
          'updated_by': midwifeId,
        })
        .select('id,created_at,sent_at')
        .single();

    final event = await received.future.timeout(const Duration(seconds: 25));
    await Future<void>.delayed(const Duration(milliseconds: 800));
    final eventId = event.newRecord['id'];
    final persisted = await mother
        .from('chat_messages')
        .select('id,created_at,sent_at')
        .eq('id', messageId)
        .single();
    final serverTimePresent =
        inserted['created_at'] != null && inserted['sent_at'] != null;
    final passed =
        eventId == messageId &&
        persisted['id'] == messageId &&
        serverTimePresent &&
        eventCount == 1;

    stdout.writeln(
      jsonEncode({
        'passed': passed,
        'subscription': 'SUBSCRIBED',
        'crossDeviceEvent': eventId == messageId,
        'persistedForReceiver': persisted['id'] == messageId,
        'serverTimePresent': serverTimePresent,
        'eventCount': eventCount,
        'deduplicated': eventCount == 1,
      }),
    );
    if (!passed) exitCode = 1;
  } finally {
    if (channel != null) await channel.unsubscribe();
    await mother.auth.signOut();
    await midwife.auth.signOut();
    mother.dispose();
    midwife.dispose();
  }
}
