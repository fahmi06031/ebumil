import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:sqlite3/sqlite3.dart';
import 'auth.dart';

class ServerDatabase {
  ServerDatabase(String path) : db = sqlite3.open(path) {
    db.execute('PRAGMA journal_mode=WAL');
    db.execute('PRAGMA foreign_keys=ON');
    _migrate();
    _seed();
  }

  final Database db;
  void _migrate() {
    db.execute('''
      CREATE TABLE IF NOT EXISTS users (
        email TEXT PRIMARY KEY COLLATE NOCASE, name TEXT NOT NULL,
        role TEXT NOT NULL, password_hash TEXT NOT NULL, password_salt TEXT NOT NULL,
        password_algorithm TEXT NOT NULL DEFAULT 'PBKDF2_SHA256',
        is_active INTEGER NOT NULL DEFAULT 1, created_at TEXT NOT NULL,
        failed_attempts INTEGER NOT NULL DEFAULT 0, locked_until TEXT
      );
      CREATE TABLE IF NOT EXISTS refresh_sessions (
        token_hash TEXT PRIMARY KEY, email TEXT NOT NULL REFERENCES users(email),
        expires_at TEXT NOT NULL, revoked_at TEXT, device_id TEXT NOT NULL
      );
      CREATE TABLE IF NOT EXISTS records (
        entity_type TEXT NOT NULL, entity_key TEXT NOT NULL, payload TEXT NOT NULL,
        version INTEGER NOT NULL, owner_email TEXT, updated_by TEXT NOT NULL,
        updated_at TEXT NOT NULL, deleted_at TEXT,
        PRIMARY KEY(entity_type, entity_key)
      );
      CREATE TABLE IF NOT EXISTS changes (
        cursor INTEGER PRIMARY KEY AUTOINCREMENT, entity_type TEXT NOT NULL,
        entity_key TEXT NOT NULL, payload TEXT NOT NULL, version INTEGER NOT NULL,
        owner_email TEXT, updated_by TEXT NOT NULL, updated_at TEXT NOT NULL,
        deleted_at TEXT
      );
      CREATE INDEX IF NOT EXISTS idx_changes_cursor ON changes(cursor);
      CREATE INDEX IF NOT EXISTS idx_records_owner ON records(owner_email, entity_type);
      CREATE TABLE IF NOT EXISTS audit_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT, actor_email TEXT NOT NULL,
        actor_role TEXT NOT NULL, action TEXT NOT NULL, entity_type TEXT,
        entity_key TEXT, detail TEXT NOT NULL, occurred_at TEXT NOT NULL
      );
      CREATE TABLE IF NOT EXISTS processed_operations (
        operation_id TEXT PRIMARY KEY, result TEXT NOT NULL, processed_at TEXT NOT NULL
      );
    ''');
    final userColumns = db
        .select('PRAGMA table_info(users)')
        .map((r) => r['name'])
        .toSet();
    if (!userColumns.contains('password_algorithm')) {
      db.execute(
        "ALTER TABLE users ADD COLUMN password_algorithm TEXT NOT NULL DEFAULT 'LEGACY_SHA256_ROUNDS'",
      );
    }
  }

  void _seed() {
    if (db.select('SELECT COUNT(*) AS c FROM users').first['c'] as int > 0) {
      return;
    }
    for (final user in const [
      ('admin@sipbumil.id', 'Admin Wabula', 'ADMIN', 'demo123'),
      ('bidan@sipbumil.id', 'Bidan Wa Ode', 'BIDAN', 'demo123'),
      ('ibu@sipbumil.id', 'Wa Ode Nuraini', 'IBU_HAMIL', 'demo123'),
    ]) {
      createUser(
        email: user.$1,
        name: user.$2,
        role: user.$3,
        password: user.$4,
      );
    }
  }

  bool createUser({
    required String email,
    required String name,
    required String role,
    required String password,
  }) {
    final salt = randomToken(18);
    db.execute(
      'INSERT OR IGNORE INTO users(email,name,role,password_hash,password_salt,password_algorithm,created_at) VALUES(?,?,?,?,?,?,?)',
      [
        email.toLowerCase(),
        name,
        role,
        hashPassword(password, salt),
        salt,
        'PBKDF2_SHA256',
        DateTime.now().toUtc().toIso8601String(),
      ],
    );
    return db.updatedRows > 0;
  }

  bool updateUser({
    required String currentEmail,
    required String email,
    required String name,
    required String role,
    String? password,
  }) {
    final found = db.select(
      'SELECT * FROM users WHERE email=? COLLATE NOCASE',
      [currentEmail],
    );
    if (found.isEmpty) return false;
    final salt = password == null
        ? found.first['password_salt'] as String
        : randomToken(18);
    final hash = password == null
        ? found.first['password_hash'] as String
        : hashPassword(password, salt);
    final algorithm = password == null
        ? found.first['password_algorithm'] as String
        : 'PBKDF2_SHA256';
    db.execute('DELETE FROM refresh_sessions WHERE email=?', [currentEmail]);
    db.execute(
      'UPDATE users SET email=?,name=?,role=?,password_hash=?,password_salt=?,password_algorithm=? WHERE email=?',
      [email.toLowerCase(), name, role, hash, salt, algorithm, currentEmail],
    );
    return db.updatedRows > 0;
  }

  bool deactivateUser(String email) {
    db.execute('UPDATE users SET is_active=0 WHERE email=? COLLATE NOCASE', [
      email,
    ]);
    return db.updatedRows > 0;
  }

  bool updateOwnName(String email, String name) {
    db.execute(
      'UPDATE users SET name=? WHERE email=? COLLATE NOCASE AND is_active=1',
      [name, email],
    );
    if (db.updatedRows == 0) return false;
    publishUserRecord(email);
    return true;
  }

  bool changeOwnPassword(
    String email,
    String currentPassword,
    String newPassword,
  ) {
    final user = authenticate(email, currentPassword);
    if (user == null) return false;
    final salt = randomToken(18);
    db.execute(
      "UPDATE users SET password_hash=?,password_salt=?,password_algorithm='PBKDF2_SHA256',failed_attempts=0,locked_until=NULL WHERE email=? COLLATE NOCASE AND is_active=1",
      [hashPassword(newPassword, salt), salt, email],
    );
    if (db.updatedRows == 0) return false;
    db.execute('DELETE FROM refresh_sessions WHERE email=? COLLATE NOCASE', [
      email,
    ]);
    return true;
  }

  void publishUserRecord(String email) {
    final rows = db.select(
      'SELECT name,email,role,is_active FROM users WHERE email=? COLLATE NOCASE',
      [email],
    );
    if (rows.isEmpty) return;
    final user = rows.first;
    final now = DateTime.now().toUtc().toIso8601String();
    final payload = jsonEncode({
      'name': user['name'],
      'email': user['email'],
      'role': user['role'],
      'isActive': user['is_active'] == 1,
      'village': 'Desa Wabula',
    });
    final existing = db.select(
      'SELECT version FROM records WHERE entity_type=? AND entity_key=?',
      ['user', 'user:${user['email']}'],
    );
    final version = existing.isEmpty
        ? 1
        : (existing.first['version'] as int) + 1;
    db.execute(
      'INSERT OR REPLACE INTO records(entity_type,entity_key,payload,version,owner_email,updated_by,updated_at,deleted_at) VALUES(?,?,?,?,?,?,?,NULL)',
      [
        'user',
        'user:${user['email']}',
        payload,
        version,
        user['email'],
        user['email'],
        now,
      ],
    );
    db.execute(
      'INSERT INTO changes(entity_type,entity_key,payload,version,owner_email,updated_by,updated_at) VALUES(?,?,?,?,?,?,?)',
      [
        'user',
        'user:${user['email']}',
        payload,
        version,
        user['email'],
        user['email'],
        now,
      ],
    );
  }

  Map<String, Object?>? authenticate(String email, String password) {
    final rows = db.select(
      'SELECT * FROM users WHERE email=? COLLATE NOCASE AND is_active=1',
      [email],
    );
    if (rows.isEmpty) return null;
    final user = rows.first;
    final locked = DateTime.tryParse(user['locked_until'] as String? ?? '');
    if (locked != null && locked.isAfter(DateTime.now().toUtc())) return null;
    final algorithm =
        user['password_algorithm'] as String? ?? 'LEGACY_SHA256_ROUNDS';
    final calculated = algorithm == 'PBKDF2_SHA256'
        ? hashPassword(password, user['password_salt'] as String)
        : legacyPasswordHash(password, user['password_salt'] as String);
    final valid = constantTimeEquals(
      calculated,
      user['password_hash'] as String,
    );
    if (!valid) {
      final attempts = (user['failed_attempts'] as int) + 1;
      final lock = attempts >= 5
          ? DateTime.now()
                .toUtc()
                .add(const Duration(minutes: 15))
                .toIso8601String()
          : null;
      db.execute(
        'UPDATE users SET failed_attempts=?, locked_until=? WHERE email=?',
        [attempts >= 5 ? 0 : attempts, lock, email],
      );
      return null;
    }
    db.execute(
      'UPDATE users SET failed_attempts=0, locked_until=NULL WHERE email=?',
      [email],
    );
    if (algorithm != 'PBKDF2_SHA256') {
      final salt = randomToken(18);
      db.execute(
        "UPDATE users SET password_hash=?,password_salt=?,password_algorithm='PBKDF2_SHA256' WHERE email=?",
        [hashPassword(password, salt), salt, email],
      );
    }
    return Map<String, Object?>.from(user);
  }

  String createRefreshSession(String email, String deviceId) {
    final token = randomToken(48);
    final hash = sha256.convert(utf8.encode(token)).toString();
    db.execute('INSERT INTO refresh_sessions VALUES(?,?,?,?,?)', [
      hash,
      email,
      DateTime.now().toUtc().add(const Duration(days: 30)).toIso8601String(),
      null,
      deviceId,
    ]);
    return token;
  }

  Map<String, Object?>? consumeRefresh(String token, String deviceId) {
    final hash = sha256.convert(utf8.encode(token)).toString();
    final rows = db.select(
      '''SELECT u.* FROM refresh_sessions s JOIN users u ON u.email=s.email
      WHERE s.token_hash=? AND s.device_id=? AND s.revoked_at IS NULL AND s.expires_at>? AND u.is_active=1''',
      [hash, deviceId, DateTime.now().toUtc().toIso8601String()],
    );
    return rows.isEmpty ? null : Map<String, Object?>.from(rows.first);
  }

  List<Map<String, Object?>> push({
    required String actorEmail,
    required String actorRole,
    required List<dynamic> operations,
  }) {
    final results = <Map<String, Object?>>[];
    db.execute('BEGIN IMMEDIATE');
    try {
      for (final raw in operations.take(200)) {
        final op = Map<String, dynamic>.from(raw as Map);
        final operationId = op['operationId']?.toString() ?? '';
        final already = db.select(
          'SELECT result FROM processed_operations WHERE operation_id=?',
          [operationId],
        );
        if (already.isNotEmpty) {
          results.add(
            Map<String, Object?>.from(
              jsonDecode(already.first['result'] as String) as Map,
            ),
          );
          continue;
        }
        final type = op['entityType'] as String? ?? '';
        final key = op['entityKey'] as String? ?? '';
        final payload = Map<String, dynamic>.from(
          op['payload'] as Map? ?? const {},
        );
        final owner = (op['ownerEmail'] as String?)?.toLowerCase();
        if (!_allowedWrite(actorEmail, actorRole, type, owner, payload) ||
            type.isEmpty ||
            key.isEmpty) {
          final result = <String, Object?>{
            'operationId': op['operationId'],
            'status': 'FORBIDDEN',
          };
          results.add(result);
          _rememberOperation(operationId, result);
          continue;
        }
        final existing = db.select(
          'SELECT version,payload FROM records WHERE entity_type=? AND entity_key=?',
          [type, key],
        );
        final serverVersion = existing.isEmpty
            ? 0
            : existing.first['version'] as int;
        final baseVersion = (op['baseVersion'] as num?)?.toInt() ?? 0;
        if (existing.isNotEmpty && baseVersion != serverVersion) {
          results.add({
            'operationId': op['operationId'],
            'status': 'CONFLICT',
            'serverVersion': serverVersion,
            'serverPayload': jsonDecode(existing.first['payload'] as String),
          });
          continue;
        }
        final version = serverVersion + 1;
        final now = DateTime.now().toUtc().toIso8601String();
        final deleted = op['operation'] == 'DELETE' ? now : null;
        final serverPayload = Map<String, dynamic>.from(payload);
        if (type == 'message') {
          serverPayload['sentAt'] = existing.isEmpty
              ? now
              : (jsonDecode(existing.first['payload'] as String)
                        as Map<String, dynamic>)['sentAt'] ??
                    now;
          if (serverPayload['status'] == 'QUEUED') {
            serverPayload['status'] = 'SENT';
          }
        }
        final encoded = jsonEncode(serverPayload);
        db.execute(
          '''INSERT INTO records(entity_type,entity_key,payload,version,owner_email,updated_by,updated_at,deleted_at)
          VALUES(?,?,?,?,?,?,?,?) ON CONFLICT(entity_type,entity_key) DO UPDATE SET payload=excluded.payload,
          version=excluded.version,owner_email=excluded.owner_email,updated_by=excluded.updated_by,
          updated_at=excluded.updated_at,deleted_at=excluded.deleted_at''',
          [type, key, encoded, version, owner, actorEmail, now, deleted],
        );
        db.execute(
          'INSERT INTO changes(entity_type,entity_key,payload,version,owner_email,updated_by,updated_at,deleted_at) VALUES(?,?,?,?,?,?,?,?)',
          [type, key, encoded, version, owner, actorEmail, now, deleted],
        );
        audit(
          actorEmail,
          actorRole,
          op['operation'] as String? ?? 'UPSERT',
          type,
          key,
          'Sinkronisasi data perangkat.',
        );
        final result = <String, Object?>{
          'operationId': op['operationId'],
          'status': 'APPLIED',
          'serverVersion': version,
          'serverPayload': serverPayload,
        };
        results.add(result);
        _rememberOperation(operationId, result);
      }
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
    return results;
  }

  void _rememberOperation(String operationId, Map<String, Object?> result) {
    if (operationId.isEmpty) return;
    db.execute('INSERT OR IGNORE INTO processed_operations VALUES(?,?,?)', [
      operationId,
      jsonEncode(result),
      DateTime.now().toUtc().toIso8601String(),
    ]);
  }

  bool canChat(String sender, String receiver) {
    final rows = db.select(
      'SELECT email,role FROM users WHERE is_active=1 AND email IN (?,?)',
      [sender, receiver],
    );
    if (rows.length != 2) return false;
    final roles = rows.map((r) => r['role'] as String).toSet();
    return roles.contains('IBU_HAMIL') && roles.contains('BIDAN');
  }

  Map<String, Object?> pull({
    required String email,
    required String role,
    required int cursor,
  }) {
    final rows = db.select(
      'SELECT * FROM changes WHERE cursor>? ORDER BY cursor LIMIT 500',
      [cursor],
    );
    final visible = rows
        .where(
          (r) => _allowedRead(
            email,
            role,
            r['entity_type'] as String,
            r['owner_email'] as String?,
            Map<String, dynamic>.from(
              jsonDecode(r['payload'] as String) as Map,
            ),
          ),
        )
        .map(
          (r) => {
            'cursor': r['cursor'],
            'entityType': r['entity_type'],
            'entityKey': r['entity_key'],
            'payload': jsonDecode(r['payload'] as String),
            'version': r['version'],
            'ownerEmail': r['owner_email'],
            'updatedBy': r['updated_by'],
            'updatedAt': r['updated_at'],
            'deletedAt': r['deleted_at'],
          },
        )
        .toList();
    final latest = rows.isEmpty ? cursor : rows.last['cursor'] as int;
    return {
      'cursor': latest,
      'hasMore': rows.length == 500,
      'changes': visible,
    };
  }

  bool _allowedRead(
    String email,
    String role,
    String type,
    String? owner,
    Map<String, dynamic> payload,
  ) =>
      (role == 'ADMIN' && !{'message', 'thread'}.contains(type)) ||
      type == 'article' ||
      (role == 'BIDAN' && type == 'user') ||
      owner?.toLowerCase() == email.toLowerCase() ||
      payload['senderEmail']?.toString().toLowerCase() == email.toLowerCase() ||
      payload['receiverEmail']?.toString().toLowerCase() ==
          email.toLowerCase() ||
      payload['midwifeEmail']?.toString().toLowerCase() == email.toLowerCase();

  bool _allowedWrite(
    String email,
    String role,
    String type,
    String? owner,
    Map<String, dynamic> payload,
  ) {
    if (type == 'activity') return false;
    if (role == 'ADMIN') {
      return {'article', 'user', 'assignment', 'setting'}.contains(type);
    }
    if (type == 'article') return false;
    if (type == 'user') {
      return owner?.toLowerCase() == email.toLowerCase() &&
          payload['email']?.toString().toLowerCase() == email.toLowerCase() &&
          payload['role'] == role;
    }
    if (type == 'message' &&
        (payload['senderEmail']?.toString().toLowerCase() !=
                email.toLowerCase() ||
            !canChat(
              email,
              payload['receiverEmail']?.toString().toLowerCase() ?? '',
            ))) {
      return false;
    }
    if (role == 'IBU_HAMIL') {
      return owner?.toLowerCase() == email.toLowerCase() &&
          !{'checkup', 'referral'}.contains(type);
    }
    return role == 'BIDAN' &&
        (payload['midwifeEmail']?.toString().toLowerCase() ==
                email.toLowerCase() ||
            payload['senderEmail']?.toString().toLowerCase() ==
                email.toLowerCase());
  }

  void audit(
    String email,
    String role,
    String action,
    String? type,
    String? key,
    String detail,
  ) {
    db.execute(
      'INSERT INTO audit_logs(actor_email,actor_role,action,entity_type,entity_key,detail,occurred_at) VALUES(?,?,?,?,?,?,?)',
      [
        email,
        role,
        action,
        type,
        key,
        detail,
        DateTime.now().toUtc().toIso8601String(),
      ],
    );
  }

  List<Map<String, Object?>> auditLogs() => db
      .select('SELECT * FROM audit_logs ORDER BY id DESC LIMIT 1000')
      .map(Map<String, Object?>.from)
      .toList();
  void close() => db.close();
}
