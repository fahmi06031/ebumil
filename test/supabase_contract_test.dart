import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final migration = File(
    'supabase/migrations/202608090013_complete_sync_realtime_chat.sql',
  ).readAsStringSync();
  final syncFunction = File(
    'supabase/functions/sync/index.ts',
  ).readAsStringSync();

  test('kontrak sync memuat seluruh empat belas entitas server', () {
    for (final entity in const [
      'PROFILE',
      'PREGNANCY',
      'ASSIGNMENT',
      'CHECKUP',
      'APPOINTMENT',
      'ARTICLE',
      'NOTIFICATION',
      'CHAT_THREAD',
      'CHAT_MESSAGE',
      'ANC',
      'REFERRAL',
      'POSTPARTUM',
      'SETTING',
      'AUDIT',
    ]) {
      expect(syncFunction, contains('serverType: "$entity"'));
      expect(migration, contains("'$entity'"));
    }
  });

  test(
    'kebijakan chat terbaru tidak memberikan bypass isi pesan kepada admin',
    () {
      final functionStart = migration.indexOf(
        'create or replace function private.can_access_chat_thread',
      );
      final functionEnd = migration.indexOf(r'$$;', functionStart);
      final policyFunction = migration.substring(functionStart, functionEnd);
      expect(policyFunction, isNot(contains("current_app_role() = 'ADMIN'")));
      expect(
        policyFunction,
        contains('thread.mother_id = (select auth.uid())'),
      );
      expect(
        policyFunction,
        contains('thread.midwife_id = (select auth.uid())'),
      );
    },
  );

  test('realtime dan pemeriksaan append-only memiliki guard server', () {
    for (final table in const [
      'chat_messages',
      'notifications',
      'appointments',
      'checkups',
      'anc_schedules',
      'referrals',
    ]) {
      expect(migration, contains("'$table'"));
    }
    expect(migration, contains('protect_checkup_clinical_history'));
    expect(migration, contains('buat revisi baru'));
    expect(migration, contains('replica identity full'));
  });

  test('chat memakai waktu server dan id klien untuk deduplikasi', () {
    expect(
      syncFunction,
      contains('client_message_id: payload.clientMessageId'),
    );
    expect(syncFunction, isNot(contains('sent_at: payload.sentAt')));
    expect(migration, contains('uq_chat_message_client_id'));
  });
}
