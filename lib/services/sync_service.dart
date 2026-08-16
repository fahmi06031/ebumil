import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';
import '../data/app_database.dart';
import '../data/local_data_source.dart';
import '../data/remote_data_source.dart';
import '../domain/repositories/sync_repository.dart';
import 'conflict_resolver.dart';
import 'outbox_service.dart';
import 'sync_transport.dart';

export '../domain/repositories/sync_repository.dart'
    show SyncException, SyncResult;

class SyncService implements SyncRepository {
  SyncService(
    this.db,
    SyncTransport transport, {
    LocalDataSource? localDataSource,
    RemoteDataSource? remoteDataSource,
    OutboxService? outboxService,
    ConflictResolver? conflictResolver,
  }) : local = localDataSource ?? LocalDataSource(db),
       remote = remoteDataSource ?? RemoteDataSource(transport) {
    outbox = outboxService ?? OutboxService(local);
    conflicts = conflictResolver ?? ConflictResolver(local);
  }
  final AppDatabase db;
  final LocalDataSource local;
  final RemoteDataSource remote;
  late final OutboxService outbox;
  late final ConflictResolver conflicts;
  static const _uuid = Uuid();
  static const _roles = {'IBU_HAMIL', 'BIDAN', 'ADMIN'};
  Future<SyncResult>? _activeSynchronization;
  String? _activeActorKey;

  @override
  String get transportLabel => remote.label;
  @override
  bool get transportReady => remote.authenticated;

  @override
  Future<String> deviceId() => local.getOrCreateDeviceId(_uuid.v4);

  @override
  Future<int> pendingCount() => outbox.pendingCount();
  @override
  Future<int> conflictCount() => outbox.conflictCount();

  @override
  Future<List<SyncConflictItem>> pendingConflicts() async {
    final rows =
        await (db.select(db.syncConflicts)
              ..where((row) => row.resolution.equals('PENDING'))
              ..orderBy([(row) => OrderingTerm.desc(row.createdAt)]))
            .get();
    return rows
        .map(
          (row) => SyncConflictItem(
            operationId: row.operationId,
            entityType: row.entityType,
            entityKey: row.entityKey,
            localPayload: row.localPayload,
            serverPayload: row.serverPayload,
            serverVersion: row.serverVersion,
            createdAt: row.createdAt,
          ),
        )
        .toList();
  }

  @override
  Future<SyncResult> synchronize(String actorEmail, String actorRole) {
    final normalizedEmail = actorEmail.trim().toLowerCase();
    final normalizedRole = actorRole.trim().toUpperCase();
    if (normalizedEmail.isEmpty || !normalizedEmail.contains('@')) {
      throw const SyncException('Identitas pelaku sinkronisasi tidak valid.');
    }
    if (!_roles.contains(normalizedRole)) {
      throw const SyncException('Peran pelaku sinkronisasi tidak valid.');
    }

    final actorKey = '$normalizedEmail|$normalizedRole';
    final active = _activeSynchronization;
    if (active != null) {
      if (_activeActorKey != actorKey) {
        throw const SyncException(
          'Sinkronisasi pengguna lain masih sedang berjalan.',
        );
      }
      return active;
    }

    final operation = _synchronize(normalizedEmail, normalizedRole);
    _activeSynchronization = operation;
    _activeActorKey = actorKey;
    return operation.whenComplete(() {
      if (identical(_activeSynchronization, operation)) {
        _activeSynchronization = null;
        _activeActorKey = null;
      }
    });
  }

  Future<SyncResult> _synchronize(String actorEmail, String actorRole) async {
    if (!remote.authenticated) {
      throw const SyncException('Transport sinkronisasi belum terautentikasi.');
    }
    // Operasi PROCESSING yang tertinggal akibat aplikasi ditutup aman dikirim
    // ulang karena operationId diproses secara idempoten oleh server.
    await outbox.recoverInterrupted();
    await _capture(actorEmail, actorRole);
    var pushed = 0;
    var conflicts = 0;
    final device = await deviceId();
    final pending = await outbox.dueOperations();
    if (pending.isNotEmpty) {
      await outbox.markProcessing(pending);

      Map<String, dynamic> response;
      try {
        response = await remote.pushOperations(
          pending
              .map(
                (q) => {
                  'operationId': q.operationId,
                  'entityType': q.entityType,
                  'entityKey': q.entityKey,
                  'operation': q.operation,
                  'payload': jsonDecode(q.payload),
                  'ownerEmail': q.ownerEmail,
                  'baseVersion': q.baseVersion,
                },
              )
              .toList(),
          deviceId: device,
        );
      } catch (error) {
        await outbox.markBatchFailed(pending, error.toString());
        rethrow;
      }

      final handled = <String>{};
      for (final raw in response['results'] as List? ?? const []) {
        final item = Map<String, dynamic>.from(raw as Map);
        final operationId = item['operationId']?.toString();
        final q = pending.cast<SyncQueueData?>().firstWhere(
          (e) => e?.operationId == operationId,
          orElse: () => null,
        );
        if (q == null || operationId == null) continue;
        handled.add(operationId);
        if (item['status'] == 'APPLIED') {
          pushed++;
          final appliedVersion = (item['serverVersion'] as num).toInt();
          final serverPayload = item['serverPayload'];
          if (serverPayload is Map) {
            await _apply({
              'entityType': q.entityType,
              'entityKey': q.entityKey,
              'version': appliedVersion,
              'payload': Map<String, dynamic>.from(serverPayload),
              'deletedAt': serverPayload['deletedAt'],
            }, actorRole);
          } else {
            await _updateRemoteVersion(
              q.entityType,
              q.entityKey,
              appliedVersion,
            );
          }
          await outbox.markApplied(q);
        } else if (item['status'] == 'CONFLICT') {
          conflicts++;
          final serverPayload = item['serverPayload'];
          final serverVersion = (item['serverVersion'] as num?)?.toInt();
          await outbox.markConflict(
            q,
            serverPayload: serverPayload == null
                ? null
                : jsonEncode(serverPayload),
            serverVersion: serverVersion,
          );
          if (serverPayload is Map && serverVersion != null) {
            await this.conflicts.resolveServerWins(
              q.operationId,
              applyServerPayload: () async {
                await _apply({
                  'entityType': q.entityType,
                  'entityKey': q.entityKey,
                  'version': serverVersion,
                  'payload': Map<String, dynamic>.from(serverPayload),
                  'deletedAt': serverPayload['deletedAt'],
                }, actorRole);
              },
            );
          }
        } else if ({
          'FORBIDDEN',
          'INVALID',
          'VALIDATION_ERROR',
        }.contains(item['status'])) {
          await outbox.markRejected(q, item['status']?.toString() ?? 'INVALID');
        } else {
          await outbox.markFailed(q, item['status']?.toString() ?? 'UNKNOWN');
        }
      }
      for (final q in pending.where(
        (item) => !handled.contains(item.operationId),
      )) {
        await outbox.markFailed(q, 'Respons server tidak memuat operationId.');
      }
    }
    final cursor = int.tryParse(await _state('cursor') ?? '') ?? 0;
    var pulled = 0;
    var next = cursor;
    do {
      final response = await remote.pullChanges(next, deviceId: device);
      final pageCursor = (response['cursor'] as num?)?.toInt() ?? next;
      await db.transaction(() async {
        for (final raw in response['changes'] as List? ?? const []) {
          if (await _apply(Map<String, dynamic>.from(raw as Map), actorRole)) {
            pulled++;
          }
        }
        await _setState('cursor', '$pageCursor');
      });
      next = pageCursor;
      if (response['hasMore'] != true) break;
    } while (true);
    await _setState('last_sync_at', DateTime.now().toUtc().toIso8601String());
    return SyncResult(pushed: pushed, pulled: pulled, conflicts: conflicts);
  }

  Future<void> _capture(String actorEmail, String role) async {
    final users = await db.select(db.users).get();
    final userEmail = {for (final u in users) u.id: u.email};
    final records =
        <({String type, int id, String? owner, Map<String, dynamic> data})>[];
    if (role == 'ADMIN') {
      for (final a in await db.select(db.articles).get()) {
        records.add((
          type: 'article',
          id: a.id,
          owner: null,
          data: {
            'title': a.title,
            'summary': a.summary,
            'content': a.content,
            'trimester': a.trimester,
            'author': a.author,
            'publishedAt': a.publishedAt.toUtc().toIso8601String(),
            'isActive': a.isActive,
            'deletedAt': a.deletedAt?.toUtc().toIso8601String(),
          },
        ));
      }
    } else {
      final actor = users.where((user) => user.email == actorEmail).firstOrNull;
      if (actor != null) {
        records.add((
          type: 'user',
          id: actor.id,
          owner: actor.email,
          data: {
            'name': actor.name,
            'email': actor.email,
            'role': actor.role,
            'village': actor.village,
            'isActive': actor.isActive,
            'deletedAt': actor.deletedAt?.toUtc().toIso8601String(),
          },
        ));
      }
    }
    final pregnancies = await db.select(db.pregnancies).get();
    final pregnancyById = {for (final p in pregnancies) p.id: p};
    final assignments = await db.select(db.pregnancyAssignments).get();
    final assignedMidwives = <int, Set<String>>{};
    for (final assignment in assignments) {
      final email = userEmail[assignment.midwifeId];
      if (email != null && assignment.deletedAt == null) {
        assignedMidwives
            .putIfAbsent(assignment.pregnancyId, () => {})
            .add(email);
      }
    }
    for (final p in pregnancies) {
      final motherEmail = userEmail[p.motherId];
      final canAccess =
          role == 'BIDAN' &&
          p.remoteId != null &&
          (assignedMidwives[p.id]?.contains(actorEmail) ?? false);
      if (!canAccess) continue;
      records.add((
        type: 'pregnancy',
        id: p.id,
        owner: motherEmail,
        data: {
          'motherEmail': motherEmail,
          'dueDate': p.dueDate.toUtc().toIso8601String(),
          'gestationalWeeks': p.gestationalWeeks,
          'riskLevel': p.riskLevel,
          'status': p.status,
          'completedAt': p.completedAt?.toUtc().toIso8601String(),
          'deliveryOutcome': p.deliveryOutcome,
          'postpartumStatus': p.postpartumStatus,
          'isActive': p.isActive,
          'deletedAt': p.deletedAt?.toUtc().toIso8601String(),
        },
      ));
    }
    for (final assignment in assignments) {
      final pregnancy = pregnancyById[assignment.pregnancyId];
      final motherEmail = pregnancy == null
          ? null
          : userEmail[pregnancy.motherId];
      final midwifeEmail = userEmail[assignment.midwifeId];
      if (role != 'ADMIN') continue;
      records.add((
        type: 'assignment',
        id: assignment.id,
        owner: motherEmail,
        data: {
          'motherEmail': motherEmail,
          'midwifeEmail': midwifeEmail,
          'assignedAt': assignment.assignedAt.toUtc().toIso8601String(),
          'endedAt': assignment.endedAt?.toUtc().toIso8601String(),
          'status': assignment.status,
          'deletedAt': assignment.deletedAt?.toUtc().toIso8601String(),
        },
      ));
    }
    for (final notification in await db.select(db.notifications).get()) {
      final owner = userEmail[notification.userId];
      if (owner != actorEmail || notification.remoteId == null) continue;
      records.add((
        type: 'notification',
        id: notification.id,
        owner: owner,
        data: {
          'userEmail': owner,
          'type': notification.type,
          'title': notification.title,
          'message': notification.message,
          'isRead': notification.isRead,
          'readAt': notification.readAt?.toUtc().toIso8601String(),
          'deletedAt': notification.deletedAt?.toUtc().toIso8601String(),
        },
      ));
    }
    for (final thread in await db.select(db.chatThreads).get()) {
      final motherEmail = userEmail[thread.motherId];
      final midwifeEmail = userEmail[thread.midwifeId];
      if (role == 'ADMIN' ||
          (motherEmail != actorEmail && midwifeEmail != actorEmail)) {
        continue;
      }
      records.add((
        type: 'thread',
        id: thread.id,
        owner: motherEmail,
        data: {
          'motherEmail': motherEmail,
          'midwifeEmail': midwifeEmail,
          'isActive': thread.isActive,
          'deletedAt': thread.deletedAt?.toUtc().toIso8601String(),
        },
      ));
    }
    for (final followup in await db.select(db.postpartumFollowUps).get()) {
      final motherEmail = userEmail[followup.motherId];
      final midwifeEmail = userEmail[followup.midwifeId];
      if (!_canCaptureClinical(
        role: role,
        actorEmail: actorEmail,
        ownerEmail: motherEmail,
        midwifeEmail: midwifeEmail,
      ))
        continue;
      records.add((
        type: 'postpartum',
        id: followup.id,
        owner: motherEmail,
        data: {
          'motherEmail': motherEmail,
          'midwifeEmail': midwifeEmail,
          'scheduledAt': followup.scheduledAt.toUtc().toIso8601String(),
          'completedAt': followup.completedAt?.toUtc().toIso8601String(),
          'motherStatus': followup.motherStatus,
          'notes': followup.notes,
          'status': followup.status,
          'isActive': followup.isActive,
          'deletedAt': followup.deletedAt?.toUtc().toIso8601String(),
        },
      ));
    }
    if (role == 'ADMIN') {
      for (final setting in await db.select(db.appSettings).get()) {
        records.add((
          type: 'setting',
          id: setting.id,
          owner: null,
          data: {
            'key': setting.key,
            'value': setting.value,
            'valueType': setting.valueType,
            'deletedAt': setting.deletedAt?.toUtc().toIso8601String(),
          },
        ));
      }
    }
    for (final a in await db.select(db.appointments).get()) {
      final owner = userEmail[a.motherId];
      final midwife = userEmail[a.midwifeId];
      if (!_canCaptureClinical(
        role: role,
        actorEmail: actorEmail,
        ownerEmail: owner,
        midwifeEmail: midwife,
        motherCanWrite: true,
      )) {
        continue;
      }
      records.add((
        type: 'appointment',
        id: a.id,
        owner: owner,
        data: {
          'motherEmail': owner,
          'midwifeEmail': midwife,
          'requestedAt': a.requestedAt.toUtc().toIso8601String(),
          'endAt': a.endAt?.toUtc().toIso8601String(),
          'purpose': a.purpose,
          'status': a.status,
          'cancellationReason': a.cancellationReason,
          'isActive': a.isActive,
          'deletedAt': a.deletedAt?.toUtc().toIso8601String(),
        },
      ));
    }
    for (final c in await db.select(db.checkups).get()) {
      final owner = userEmail[c.motherId];
      final midwife = userEmail[c.midwifeId];
      if (!_canCaptureClinical(
        role: role,
        actorEmail: actorEmail,
        ownerEmail: owner,
        midwifeEmail: midwife,
      )) {
        continue;
      }
      records.add((
        type: 'checkup',
        id: c.id,
        owner: owner,
        data: {
          'motherEmail': owner,
          'midwifeEmail': midwife,
          'checkedAt': c.checkedAt.toUtc().toIso8601String(),
          'gestationalWeeks': c.gestationalWeeks,
          'status': c.status,
          'notes': c.notes,
          'correctionReason': c.correctionReason,
          'revisionNumber': c.revisionNumber,
          'revisionOfRemoteId': c.revisionOfId == null
              ? null
              : await local.readRemoteId('checkup', c.revisionOfId!),
          'supersededAt': c.supersededAt?.toUtc().toIso8601String(),
          'isActive': c.isActive,
          'deletedAt': c.deletedAt?.toUtc().toIso8601String(),
        },
      ));
    }
    for (final a in await db.select(db.ancSchedules).get()) {
      final owner = userEmail[a.motherId];
      final midwife = userEmail[a.midwifeId];
      if (!_canCaptureClinical(
        role: role,
        actorEmail: actorEmail,
        ownerEmail: owner,
        midwifeEmail: midwife,
      )) {
        continue;
      }
      records.add((
        type: 'anc',
        id: a.id,
        owner: owner,
        data: {
          'motherEmail': owner,
          'midwifeEmail': midwife,
          'scheduledAt': a.scheduledAt.toUtc().toIso8601String(),
          'label': a.label,
          'status': a.status,
          'notes': a.notes,
          'completedAt': a.completedAt?.toUtc().toIso8601String(),
          'isActive': a.isActive,
          'deletedAt': a.deletedAt?.toUtc().toIso8601String(),
        },
      ));
    }
    for (final r in await db.select(db.referrals).get()) {
      final owner = userEmail[r.motherId];
      final midwife = userEmail[r.midwifeId];
      if (!_canCaptureClinical(
        role: role,
        actorEmail: actorEmail,
        ownerEmail: owner,
        midwifeEmail: midwife,
      )) {
        continue;
      }
      records.add((
        type: 'referral',
        id: r.id,
        owner: owner,
        data: {
          'motherEmail': owner,
          'midwifeEmail': midwife,
          'referredAt': r.referredAt.toUtc().toIso8601String(),
          'destinationFacility': r.destinationFacility,
          'reason': r.reason,
          'priority': r.priority,
          'notes': r.notes,
          'status': r.status,
          'completedAt': r.completedAt?.toUtc().toIso8601String(),
          'isActive': r.isActive,
          'deletedAt': r.deletedAt?.toUtc().toIso8601String(),
        },
      ));
    }
    for (final m in await db.select(db.messages).get()) {
      // Pesan sistem hanya diterbitkan trigger server agar klien tidak dapat
      // menyamar sebagai sistem.
      if (m.messageType == 'SYSTEM' && m.remoteId == null) continue;
      final sender = userEmail[m.senderId];
      final receiver = userEmail[m.receiverId];
      if (role == 'ADMIN' || (sender != actorEmail && receiver != actorEmail)) {
        continue;
      }
      records.add((
        type: 'message',
        id: m.id,
        owner: sender,
        data: {
          'senderEmail': sender,
          'receiverEmail': receiver,
          'body': m.body,
          'messageType': m.messageType,
          'status': m.status,
          'clientMessageId': m.clientMessageId,
          'sentAt': m.sentAt.toUtc().toIso8601String(),
          'deliveredAt': m.deliveredAt?.toUtc().toIso8601String(),
          'readAt': m.readAt?.toUtc().toIso8601String(),
          'deletedAt': m.deletedAt?.toUtc().toIso8601String(),
        },
      ));
    }
    for (final record in records) {
      await outbox.enqueueSnapshot(
        entityType: record.type,
        localId: record.id,
        ownerEmail: record.owner,
        payload: record.data,
      );
    }
  }

  bool _canCaptureClinical({
    required String role,
    required String actorEmail,
    required String? ownerEmail,
    required String? midwifeEmail,
    bool motherCanWrite = false,
  }) {
    if (role == 'ADMIN') return false;
    if (role == 'BIDAN') return midwifeEmail == actorEmail;
    return motherCanWrite && ownerEmail == actorEmail;
  }

  Future<void> _updateRemoteVersion(
    String type,
    String key,
    int version,
  ) async {
    final identities = await (db.select(
      db.remoteIdentities,
    )..where((t) => t.entityType.equals(type) & t.entityKey.equals(key))).get();
    await (db.update(
      db.remoteIdentities,
    )..where((t) => t.entityType.equals(type) & t.entityKey.equals(key))).write(
      RemoteIdentitiesCompanion(
        serverVersion: Value(version),
        updatedAt: Value(DateTime.now()),
      ),
    );
    for (final identity in identities) {
      await local.writeServerVersion(type, identity.localId, version);
    }
  }

  Future<bool> _apply(Map<String, dynamic> change, String role) async {
    final type = change['entityType'] as String;
    final key = change['entityKey'] as String;
    final version = (change['version'] as num).toInt();
    final data = Map<String, dynamic>.from(change['payload'] as Map);
    final tombstoneVersion = int.tryParse(
      await _state('tombstone:$type:$key') ?? '',
    );
    if (tombstoneVersion != null && tombstoneVersion >= version) return false;
    final existing =
        await (db.select(db.remoteIdentities)..where(
              (t) => t.entityType.equals(type) & t.entityKey.equals(key),
            ))
            .getSingleOrNull();
    if (existing != null && existing.serverVersion >= version) return false;
    int? localId = existing?.localId;
    final deletedAtRaw =
        change['deletedAt']?.toString() ?? data['deletedAt']?.toString();
    if (deletedAtRaw != null) {
      return _applyTombstone(
        type: type,
        key: key,
        version: version,
        localId: localId,
        deletedAt: DateTime.parse(deletedAtRaw).toLocal(),
      );
    }
    try {
      switch (type) {
        case 'user':
          final user =
              await (db.select(db.users)
                    ..where((t) => t.email.equals(data['email'] as String)))
                  .getSingleOrNull();
          if (user != null) {
            localId = user.id;
            await (db.update(
              db.users,
            )..where((t) => t.id.equals(user.id))).write(
              UsersCompanion(
                name: Value(data['name'] as String),
                village: Value(data['village'] as String? ?? user.village),
                isActive: Value(data['isActive'] as bool? ?? true),
              ),
            );
          } else {
            localId = await db
                .into(db.users)
                .insert(
                  UsersCompanion.insert(
                    name: data['name'] as String,
                    email: data['email'] as String,
                    passwordHash: 'ONLINE_ONLY',
                    role: data['role'] as String,
                    village: Value(data['village'] as String? ?? 'Desa Wabula'),
                    isActive: Value(data['isActive'] as bool? ?? true),
                    createdAt: Value(DateTime.now()),
                  ),
                );
          }
          break;
        case 'pregnancy':
          final mother = await _ensureUserId(
            data['motherEmail'],
            name: data['motherName'],
            role: 'IBU_HAMIL',
          );
          if (mother == null) {
            throw const SyncException(
              'Pemilik profil kehamilan tidak ditemukan.',
            );
          }
          if (localId == null) {
            localId = await db
                .into(db.pregnancies)
                .insert(
                  PregnanciesCompanion.insert(
                    motherId: mother,
                    dueDate: DateTime.parse(data['dueDate']),
                    gestationalWeeks: (data['gestationalWeeks'] as num).toInt(),
                    riskLevel: Value(
                      data['riskLevel'] as String? ?? 'Belum dinilai',
                    ),
                    status: Value(data['status'] as String? ?? 'AKTIF'),
                    completedAt: Value(_date(data['completedAt'])),
                    deliveryOutcome: Value(data['deliveryOutcome'] as String?),
                    postpartumStatus: Value(
                      data['postpartumStatus'] as String?,
                    ),
                    isActive: Value(data['isActive'] as bool? ?? true),
                  ),
                );
          } else {
            await (db.update(
              db.pregnancies,
            )..where((t) => t.id.equals(localId!))).write(
              PregnanciesCompanion(
                dueDate: Value(DateTime.parse(data['dueDate'])),
                gestationalWeeks: Value(
                  (data['gestationalWeeks'] as num).toInt(),
                ),
                riskLevel: Value(
                  data['riskLevel'] as String? ?? 'Belum dinilai',
                ),
                status: Value(data['status'] as String? ?? 'AKTIF'),
                completedAt: Value(_date(data['completedAt'])),
                deliveryOutcome: Value(data['deliveryOutcome'] as String?),
                postpartumStatus: Value(data['postpartumStatus'] as String?),
                isActive: Value(data['isActive'] as bool? ?? true),
              ),
            );
          }
          break;
        case 'assignment':
          final mother = await _ensureUserId(
            data['motherEmail'],
            name: data['motherName'],
            role: 'IBU_HAMIL',
          );
          final midwife = await _ensureUserId(
            data['midwifeEmail'],
            name: data['midwifeName'],
            role: 'BIDAN',
          );
          if (mother == null || midwife == null)
            throw const SyncException('Peserta assignment tidak ditemukan.');
          final pregnancy =
              await (db.select(db.pregnancies)
                    ..where(
                      (t) =>
                          t.motherId.equals(mother) & t.isActive.equals(true),
                    )
                    ..limit(1))
                  .getSingleOrNull();
          if (pregnancy == null)
            throw const SyncException(
              'Profil kehamilan assignment belum tersedia.',
            );
          if (localId == null) {
            localId = await db
                .into(db.pregnancyAssignments)
                .insert(
                  PregnancyAssignmentsCompanion.insert(
                    pregnancyId: pregnancy.id,
                    midwifeId: midwife,
                    assignedAt: Value(DateTime.parse(data['assignedAt'])),
                    endedAt: Value(_date(data['endedAt'])),
                    status: Value(data['status'] as String? ?? 'AKTIF'),
                  ),
                );
          } else {
            await (db.update(
              db.pregnancyAssignments,
            )..where((t) => t.id.equals(localId!))).write(
              PregnancyAssignmentsCompanion(
                pregnancyId: Value(pregnancy.id),
                midwifeId: Value(midwife),
                assignedAt: Value(DateTime.parse(data['assignedAt'])),
                endedAt: Value(_date(data['endedAt'])),
                status: Value(data['status'] as String? ?? 'AKTIF'),
              ),
            );
          }
          break;
        case 'notification':
          final owner = await _ensureUserId(
            data['userEmail'],
            name: data['userName'],
            role: data['userRole']?.toString() ?? 'IBU_HAMIL',
          );
          if (owner == null)
            throw const SyncException('Pemilik notifikasi tidak ditemukan.');
          final companion = NotificationsCompanion(
            userId: Value(owner),
            type: Value(data['type'] as String? ?? 'SYSTEM'),
            title: Value(data['title'] as String),
            message: Value(data['message'] as String),
            isRead: Value(data['isRead'] as bool? ?? false),
            readAt: Value(_date(data['readAt'])),
            updatedAt: Value(DateTime.now()),
          );
          if (localId == null) {
            localId = await db
                .into(db.notifications)
                .insert(
                  NotificationsCompanion.insert(
                    userId: owner,
                    title: data['title'],
                    message: data['message'],
                    type: Value(data['type'] as String? ?? 'SYSTEM'),
                    isRead: Value(data['isRead'] as bool? ?? false),
                    readAt: Value(_date(data['readAt'])),
                  ),
                );
          } else {
            await (db.update(
              db.notifications,
            )..where((t) => t.id.equals(localId!))).write(companion);
          }
          break;
        case 'thread':
          final mother = await _ensureUserId(
            data['motherEmail'],
            name: data['motherName'],
            role: 'IBU_HAMIL',
          );
          final midwife = await _ensureUserId(
            data['midwifeEmail'],
            name: data['midwifeName'],
            role: 'BIDAN',
          );
          if (mother == null || midwife == null)
            throw const SyncException('Peserta thread tidak ditemukan.');
          final found =
              await (db.select(db.chatThreads)..where(
                    (t) =>
                        t.motherId.equals(mother) & t.midwifeId.equals(midwife),
                  ))
                  .getSingleOrNull();
          localId ??= found?.id;
          if (localId == null) {
            localId = await db
                .into(db.chatThreads)
                .insert(
                  ChatThreadsCompanion.insert(
                    motherId: mother,
                    midwifeId: midwife,
                    isActive: Value(data['isActive'] as bool? ?? true),
                  ),
                );
          } else {
            await (db.update(
              db.chatThreads,
            )..where((t) => t.id.equals(localId!))).write(
              ChatThreadsCompanion(
                isActive: Value(data['isActive'] as bool? ?? true),
                updatedAt: Value(DateTime.now()),
              ),
            );
          }
          break;
        case 'postpartum':
          final mother = await _ensureUserId(
            data['motherEmail'],
            name: data['motherName'],
            role: 'IBU_HAMIL',
          );
          final midwife = await _ensureUserId(
            data['midwifeEmail'],
            name: data['midwifeName'],
            role: 'BIDAN',
          );
          if (mother == null || midwife == null)
            throw const SyncException(
              'Peserta tindak lanjut nifas tidak ditemukan.',
            );
          final pregnancy =
              await (db.select(db.pregnancies)
                    ..where((t) => t.motherId.equals(mother))
                    ..orderBy([(t) => OrderingTerm.desc(t.id)])
                    ..limit(1))
                  .getSingleOrNull();
          if (pregnancy == null)
            throw const SyncException(
              'Profil kehamilan tindak lanjut belum tersedia.',
            );
          final values = PostpartumFollowUpsCompanion(
            pregnancyId: Value(pregnancy.id),
            motherId: Value(mother),
            midwifeId: Value(midwife),
            scheduledAt: Value(DateTime.parse(data['scheduledAt'])),
            completedAt: Value(_date(data['completedAt'])),
            motherStatus: Value(data['motherStatus'] as String?),
            notes: Value(data['notes'] as String?),
            status: Value(data['status'] as String? ?? 'DIJADWALKAN'),
            isActive: Value(data['isActive'] as bool? ?? true),
          );
          if (localId == null) {
            localId = await db
                .into(db.postpartumFollowUps)
                .insert(
                  PostpartumFollowUpsCompanion.insert(
                    pregnancyId: pregnancy.id,
                    motherId: mother,
                    midwifeId: midwife,
                    scheduledAt: DateTime.parse(data['scheduledAt']),
                    completedAt: Value(_date(data['completedAt'])),
                    motherStatus: Value(data['motherStatus'] as String?),
                    notes: Value(data['notes'] as String?),
                    status: Value(data['status'] as String? ?? 'DIJADWALKAN'),
                    isActive: Value(data['isActive'] as bool? ?? true),
                  ),
                );
          } else {
            await (db.update(
              db.postpartumFollowUps,
            )..where((t) => t.id.equals(localId!))).write(values);
          }
          break;
        case 'setting':
          final found =
              await (db.select(db.appSettings)
                    ..where((t) => t.key.equals(data['key'] as String)))
                  .getSingleOrNull();
          localId ??= found?.id;
          if (localId == null) {
            localId = await db
                .into(db.appSettings)
                .insert(
                  AppSettingsCompanion.insert(
                    key: data['key'],
                    value: data['value'],
                    valueType: Value(data['valueType'] as String? ?? 'STRING'),
                  ),
                );
          } else {
            await (db.update(
              db.appSettings,
            )..where((t) => t.id.equals(localId!))).write(
              AppSettingsCompanion(
                value: Value(data['value'] as String),
                valueType: Value(data['valueType'] as String? ?? 'STRING'),
                updatedAt: Value(DateTime.now()),
              ),
            );
          }
          break;
        case 'article':
          if (localId == null) {
            localId = await db
                .into(db.articles)
                .insert(
                  ArticlesCompanion.insert(
                    title: data['title'] as String,
                    summary: data['summary'] as String,
                    content: data['content'] as String,
                    trimester: data['trimester'] as String,
                    author: data['author'] as String,
                    publishedAt: DateTime.parse(data['publishedAt'] as String),
                    isActive: Value(data['isActive'] as bool? ?? true),
                  ),
                );
          } else {
            await (db.update(
              db.articles,
            )..where((t) => t.id.equals(localId!))).write(
              ArticlesCompanion(
                title: Value(data['title'] as String),
                summary: Value(data['summary'] as String),
                content: Value(data['content'] as String),
                trimester: Value(data['trimester'] as String),
                author: Value(data['author'] as String),
                publishedAt: Value(
                  DateTime.parse(data['publishedAt'] as String),
                ),
                isActive: Value(data['isActive'] as bool? ?? true),
              ),
            );
          }
          break;
        case 'message':
          final incomingForActor = data['receiverRole']?.toString() == role;
          final remoteStatus = data['status'] as String? ?? 'SENT';
          final effectiveStatus = incomingForActor && remoteStatus == 'SENT'
              ? 'DELIVERED'
              : remoteStatus;
          final sender = await _ensureUserId(
            data['senderEmail'],
            name: data['senderName'],
            role: data['senderRole']?.toString() ?? 'IBU_HAMIL',
          );
          final receiver = await _ensureUserId(
            data['receiverEmail'],
            name: data['receiverName'],
            role: data['receiverRole']?.toString() ?? 'BIDAN',
          );
          if (sender == null || receiver == null) {
            throw const SyncException(
              'Peserta pesan belum tersedia di database lokal.',
            );
          }
          final motherId = data['senderRole'] == 'IBU_HAMIL'
              ? sender
              : receiver;
          final midwifeId = motherId == sender ? receiver : sender;
          var thread =
              await (db.select(db.chatThreads)..where(
                    (t) =>
                        t.motherId.equals(motherId) &
                        t.midwifeId.equals(midwifeId),
                  ))
                  .getSingleOrNull();
          thread ??= await db
              .into(db.chatThreads)
              .insertReturning(
                ChatThreadsCompanion.insert(
                  motherId: motherId,
                  midwifeId: midwifeId,
                ),
              );
          if (localId == null) {
            localId = await db
                .into(db.messages)
                .insert(
                  MessagesCompanion.insert(
                    senderId: sender,
                    receiverId: receiver,
                    threadId: Value(thread.id),
                    body: data['body'] as String,
                    messageType: Value(
                      data['messageType'] as String? ?? 'TEXT',
                    ),
                    status: Value(effectiveStatus),
                    clientMessageId: Value(data['clientMessageId'] as String?),
                    sentAt: Value(DateTime.parse(data['sentAt'] as String)),
                    deliveredAt: Value(_date(data['deliveredAt'])),
                    readAt: Value(_date(data['readAt'])),
                  ),
                );
          } else {
            await (db.update(
              db.messages,
            )..where((t) => t.id.equals(localId!))).write(
              MessagesCompanion(
                threadId: Value(thread.id),
                body: Value(data['body'] as String),
                messageType: Value(data['messageType'] as String? ?? 'TEXT'),
                status: Value(effectiveStatus),
                clientMessageId: Value(data['clientMessageId'] as String?),
                sentAt: Value(DateTime.parse(data['sentAt'] as String)),
                deliveredAt: Value(_date(data['deliveredAt'])),
                readAt: Value(_date(data['readAt'])),
              ),
            );
          }
          break;
        case 'appointment':
          if (localId == null) {
            final mother = await _ensureUserId(
              data['motherEmail'],
              name: data['motherName'],
              role: 'IBU_HAMIL',
            );
            final midwife = await _ensureUserId(
              data['midwifeEmail'],
              name: data['midwifeName'],
              role: 'BIDAN',
            );
            if (mother == null || midwife == null) {
              throw const SyncException(
                'Peserta janji belum tersedia di database lokal.',
              );
            }
            localId = await db
                .into(db.appointments)
                .insert(
                  AppointmentsCompanion.insert(
                    motherId: mother,
                    midwifeId: midwife,
                    requestedAt: DateTime.parse(data['requestedAt']),
                    purpose: data['purpose'],
                    status: Value(data['status']),
                    endAt: Value(_date(data['endAt'])),
                    cancellationReason: Value(
                      data['cancellationReason'] as String?,
                    ),
                    isActive: Value(data['isActive'] as bool? ?? true),
                  ),
                );
          } else {
            await (db.update(
              db.appointments,
            )..where((t) => t.id.equals(localId!))).write(
              AppointmentsCompanion(
                status: Value(data['status']),
                purpose: Value(data['purpose']),
                requestedAt: Value(DateTime.parse(data['requestedAt'])),
                endAt: Value(_date(data['endAt'])),
                cancellationReason: Value(
                  data['cancellationReason'] as String?,
                ),
                isActive: Value(data['isActive'] as bool? ?? true),
              ),
            );
          }
          break;
        case 'checkup':
          final revisionRemoteId = data['revisionOfRemoteId']?.toString();
          final revisionParent = revisionRemoteId == null
              ? null
              : await (db.select(db.checkups)
                      ..where((t) => t.remoteId.equals(revisionRemoteId)))
                    .getSingleOrNull();
          if (localId == null) {
            final mother = await _ensureUserId(
              data['motherEmail'],
              name: data['motherName'],
              role: 'IBU_HAMIL',
            );
            final midwife = await _ensureUserId(
              data['midwifeEmail'],
              name: data['midwifeName'],
              role: 'BIDAN',
            );
            if (mother == null || midwife == null) {
              throw const SyncException(
                'Peserta pemeriksaan belum tersedia di database lokal.',
              );
            }
            localId = await db
                .into(db.checkups)
                .insert(
                  CheckupsCompanion.insert(
                    motherId: mother,
                    midwifeId: midwife,
                    checkedAt: DateTime.parse(data['checkedAt']),
                    gestationalWeeks: (data['gestationalWeeks'] as num).toInt(),
                    status: Value(data['status']),
                    notes: Value(data['notes']),
                    correctionReason: Value(
                      data['correctionReason'] as String?,
                    ),
                    revisionOfId: Value(revisionParent?.id),
                    revisionNumber: Value(
                      (data['revisionNumber'] as num?)?.toInt() ?? 1,
                    ),
                    supersededAt: Value(_date(data['supersededAt'])),
                    isActive: Value(data['isActive'] as bool? ?? true),
                  ),
                );
          } else {
            await (db.update(
              db.checkups,
            )..where((t) => t.id.equals(localId!))).write(
              CheckupsCompanion(
                checkedAt: Value(DateTime.parse(data['checkedAt'])),
                gestationalWeeks: Value(
                  (data['gestationalWeeks'] as num).toInt(),
                ),
                status: Value(data['status'] as String),
                notes: Value(data['notes'] as String?),
                correctionReason: Value(data['correctionReason'] as String?),
                revisionOfId: Value(revisionParent?.id),
                revisionNumber: Value(
                  (data['revisionNumber'] as num?)?.toInt() ?? 1,
                ),
                supersededAt: Value(_date(data['supersededAt'])),
                isActive: Value(data['isActive'] as bool? ?? true),
              ),
            );
          }
          break;
        case 'anc':
          if (localId == null) {
            final mother = await _ensureUserId(
              data['motherEmail'],
              name: data['motherName'],
              role: 'IBU_HAMIL',
            );
            final midwife = await _ensureUserId(
              data['midwifeEmail'],
              name: data['midwifeName'],
              role: 'BIDAN',
            );
            if (mother == null || midwife == null) {
              throw const SyncException(
                'Peserta ANC belum tersedia di database lokal.',
              );
            }
            final pregnancy =
                await (db.select(db.pregnancies)
                      ..where(
                        (t) =>
                            t.motherId.equals(mother) & t.isActive.equals(true),
                      )
                      ..limit(1))
                    .getSingleOrNull();
            if (pregnancy == null) {
              throw const SyncException(
                'Kehamilan aktif untuk jadwal ANC belum tersedia.',
              );
            }
            localId = await db
                .into(db.ancSchedules)
                .insert(
                  AncSchedulesCompanion.insert(
                    pregnancyId: pregnancy.id,
                    motherId: mother,
                    midwifeId: midwife,
                    scheduledAt: DateTime.parse(data['scheduledAt']),
                    label: data['label'],
                    status: Value(data['status']),
                    notes: Value(data['notes']),
                    completedAt: Value(_date(data['completedAt'])),
                    isActive: Value(data['isActive'] as bool? ?? true),
                  ),
                );
          } else {
            await (db.update(
              db.ancSchedules,
            )..where((t) => t.id.equals(localId!))).write(
              AncSchedulesCompanion(
                scheduledAt: Value(DateTime.parse(data['scheduledAt'])),
                label: Value(data['label']),
                status: Value(data['status']),
                notes: Value(data['notes']),
                completedAt: Value(_date(data['completedAt'])),
                isActive: Value(data['isActive'] as bool? ?? true),
              ),
            );
          }
          break;
        case 'referral':
          if (localId == null) {
            final mother = await _ensureUserId(
              data['motherEmail'],
              name: data['motherName'],
              role: 'IBU_HAMIL',
            );
            final midwife = await _ensureUserId(
              data['midwifeEmail'],
              name: data['midwifeName'],
              role: 'BIDAN',
            );
            if (mother == null || midwife == null) {
              throw const SyncException(
                'Peserta rujukan belum tersedia di database lokal.',
              );
            }
            localId = await db
                .into(db.referrals)
                .insert(
                  ReferralsCompanion.insert(
                    motherId: mother,
                    midwifeId: midwife,
                    referredAt: DateTime.parse(data['referredAt']),
                    destinationFacility: data['destinationFacility'],
                    reason: data['reason'],
                    priority: data['priority'],
                    notes: Value(data['notes']),
                    status: Value(data['status']),
                    completedAt: Value(_date(data['completedAt'])),
                    isActive: Value(data['isActive'] as bool? ?? true),
                  ),
                );
          } else {
            await (db.update(
              db.referrals,
            )..where((t) => t.id.equals(localId!))).write(
              ReferralsCompanion(
                destinationFacility: Value(data['destinationFacility']),
                reason: Value(data['reason']),
                priority: Value(data['priority']),
                notes: Value(data['notes']),
                status: Value(data['status']),
                referredAt: Value(DateTime.parse(data['referredAt'])),
                completedAt: Value(_date(data['completedAt'])),
                isActive: Value(data['isActive'] as bool? ?? true),
              ),
            );
          }
          break;
        case 'activity':
          if (role == 'ADMIN' && localId == null) {
            localId = await db
                .into(db.activityLogs)
                .insert(
                  ActivityLogsCompanion.insert(
                    actorName: data['actorName'] ?? 'Sistem',
                    actorRole: data['actorRole'] ?? 'SISTEM',
                    category: data['category'],
                    action: data['action'],
                    description: data['description'],
                    occurredAt: Value(DateTime.parse(data['occurredAt'])),
                  ),
                );
          }
          break;
        default:
          throw SyncException('Tipe sinkronisasi $type belum didukung.');
      }
      if (localId == null) {
        throw SyncException('Identitas lokal $type/$key tidak ditemukan.');
      }
      if (existing == null) {
        final localIdentity =
            await (db.select(db.remoteIdentities)..where(
                  (row) =>
                      row.entityType.equals(type) &
                      row.localId.equals(localId!),
                ))
                .getSingleOrNull();
        if (localIdentity == null) {
          await db
              .into(db.remoteIdentities)
              .insert(
                RemoteIdentitiesCompanion.insert(
                  entityType: type,
                  localId: localId,
                  entityKey: key,
                  serverVersion: Value(version),
                ),
              );
        } else {
          await (db.update(
            db.remoteIdentities,
          )..where((row) => row.id.equals(localIdentity.id))).write(
            RemoteIdentitiesCompanion(
              entityKey: Value(key),
              serverVersion: Value(version),
              updatedAt: Value(DateTime.now()),
            ),
          );
        }
      } else {
        await _updateRemoteVersion(type, key, version);
      }
      final remoteId = local.remoteIdFromEntityKey(key);
      if (remoteId != null) {
        await local.writeRemoteId(type, localId, remoteId);
      }
      await local.writeServerVersion(type, localId, version);
      await local.writeEntityDeleted(type, localId, false);
      await local.writeEntitySyncStatus(type, localId, 'SYNCED');
      await local.writeLastSyncedAt(type, localId, DateTime.now());
      await local.writeEntitySyncError(type, localId, null);
      await _setState(
        'fingerprint:$type:$localId',
        sha256.convert(utf8.encode(jsonEncode(data))).toString(),
      );
      return true;
    } catch (error) {
      if (error is SyncException) rethrow;
      throw SyncException('Gagal menerapkan $type/$key: $error');
    }
  }

  Future<bool> _applyTombstone({
    required String type,
    required String key,
    required int version,
    required int? localId,
    required DateTime deletedAt,
  }) async {
    if (localId != null) {
      switch (type) {
        case 'user':
          await (db.update(db.users)..where((t) => t.id.equals(localId))).write(
            UsersCompanion(
              isActive: const Value(false),
              deletedAt: Value(deletedAt),
              updatedAt: Value(DateTime.now()),
            ),
          );
          break;
        case 'pregnancy':
          await (db.update(
            db.pregnancies,
          )..where((t) => t.id.equals(localId))).write(
            PregnanciesCompanion(
              isActive: const Value(false),
              deletedAt: Value(deletedAt),
              updatedAt: Value(DateTime.now()),
            ),
          );
          break;
        case 'assignment':
          await (db.update(
            db.pregnancyAssignments,
          )..where((t) => t.id.equals(localId))).write(
            PregnancyAssignmentsCompanion(
              status: const Value('SELESAI'),
              endedAt: Value(deletedAt),
              deletedAt: Value(deletedAt),
              updatedAt: Value(DateTime.now()),
            ),
          );
          break;
        case 'article':
          await (db.update(
            db.articles,
          )..where((t) => t.id.equals(localId))).write(
            ArticlesCompanion(
              isActive: const Value(false),
              deletedAt: Value(deletedAt),
              updatedAt: Value(DateTime.now()),
            ),
          );
          break;
        case 'appointment':
          await (db.update(
            db.appointments,
          )..where((t) => t.id.equals(localId))).write(
            AppointmentsCompanion(
              isActive: const Value(false),
              deletedAt: Value(deletedAt),
              updatedAt: Value(DateTime.now()),
            ),
          );
          break;
        case 'checkup':
          await (db.update(
            db.checkups,
          )..where((t) => t.id.equals(localId))).write(
            CheckupsCompanion(
              isActive: const Value(false),
              deletedAt: Value(deletedAt),
              updatedAt: Value(DateTime.now()),
            ),
          );
          break;
        case 'anc':
          await (db.update(
            db.ancSchedules,
          )..where((t) => t.id.equals(localId))).write(
            AncSchedulesCompanion(
              isActive: const Value(false),
              deletedAt: Value(deletedAt),
              updatedAt: Value(DateTime.now()),
            ),
          );
          break;
        case 'referral':
          await (db.update(
            db.referrals,
          )..where((t) => t.id.equals(localId))).write(
            ReferralsCompanion(
              isActive: const Value(false),
              deletedAt: Value(deletedAt),
              updatedAt: Value(DateTime.now()),
            ),
          );
          break;
        case 'message':
          await (db.update(db.messages)..where((t) => t.id.equals(localId)))
              .write(MessagesCompanion(deletedAt: Value(deletedAt)));
          break;
        case 'notification':
          await (db.update(
            db.notifications,
          )..where((t) => t.id.equals(localId))).write(
            NotificationsCompanion(
              deletedAt: Value(deletedAt),
              updatedAt: Value(DateTime.now()),
            ),
          );
          break;
        case 'thread':
          await (db.update(
            db.chatThreads,
          )..where((t) => t.id.equals(localId))).write(
            ChatThreadsCompanion(
              isActive: const Value(false),
              deletedAt: Value(deletedAt),
              updatedAt: Value(DateTime.now()),
            ),
          );
          break;
        case 'postpartum':
          await (db.update(
            db.postpartumFollowUps,
          )..where((t) => t.id.equals(localId))).write(
            PostpartumFollowUpsCompanion(
              isActive: const Value(false),
              deletedAt: Value(deletedAt),
              updatedAt: Value(DateTime.now()),
            ),
          );
          break;
        case 'setting':
          await (db.update(
            db.appSettings,
          )..where((t) => t.id.equals(localId))).write(
            AppSettingsCompanion(
              deletedAt: Value(deletedAt),
              updatedAt: Value(DateTime.now()),
            ),
          );
          break;
        default:
          throw SyncException('Tombstone $type belum didukung.');
      }
      await _updateRemoteVersion(type, key, version);
      await local.writeEntityDeleted(type, localId, true);
      await local.writeEntitySyncStatus(type, localId, 'SYNCED');
      await local.writeLastSyncedAt(type, localId, DateTime.now());
      await local.writeEntitySyncError(type, localId, null);
    }
    await _setState('tombstone:$type:$key', '$version');
    return true;
  }

  Future<int?> _userId(dynamic email) async => email == null
      ? null
      : (await (db.select(db.users)
                  ..where((t) => t.email.equals(email.toString())))
                .getSingleOrNull())
            ?.id;

  DateTime? _date(dynamic value) {
    final text = value?.toString();
    return text == null || text.isEmpty ? null : DateTime.parse(text).toLocal();
  }

  Future<int?> _ensureUserId(
    dynamic email, {
    required dynamic name,
    required String role,
  }) async {
    final normalized = email?.toString().trim().toLowerCase();
    if (normalized == null || normalized.isEmpty) return null;
    final existing = await _userId(normalized);
    if (existing != null) return existing;
    if (!{'IBU_HAMIL', 'BIDAN', 'ADMIN'}.contains(role)) return null;
    return db
        .into(db.users)
        .insert(
          UsersCompanion.insert(
            name: name?.toString().trim().isNotEmpty == true
                ? name.toString().trim()
                : normalized.split('@').first,
            email: normalized,
            passwordHash: 'ONLINE_ONLY',
            role: role,
            isActive: const Value(true),
            createdAt: Value(DateTime.now()),
          ),
        );
  }

  Future<String?> _state(String key) => local.readSyncState(key);
  Future<void> _setState(String key, String value) =>
      local.writeSyncState(key, value);

  @override
  Future<void> registerRealtimeIdentity(
    String entityKey,
    int localId,
    int serverVersion, {
    bool syncedFromRemote = false,
  }) async {
    await db
        .into(db.remoteIdentities)
        .insertOnConflictUpdate(
          RemoteIdentitiesCompanion.insert(
            entityType: 'message',
            localId: localId,
            entityKey: entityKey,
            serverVersion: Value(serverVersion),
          ),
        );
    final remoteId = local.remoteIdFromEntityKey(entityKey);
    if (remoteId != null) {
      await local.writeRemoteId('message', localId, remoteId);
    }
    await local.writeEntityDeleted('message', localId, false);
    await local.writeEntitySyncStatus(
      'message',
      localId,
      syncedFromRemote
          ? 'SYNCED'
          : serverVersion == 0
          ? 'PENDING_CREATE'
          : 'PENDING_UPDATE',
    );
    await local.writeServerVersion('message', localId, serverVersion);
    if (syncedFromRemote) {
      await local.writeLastSyncedAt('message', localId, DateTime.now());
      await local.writeEntitySyncError('message', localId, null);
    }
  }

  @override
  Future<void> retryConflictsWithLocalVersion() =>
      conflicts.retryPendingManual();

  @override
  Future<void> retryConflictWithLocalVersion(String operationId) =>
      conflicts.retryOneLocal(operationId);

  @override
  Future<void> acceptConflictServerVersion(
    String operationId,
    String actorRole,
  ) async {
    final conflict =
        await (db.select(db.syncConflicts)..where(
              (row) =>
                  row.operationId.equals(operationId) &
                  row.resolution.equals('PENDING'),
            ))
            .getSingleOrNull();
    if (conflict?.serverPayload == null || conflict?.serverVersion == null) {
      throw const SyncException('Versi server untuk konflik tidak tersedia.');
    }
    final accepted = await conflicts.resolveServerExplicit(
      operationId,
      applyServerPayload: () => _apply({
        'entityType': conflict!.entityType,
        'entityKey': conflict.entityKey,
        'version': conflict.serverVersion,
        'payload': Map<String, dynamic>.from(
          jsonDecode(conflict.serverPayload!) as Map,
        ),
      }, actorRole),
    );
    if (!accepted)
      throw const SyncException('Konflik sudah diselesaikan atau tidak valid.');
  }
}
