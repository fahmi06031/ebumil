import 'package:drift/native.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:sip_bumil_flutter/data/app_database.dart';
import 'package:sip_bumil_flutter/data/app_repository.dart';

void main() {
  test(
    'migrasi schema 2 ke 19 mempertahankan akun dan metadata sinkronisasi',
    () async {
      final executor = NativeDatabase.memory(
        setup: (raw) {
          for (final statement in _schemaV2) {
            raw.execute(statement);
          }
          raw.execute(
            "INSERT INTO users(name,email,password_hash,role,village) VALUES "
            "('Akun Lama','lama@sipbumil.id',"
            "'d3ad9315b7be5dd53b31a273b3b3aba5defe700808305aa16a3062b76658a791',"
            "'IBU_HAMIL','Desa Wabula')",
          );
          raw.execute('PRAGMA user_version = 2');
        },
      );
      final database = AppDatabase.forTesting(executor);
      addTearDown(database.close);

      final users = await database.users.select().get();
      expect(users.single.email, 'lama@sipbumil.id');
      expect(users.single.passwordSalt, isNull);
      expect(users.single.onlineValidatedAt, isNull);
      expect(users.single.offlineAccessExpiresAt, isNull);
      final tables = await database
          .customSelect("SELECT name FROM sqlite_master WHERE type='table'")
          .get();
      expect(
        tables.map((row) => row.read<String>('name')),
        contains('anc_schedules'),
      );
      expect(
        tables.map((row) => row.read<String>('name')),
        contains('referrals'),
      );
      expect(
        tables.map((row) => row.read<String>('name')),
        contains('backup_histories'),
      );
      expect(
        tables.map((row) => row.read<String>('name')),
        contains('sync_queue'),
      );
      expect(
        tables.map((row) => row.read<String>('name')),
        contains('profile_photos'),
      );

      final repository = AppRepository(database, passwordIterations: 100);
      final loggedIn = await repository.login('lama@sipbumil.id', 'demo123');
      expect(loggedIn, isNotNull);
      final upgraded = (await database.users.select().get()).single;
      expect(upgraded.passwordSalt, isNotNull);
      final settingsColumns = await database
          .customSelect('PRAGMA table_info(app_settings)')
          .get();
      expect(
        settingsColumns.map((row) => row.read<String>('name')),
        containsAll([
          'created_at',
          'deleted_at',
          'created_by',
          'remote_id',
          'sync_status',
          'local_version',
          'server_version',
          'last_synced_at',
          'sync_error',
          'is_deleted',
          'operation_id',
        ]),
      );
      final userColumns = await database
          .customSelect('PRAGMA table_info(users)')
          .get();
      expect(
        userColumns.map((row) => row.read<String>('name')),
        containsAll([
          'remote_id',
          'sync_status',
          'local_version',
          'server_version',
          'last_synced_at',
          'sync_error',
          'is_deleted',
          'operation_id',
        ]),
      );
    },
  );

  test('migrasi schema 5 ke 19 menambah metadata sinkronisasi', () async {
    final executor = NativeDatabase.memory(
      setup: (raw) {
        raw.execute('''CREATE TABLE pregnancy_assignments (
          id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
          pregnancy_id INTEGER NOT NULL,
          midwife_id INTEGER NOT NULL,
          assigned_at INTEGER NOT NULL DEFAULT (unixepoch()),
          ended_at INTEGER NULL,
          status TEXT NOT NULL DEFAULT 'AKTIF',
          created_by INTEGER NULL,
          updated_by INTEGER NULL,
          updated_at INTEGER NULL,
          version INTEGER NOT NULL DEFAULT 1
        )''');
        raw.execute('''CREATE TABLE app_settings (
          id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
          key TEXT NOT NULL UNIQUE,
          value TEXT NOT NULL,
          value_type TEXT NOT NULL DEFAULT 'STRING',
          updated_at INTEGER NOT NULL DEFAULT (unixepoch()),
          updated_by INTEGER NULL,
          version INTEGER NOT NULL DEFAULT 1
        )''');
        raw.execute('PRAGMA user_version = 5');
      },
    );
    final database = AppDatabase.forTesting(executor);
    addTearDown(database.close);

    final assignmentColumns = await database
        .customSelect('PRAGMA table_info(pregnancy_assignments)')
        .get();
    expect(
      assignmentColumns.map((row) => row.read<String>('name')),
      containsAll([
        'deleted_at',
        'remote_id',
        'sync_status',
        'local_version',
        'server_version',
        'last_synced_at',
        'sync_error',
        'is_deleted',
        'operation_id',
      ]),
    );
    final settingColumns = await database
        .customSelect('PRAGMA table_info(app_settings)')
        .get();
    expect(
      settingColumns.map((row) => row.read<String>('name')),
      containsAll([
        'created_at',
        'deleted_at',
        'created_by',
        'remote_id',
        'sync_status',
        'local_version',
        'server_version',
        'last_synced_at',
        'sync_error',
        'is_deleted',
        'operation_id',
      ]),
    );
  });

  test('migrasi schema 9 ke 19 membackfill versi, waktu, dan tombstone', () async {
    final executor = NativeDatabase.memory(
      setup: (raw) {
        raw.execute('''CREATE TABLE articles (
          id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
          title TEXT NOT NULL,
          summary TEXT NOT NULL,
          content TEXT NOT NULL,
          trimester TEXT NOT NULL,
          author TEXT NOT NULL,
          published_at INTEGER NOT NULL,
          remote_id TEXT NULL,
          sync_status TEXT NOT NULL DEFAULT 'PENDING',
          local_version INTEGER NOT NULL DEFAULT 1
          ,deleted_at INTEGER NULL
        )''');
        raw.execute('''CREATE TABLE remote_identities (
          id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
          entity_type TEXT NOT NULL,
          local_id INTEGER NOT NULL,
          entity_key TEXT NOT NULL,
          server_version INTEGER NOT NULL DEFAULT 0,
          updated_at INTEGER NOT NULL DEFAULT (unixepoch())
        )''');
        raw.execute(
          "INSERT INTO articles(title,summary,content,trimester,author,published_at) "
          "VALUES ('A','R','I','SEMUA','Admin',0)",
        );
        raw.execute(
          "INSERT INTO remote_identities(entity_type,local_id,entity_key,server_version) "
          "VALUES ('article',1,'article:123e4567-e89b-42d3-a456-426614174000',6)",
        );
        raw.execute('PRAGMA user_version = 9');
      },
    );
    final database = AppDatabase.forTesting(executor);
    addTearDown(database.close);

    final row = await database
        .customSelect(
          'SELECT server_version, last_synced_at, is_deleted FROM articles WHERE id = 1',
        )
        .getSingle();
    expect(row.read<int>('server_version'), 6);
    expect(row.data['last_synced_at'], isNotNull);
    expect(row.read<int>('is_deleted'), 0);
  });

  test('migrasi schema 12 membackfill isDeleted dari deletedAt', () async {
    final executor = NativeDatabase.memory(
      setup: (raw) {
        raw.execute('''CREATE TABLE articles (
          id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
          title TEXT NOT NULL,
          deleted_at INTEGER NULL,
          remote_id TEXT NULL,
          sync_status TEXT NOT NULL DEFAULT 'PENDING',
          local_version INTEGER NOT NULL DEFAULT 1,
          server_version INTEGER NOT NULL DEFAULT 0,
          last_synced_at INTEGER NULL,
          sync_error TEXT NULL
        )''');
        raw.execute(
          "INSERT INTO articles(title, deleted_at) VALUES ('Dihapus', 1)",
        );
        raw.execute('PRAGMA user_version = 12');
      },
    );
    final database = AppDatabase.forTesting(executor);
    addTearDown(database.close);

    final row = await database
        .customSelect('SELECT is_deleted FROM articles WHERE id = 1')
        .getSingle();
    expect(row.read<int>('is_deleted'), 1);
  });

  test('migrasi schema 13 membackfill operationId dari outbox aktif', () async {
    const operationId = '123e4567-e89b-42d3-a456-426614174099';
    final executor = NativeDatabase.memory(
      setup: (raw) {
        raw.execute('''CREATE TABLE articles (
          id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
          title TEXT NOT NULL,
          sync_status TEXT NOT NULL DEFAULT 'PENDING'
        )''');
        raw.execute('''CREATE TABLE remote_identities (
          id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
          entity_type TEXT NOT NULL,
          local_id INTEGER NOT NULL,
          entity_key TEXT NOT NULL,
          server_version INTEGER NOT NULL DEFAULT 0
        )''');
        raw.execute('''CREATE TABLE sync_queue (
          id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
          operation_id TEXT NOT NULL,
          entity_type TEXT NOT NULL,
          entity_key TEXT NOT NULL,
          status TEXT NOT NULL,
          created_at INTEGER NOT NULL
        )''');
        raw.execute("INSERT INTO articles(title) VALUES ('Pending')");
        raw.execute(
          "INSERT INTO remote_identities(entity_type,local_id,entity_key) "
          "VALUES ('article',1,'article:123e4567-e89b-42d3-a456-426614174000')",
        );
        raw.execute(
          "INSERT INTO sync_queue(operation_id,entity_type,entity_key,status,created_at) "
          "VALUES ('$operationId','article','article:123e4567-e89b-42d3-a456-426614174000','PENDING',1)",
        );
        raw.execute('PRAGMA user_version = 13');
      },
    );
    final database = AppDatabase.forTesting(executor);
    addTearDown(database.close);

    final row = await database
        .customSelect(
          'SELECT operation_id, sync_status FROM articles WHERE id = 1',
        )
        .getSingle();
    expect(row.read<String>('operation_id'), operationId);
    expect(row.read<String>('sync_status'), 'PENDING_CREATE');
  });

  test('migrasi schema 14 membedakan data lokal dari outbox pending', () async {
    final executor = NativeDatabase.memory(
      setup: (raw) {
        raw.execute('''CREATE TABLE articles (
          id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
          title TEXT NOT NULL,
          sync_status TEXT NOT NULL DEFAULT 'PENDING',
          operation_id TEXT NULL
        )''');
        raw.execute("INSERT INTO articles(title) VALUES ('Lokal lama')");
        raw.execute('PRAGMA user_version = 14');
      },
    );
    final database = AppDatabase.forTesting(executor);
    addTearDown(database.close);

    expect(
      (await database
              .customSelect('SELECT sync_status FROM articles WHERE id = 1')
              .getSingle())
          .read<String>('sync_status'),
      'LOCAL_ONLY',
    );
    await database.customStatement(
      "INSERT INTO articles(title) VALUES ('Lokal baru')",
    );
    expect(
      (await database
              .customSelect('SELECT sync_status FROM articles WHERE id = 2')
              .getSingle())
          .read<String>('sync_status'),
      'LOCAL_ONLY',
    );
  });

  test('migrasi schema 16 menandai UPSERT tersinkron sebagai pending update', () async {
    final executor = NativeDatabase.memory(
      setup: (raw) {
        raw.execute('''CREATE TABLE articles (
          id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
          title TEXT NOT NULL,
          sync_status TEXT NOT NULL DEFAULT 'LOCAL_ONLY'
        )''');
        raw.execute('''CREATE TABLE remote_identities (
          id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
          entity_type TEXT NOT NULL,
          local_id INTEGER NOT NULL,
          entity_key TEXT NOT NULL,
          server_version INTEGER NOT NULL DEFAULT 0
        )''');
        raw.execute('''CREATE TABLE sync_queue (
          id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
          entity_type TEXT NOT NULL,
          entity_key TEXT NOT NULL,
          operation TEXT NOT NULL,
          status TEXT NOT NULL
        )''');
        raw.execute(
          "INSERT INTO articles(title,sync_status) VALUES ('Update','PENDING')",
        );
        raw.execute(
          "INSERT INTO remote_identities(entity_type,local_id,entity_key,server_version) "
          "VALUES ('article',1,'article:123e4567-e89b-42d3-a456-426614174000',3)",
        );
        raw.execute(
          "INSERT INTO sync_queue(entity_type,entity_key,operation,status) "
          "VALUES ('article','article:123e4567-e89b-42d3-a456-426614174000','UPSERT','PENDING')",
        );
        raw.execute('PRAGMA user_version = 16');
      },
    );
    final database = AppDatabase.forTesting(executor);
    addTearDown(database.close);

    final status =
        (await database
                .customSelect('SELECT sync_status FROM articles WHERE id = 1')
                .getSingle())
            .read<String>('sync_status');
    expect(status, 'PENDING_UPDATE');
  });

  test('migrasi schema 17 menandai operasi DELETE sebagai pending delete', () async {
    final executor = NativeDatabase.memory(
      setup: (raw) {
        raw.execute('''CREATE TABLE articles (
          id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
          title TEXT NOT NULL,
          sync_status TEXT NOT NULL DEFAULT 'LOCAL_ONLY'
        )''');
        raw.execute('''CREATE TABLE remote_identities (
          id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
          entity_type TEXT NOT NULL,
          local_id INTEGER NOT NULL,
          entity_key TEXT NOT NULL
        )''');
        raw.execute('''CREATE TABLE sync_queue (
          id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
          entity_type TEXT NOT NULL,
          entity_key TEXT NOT NULL,
          operation TEXT NOT NULL,
          status TEXT NOT NULL
        )''');
        raw.execute(
          "INSERT INTO articles(title,sync_status) VALUES ('Hapus','PENDING_UPDATE')",
        );
        raw.execute(
          "INSERT INTO remote_identities(entity_type,local_id,entity_key) "
          "VALUES ('article',1,'article:123e4567-e89b-42d3-a456-426614174000')",
        );
        raw.execute(
          "INSERT INTO sync_queue(entity_type,entity_key,operation,status) "
          "VALUES ('article','article:123e4567-e89b-42d3-a456-426614174000','DELETE','PENDING')",
        );
        raw.execute('PRAGMA user_version = 17');
      },
    );
    final database = AppDatabase.forTesting(executor);
    addTearDown(database.close);

    final status =
        (await database
                .customSelect('SELECT sync_status FROM articles WHERE id = 1')
                .getSingle())
            .read<String>('sync_status');
    expect(status, 'PENDING_DELETE');
  });

  test('migrasi schema 18 mengubah status ERROR menjadi FAILED', () async {
    final executor = NativeDatabase.memory(
      setup: (raw) {
        raw.execute('''CREATE TABLE articles (
          id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
          title TEXT NOT NULL,
          sync_status TEXT NOT NULL DEFAULT 'LOCAL_ONLY'
        )''');
        raw.execute(
          "INSERT INTO articles(title,sync_status) VALUES ('Gagal','ERROR')",
        );
        raw.execute('PRAGMA user_version = 18');
      },
    );
    final database = AppDatabase.forTesting(executor);
    addTearDown(database.close);

    final status =
        (await database
                .customSelect('SELECT sync_status FROM articles WHERE id = 1')
                .getSingle())
            .read<String>('sync_status');
    expect(status, 'FAILED');
  });

  test(
    'migrasi schema 19 ke 20 mempertahankan assignment yang sudah berisi data',
    () async {
      final executor = NativeDatabase.memory(
        setup: (raw) {
          raw.execute('''CREATE TABLE pregnancy_assignments (
            id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
            pregnancy_id INTEGER NOT NULL,
            midwife_id INTEGER NOT NULL,
            assigned_at INTEGER NOT NULL DEFAULT (unixepoch()),
            ended_at INTEGER NULL,
            status TEXT NOT NULL DEFAULT 'AKTIF',
            deleted_at INTEGER NULL,
            created_by INTEGER NULL,
            updated_by INTEGER NULL,
            updated_at INTEGER NULL,
            version INTEGER NOT NULL DEFAULT 1,
            remote_id TEXT NULL,
            sync_status TEXT NOT NULL DEFAULT 'SYNCED',
            local_version INTEGER NOT NULL DEFAULT 1,
            server_version INTEGER NOT NULL DEFAULT 1,
            last_synced_at INTEGER NULL,
            sync_error TEXT NULL,
            is_deleted INTEGER NOT NULL DEFAULT 0,
            operation_id TEXT NULL
          )''');
          raw.execute(
            'INSERT INTO pregnancy_assignments('
            'pregnancy_id,midwife_id,assigned_at,status'
            ") VALUES (1,2,1700000000,'AKTIF')",
          );
          raw.execute('PRAGMA user_version = 19');
        },
      );
      final database = AppDatabase.forTesting(executor);
      addTearDown(database.close);

      final row = await database
          .customSelect(
            'SELECT pregnancy_id, midwife_id, created_at '
            'FROM pregnancy_assignments WHERE id = 1',
          )
          .getSingle();
      expect(row.read<int>('pregnancy_id'), 1);
      expect(row.read<int>('midwife_id'), 2);
      expect(row.data['created_at'], isNotNull);
    },
  );
}

const _schemaV2 = [
  '''CREATE TABLE users (
    id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
    name TEXT NOT NULL,
    email TEXT NOT NULL UNIQUE,
    password_hash TEXT NOT NULL,
    role TEXT NOT NULL,
    village TEXT NOT NULL DEFAULT 'Desa Wabula'
  )''',
  '''CREATE TABLE pregnancies (
    id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
    mother_id INTEGER NOT NULL UNIQUE REFERENCES users(id),
    due_date INTEGER NOT NULL,
    gestational_weeks INTEGER NOT NULL,
    risk_level TEXT NOT NULL DEFAULT 'Belum dinilai',
    status TEXT NOT NULL DEFAULT 'Aktif'
  )''',
  '''CREATE TABLE appointments (
    id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
    mother_id INTEGER NOT NULL REFERENCES users(id),
    midwife_id INTEGER NOT NULL REFERENCES users(id),
    requested_at INTEGER NOT NULL,
    purpose TEXT NOT NULL,
    status TEXT NOT NULL DEFAULT 'Menunggu',
    created_at INTEGER NOT NULL DEFAULT (unixepoch())
  )''',
  '''CREATE TABLE checkups (
    id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
    mother_id INTEGER NOT NULL REFERENCES users(id),
    midwife_id INTEGER NOT NULL REFERENCES users(id),
    checked_at INTEGER NOT NULL,
    gestational_weeks INTEGER NOT NULL,
    status TEXT NOT NULL DEFAULT 'Tercatat',
    notes TEXT NULL
  )''',
  '''CREATE TABLE articles (
    id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
    title TEXT NOT NULL,
    summary TEXT NOT NULL,
    content TEXT NOT NULL,
    trimester TEXT NOT NULL,
    author TEXT NOT NULL,
    published_at INTEGER NOT NULL
  )''',
  '''CREATE TABLE notifications (
    id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
    user_id INTEGER NOT NULL REFERENCES users(id),
    title TEXT NOT NULL,
    message TEXT NOT NULL,
    created_at INTEGER NOT NULL DEFAULT (unixepoch()),
    is_read INTEGER NOT NULL DEFAULT 0 CHECK (is_read IN (0, 1))
  )''',
  '''CREATE TABLE messages (
    id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
    sender_id INTEGER NOT NULL REFERENCES users(id),
    receiver_id INTEGER NOT NULL REFERENCES users(id),
    body TEXT NOT NULL,
    sent_at INTEGER NOT NULL DEFAULT (unixepoch())
  )''',
  '''CREATE TABLE activity_logs (
    id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
    actor_name TEXT NOT NULL,
    actor_role TEXT NOT NULL,
    category TEXT NOT NULL,
    action TEXT NOT NULL,
    description TEXT NOT NULL,
    occurred_at INTEGER NOT NULL DEFAULT (unixepoch())
  )''',
];
