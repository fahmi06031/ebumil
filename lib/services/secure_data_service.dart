import 'dart:convert';
import 'package:crypto/crypto.dart' as crypto;
import 'package:cryptography/cryptography.dart';
import 'package:drift/drift.dart';
import 'package:file_picker/file_picker.dart';
import 'package:file_saver/file_saver.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../data/app_database.dart';
import '../data/app_repository.dart';

class SecureDataService {
  SecureDataService(this.repository, {int backupIterations = 150000})
    : _iterations = backupIterations,
      _kdf = Pbkdf2(
        macAlgorithm: Hmac.sha256(),
        iterations: backupIterations,
        bits: 256,
      );

  final AppRepository repository;
  final _cipher = AesGcm.with256bits();
  final int _iterations;
  final Pbkdf2 _kdf;

  static const _tables = [
    'users',
    'sessions',
    'pregnancies',
    'pregnancy_assignments',
    'appointments',
    'appointment_slots',
    'appointment_events',
    'checkups',
    'articles',
    'notifications',
    'notification_preferences',
    'chat_threads',
    'messages',
    'anc_schedules',
    'referrals',
    'referral_events',
    'supplement_logs',
    'checklist_items',
    'follow_up_tasks',
    'postpartum_follow_ups',
    'activity_logs',
    'app_settings',
    'backup_histories',
  ];

  Future<Uint8List> createEncryptedBackup(User actor, String password) async {
    final envelope = await encodeEncryptedBackup(actor, password);
    final decoded = jsonDecode(utf8.decode(envelope)) as Map<String, dynamic>;
    final checksum = decoded['checksum'] as String;
    final name =
        'sip_bumil_backup_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}';
    await FileSaver.instance.saveFile(
      name: name,
      bytes: envelope,
      fileExtension: 'sipbackup',
      mimeType: MimeType.other,
    );
    await repository.addBackupHistory(
      actor: actor,
      fileName: '$name.sipbackup',
      operation: 'BACKUP',
      checksum: checksum,
      sizeBytes: envelope.length,
      status: 'BERHASIL',
    );
    return envelope;
  }

  Future<Uint8List> encodeEncryptedBackup(User actor, String password) async {
    _requireAdmin(actor);
    _validateBackupPassword(password);
    final tables = <String, Object>{};
    for (final table in _tables) {
      final rows = await repository.db
          .customSelect('SELECT * FROM "$table"')
          .get();
      tables[table] = rows.map((row) => row.data).toList();
    }
    final payload = utf8.encode(
      jsonEncode({
        'format': 'SIP_BUMIL_BACKUP',
        'schemaVersion': AppDatabase.currentSchemaVersion,
        'createdAt': DateTime.now().toUtc().toIso8601String(),
        'tables': tables,
      }),
    );
    final salt = _cipher.newNonce();
    final nonce = _cipher.newNonce();
    final key = await _kdf.deriveKey(
      secretKey: SecretKey(utf8.encode(password)),
      nonce: salt,
    );
    final box = await _cipher.encrypt(payload, secretKey: key, nonce: nonce);
    final checksum = crypto.sha256.convert(payload).toString();
    final envelope = Uint8List.fromList(
      utf8.encode(
        jsonEncode({
          'format': 'SIP_BUMIL_ENCRYPTED_BACKUP',
          'formatVersion': 1,
          'schemaVersion': AppDatabase.currentSchemaVersion,
          'kdf': 'PBKDF2-HMAC-SHA256',
          'iterations': _iterations,
          'cipher': 'AES-256-GCM',
          'salt': base64Encode(salt),
          'nonce': base64Encode(box.nonce),
          'cipherText': base64Encode(box.cipherText),
          'mac': base64Encode(box.mac.bytes),
          'checksum': checksum,
        }),
      ),
    );
    return envelope;
  }

  Future<void> restoreFromPicker(User actor, String password) async {
    _requireAdmin(actor);
    _validateBackupPassword(password);
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['sipbackup'],
      withData: true,
    );
    if (picked == null) return;
    final file = picked.files.single;
    final bytes = file.bytes;
    if (bytes == null) throw StateError('File backup tidak dapat dibaca.');
    await restoreEncryptedBackup(actor, bytes, password, fileName: file.name);
  }

  Future<void> restoreEncryptedBackup(
    User actor,
    Uint8List encrypted,
    String password, {
    String fileName = 'backup.sipbackup',
  }) async {
    _requireAdmin(actor);
    _validateBackupPassword(password);
    Map<String, dynamic> envelope;
    try {
      envelope = jsonDecode(utf8.decode(encrypted)) as Map<String, dynamic>;
    } catch (_) {
      throw const FormatException('Format file backup tidak valid.');
    }
    if (envelope['format'] != 'SIP_BUMIL_ENCRYPTED_BACKUP' ||
        envelope['formatVersion'] != 1 ||
        envelope['schemaVersion'] != AppDatabase.currentSchemaVersion) {
      throw const FormatException(
        'Versi backup tidak kompatibel dengan aplikasi.',
      );
    }
    try {
      final salt = base64Decode(envelope['salt'] as String);
      final iterations = envelope['iterations'] as int?;
      if (iterations == null || iterations < 1 || iterations > 1000000) {
        throw const FormatException('Parameter keamanan backup tidak valid.');
      }
      final restoreKdf = Pbkdf2(
        macAlgorithm: Hmac.sha256(),
        iterations: iterations,
        bits: 256,
      );
      final key = await restoreKdf.deriveKey(
        secretKey: SecretKey(utf8.encode(password)),
        nonce: salt,
      );
      final clear = await _cipher.decrypt(
        SecretBox(
          base64Decode(envelope['cipherText'] as String),
          nonce: base64Decode(envelope['nonce'] as String),
          mac: Mac(base64Decode(envelope['mac'] as String)),
        ),
        secretKey: key,
      );
      final checksum = crypto.sha256.convert(clear).toString();
      if (checksum != envelope['checksum']) {
        throw const FormatException('Integritas backup gagal diverifikasi.');
      }
      final payload = jsonDecode(utf8.decode(clear)) as Map<String, dynamic>;
      _validatePayload(payload);
      await _replaceDatabase(payload['tables'] as Map<String, dynamic>);
      await repository.addBackupHistory(
        actor: actor,
        fileName: fileName,
        operation: 'RESTORE',
        checksum: checksum,
        sizeBytes: encrypted.length,
        status: 'BERHASIL',
      );
    } on SecretBoxAuthenticationError {
      throw StateError('Kata sandi backup salah atau file telah berubah.');
    }
  }

  Future<void> _replaceDatabase(Map<String, dynamic> tables) async {
    final db = repository.db;
    await db.transaction(() async {
      // Foto adalah cache dari Storage, bukan bagian dari arsip JSON.
      await db.customStatement('DELETE FROM "profile_photos"');
      for (final table in _tables.reversed) {
        await db.customStatement('DELETE FROM "$table"');
      }
      for (final table in _tables) {
        final rows = (tables[table] as List<dynamic>)
            .cast<Map<String, dynamic>>();
        for (final row in rows) {
          if (row.isEmpty) continue;
          final columns = row.keys.toList();
          if (columns.any((column) => !RegExp(r'^[a-z_]+$').hasMatch(column))) {
            throw const FormatException('Nama kolom backup tidak valid.');
          }
          final quoted = columns.map((column) => '"$column"').join(',');
          final placeholders = List.filled(columns.length, '?').join(',');
          await db.customStatement(
            'INSERT INTO "$table" ($quoted) VALUES ($placeholders)',
            columns.map((column) => row[column]).toList(),
          );
        }
      }
    });
  }

  void _validatePayload(Map<String, dynamic> payload) {
    if (payload['format'] != 'SIP_BUMIL_BACKUP' ||
        payload['schemaVersion'] != AppDatabase.currentSchemaVersion ||
        payload['tables'] is! Map<String, dynamic>) {
      throw const FormatException('Isi backup tidak kompatibel.');
    }
    final tables = payload['tables'] as Map<String, dynamic>;
    if (!_tables.every((table) => tables[table] is List)) {
      throw const FormatException('Backup tidak lengkap.');
    }
  }

  Future<Uint8List> exportAccountJson(User actor) async {
    final data = <String, Object?>{
      'format': 'SIP_BUMIL_ACCOUNT_EXPORT',
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'user': {
        'name': actor.name,
        'email': _maskEmail(actor.email),
        'role': actor.role,
        'village': actor.village,
      },
      'pregnancies': actor.role == 'IBU_HAMIL'
          ? (await repository.db.pregnancies.select().get())
                .where((item) => item.motherId == actor.id)
                .map((item) => item.toJson())
                .toList()
          : <Object>[],
      'appointments': (await repository.appointmentsFor(
        actor,
      )).map((item) => item.toJson()).toList(),
      'checkups': (await repository.checkupsFor(
        actor,
      )).map((item) => item.toJson()).toList(),
      'anc':
          actor.role == 'ADMIN' ||
              actor.role == 'BIDAN' ||
              actor.role == 'IBU_HAMIL'
          ? (await repository.ancSchedulesFor(
              actor,
            )).map((item) => item.toJson()).toList()
          : <Object>[],
      'referrals': (await repository.referralsFor(
        actor,
      )).map((item) => item.toJson()).toList(),
    };
    final bytes = Uint8List.fromList(
      const JsonEncoder.withIndent('  ').convert(data).codeUnits,
    );
    final name = 'data_akun_${DateFormat('yyyyMMdd').format(DateTime.now())}';
    await FileSaver.instance.saveFile(
      name: name,
      bytes: bytes,
      fileExtension: 'json',
      mimeType: MimeType.json,
    );
    await repository.recordActivity(
      actor: actor,
      category: 'Data',
      action: 'Ekspor akun',
      description: 'Mengekspor salinan data akun ke JSON.',
    );
    return bytes;
  }

  Future<Uint8List> exportReportCsv(User actor) async {
    final report = await repository.reportSummary(actor);
    final rows = <List<String>>[
      ['Indikator', 'Nilai'],
      ...report.entries.map((entry) => [entry.key, jsonEncode(entry.value)]),
    ];
    final csv = rows
        .map(
          (row) =>
              row.map((cell) => '"${cell.replaceAll('"', '""')}"').join(','),
        )
        .join('\r\n');
    final bytes = Uint8List.fromList(utf8.encode('\uFEFF$csv'));
    await FileSaver.instance.saveFile(
      name:
          'laporan_sip_bumil_${DateFormat('yyyyMMdd').format(DateTime.now())}',
      bytes: bytes,
      fileExtension: 'csv',
      mimeType: MimeType.csv,
    );
    await repository.recordActivity(
      actor: actor,
      category: 'Data',
      action: 'Ekspor CSV',
      description: 'Mengekspor laporan agregat ke CSV.',
    );
    return bytes;
  }

  Future<Uint8List> exportReportPdf(User actor) async {
    final report = await repository.reportSummary(actor);
    final document = pw.Document(
      title: 'Laporan SIP BUMIL Wabula',
      author: actor.name,
    );
    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        build: (_) => [
          pw.Text(
            'Laporan SIP BUMIL Wabula',
            style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 6),
          pw.Text(
            'Dibuat ${DateFormat('dd MMMM yyyy, HH:mm', 'id_ID').format(DateTime.now())}',
          ),
          pw.Text('Pelaksana ekspor: ${actor.name} (${actor.role})'),
          pw.SizedBox(height: 18),
          pw.TableHelper.fromTextArray(
            headers: const ['Indikator', 'Nilai'],
            data: report.entries
                .map((entry) => [entry.key, jsonEncode(entry.value)])
                .toList(),
            headerDecoration: const pw.BoxDecoration(
              color: PdfColors.deepPurple100,
            ),
          ),
          pw.SizedBox(height: 18),
          pw.Text(
            'Laporan berasal dari database SQLite lokal. Data risiko merupakan input bidan dan bukan hasil diagnosis otomatis.',
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
          ),
        ],
      ),
    );
    final bytes = await document.save();
    await FileSaver.instance.saveFile(
      name:
          'laporan_sip_bumil_${DateFormat('yyyyMMdd').format(DateTime.now())}',
      bytes: bytes,
      fileExtension: 'pdf',
      mimeType: MimeType.pdf,
    );
    await repository.recordActivity(
      actor: actor,
      category: 'Data',
      action: 'Ekspor PDF',
      description: 'Mengekspor laporan agregat ke PDF.',
    );
    return bytes;
  }

  Future<Uint8List> exportReferralPdf(User actor, Referral referral) async {
    if (actor.role == 'IBU_HAMIL' && referral.motherId != actor.id) {
      throw StateError('Akses rujukan ditolak.');
    }
    if (actor.role == 'BIDAN' && referral.midwifeId != actor.id) {
      throw StateError('Akses rujukan ditolak.');
    }
    final document = pw.Document(title: 'Ringkasan Rujukan SIP BUMIL');
    document.addPage(
      pw.Page(
        build: (_) => pw.Padding(
          padding: const pw.EdgeInsets.all(32),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'Ringkasan Rujukan SIP BUMIL',
                style: pw.TextStyle(
                  fontSize: 19,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 18),
              _pdfField(
                'Tanggal',
                DateFormat('dd MMMM yyyy', 'id_ID').format(referral.referredAt),
              ),
              _pdfField('Fasilitas tujuan', referral.destinationFacility),
              _pdfField('Alasan dari bidan', referral.reason),
              _pdfField('Prioritas pilihan bidan', referral.priority),
              _pdfField('Status', referral.status),
              _pdfField('Catatan', referral.notes ?? '-'),
              pw.SizedBox(height: 18),
              pw.Text(
                'Dokumen lokal untuk demonstrasi. Aplikasi tidak menentukan diagnosis atau prioritas secara otomatis.',
                style: const pw.TextStyle(
                  fontSize: 9,
                  color: PdfColors.grey700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final bytes = await document.save();
    await FileSaver.instance.saveFile(
      name:
          'rujukan_${referral.id}_${DateFormat('yyyyMMdd').format(DateTime.now())}',
      bytes: bytes,
      fileExtension: 'pdf',
      mimeType: MimeType.pdf,
    );
    await repository.recordActivity(
      actor: actor,
      category: 'Rujukan',
      action: 'Ekspor PDF',
      description: 'Mengekspor ringkasan rujukan ke PDF.',
    );
    return bytes;
  }

  pw.Widget _pdfField(String label, String value) => pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 9),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          label,
          style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
        ),
        pw.Text(value),
      ],
    ),
  );

  String _maskEmail(String email) {
    final pieces = email.split('@');
    if (pieces.length != 2 || pieces.first.length < 2) return '***';
    return '${pieces.first.substring(0, 2)}***@${pieces.last}';
  }

  void _requireAdmin(User actor) {
    if (actor.role != 'ADMIN' || !actor.isActive) {
      throw StateError(
        'Hanya administrator aktif yang dapat melakukan operasi ini.',
      );
    }
  }

  void _validateBackupPassword(String password) {
    if (password.length < 8) {
      throw ArgumentError('Kata sandi backup minimal 8 karakter.');
    }
  }
}
