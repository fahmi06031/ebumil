import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sip_bumil_flutter/data/app_database.dart';
import 'package:sip_bumil_flutter/data/app_repository.dart';
import 'package:sip_bumil_flutter/services/backend_api_client.dart';
import 'package:sip_bumil_flutter/services/realtime_chat_service.dart';
import 'package:sip_bumil_flutter/services/sync_service.dart';
import 'package:sip_bumil_flutter/state/app_state.dart';

void main() {
  test(
    'aplikasi tetap login dan menyimpan data ketika backend belum tersedia',
    () async {
      final database = AppDatabase.forTesting(NativeDatabase.memory());
      final repository = AppRepository(database, passwordIterations: 100);
      final backend = BackendApiClient(baseUrl: 'http://127.0.0.1:1');
      final state = AppState(
        repository,
        backend: backend,
        syncService: SyncService(database, backend),
        realtime: RealtimeChatService(backend),
      );
      addTearDown(() async {
        state.dispose();
        await database.close();
      });

      await state.initialize();
      expect(await state.login('ibu@sipbumil.id', 'demo123'), isTrue);
      expect(state.online, isFalse);
      expect(state.currentUser?.role, 'IBU_HAMIL');

      final mother = state.currentUser!;
      final midwife = (await database.select(database.users).get()).firstWhere(
        (user) => user.role == 'BIDAN',
      );
      final targetDay = DateTime.now().add(const Duration(days: 60));
      await repository.addAppointment(
        actor: mother,
        motherId: mother.id,
        midwifeId: midwife.id,
        at: DateTime(targetDay.year, targetDay.month, targetDay.day, 10),
        purpose: 'Kontrol tersimpan saat offline',
      );

      final stored = await repository.appointmentsFor(mother);
      expect(
        stored.any((item) => item.purpose == 'Kontrol tersimpan saat offline'),
        isTrue,
      );
    },
  );
}
