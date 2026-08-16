import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

mixin SyncMetadataColumns on Table {
  TextColumn get remoteId => text().nullable()();
  TextColumn get syncStatus =>
      text().withDefault(const Constant('LOCAL_ONLY'))();
  IntColumn get localVersion => integer().withDefault(const Constant(1))();
  IntColumn get serverVersion => integer().withDefault(const Constant(0))();
  DateTimeColumn get lastSyncedAt => dateTime().nullable()();
  TextColumn get syncError => text().nullable()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();
  TextColumn get operationId => text().nullable()();
}

class Users extends Table with SyncMetadataColumns {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get email => text().unique()();
  TextColumn get passwordHash => text()();
  TextColumn get passwordSalt => text().nullable()();
  TextColumn get role => text()();
  TextColumn get village => text().withDefault(const Constant('Desa Wabula'))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  IntColumn get failedLoginAttempts =>
      integer().withDefault(const Constant(0))();
  DateTimeColumn get lockedUntil => dateTime().nullable()();
  DateTimeColumn get consentAcceptedAt => dateTime().nullable()();
  DateTimeColumn get onlineValidatedAt => dateTime().nullable()();
  DateTimeColumn get offlineAccessExpiresAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime().nullable()();
  DateTimeColumn get updatedAt => dateTime().nullable()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  IntColumn get createdBy => integer().nullable()();
  IntColumn get updatedBy => integer().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
}

class Sessions extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get userId => integer().references(Users, #id)();
  TextColumn get tokenHash => text().unique()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get lastActivityAt =>
      dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get expiresAt => dateTime()();
  DateTimeColumn get revokedAt => dateTime().nullable()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  IntColumn get version => integer().withDefault(const Constant(1))();
}

/// Cache perangkat untuk foto profil pemilik akun.
///
/// Foto cloud disimpan di Supabase Storage dan tidak dimasukkan ke outbox
/// sinkronisasi berbasis JSON. Cache BLOB ini membuat avatar tetap tersedia
/// ketika perangkat sedang offline.
class ProfilePhotos extends Table {
  IntColumn get userId => integer().references(Users, #id)();
  BlobColumn get bytes => blob()();
  TextColumn get mimeType => text()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => {userId};
}

class Pregnancies extends Table with SyncMetadataColumns {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get motherId => integer().references(Users, #id)();
  DateTimeColumn get dueDate => dateTime()();
  IntColumn get gestationalWeeks => integer()();
  TextColumn get riskLevel =>
      text().withDefault(const Constant('Belum dinilai'))();
  TextColumn get status => text().withDefault(const Constant('AKTIF'))();
  DateTimeColumn get completedAt => dateTime().nullable()();
  TextColumn get deliveryOutcome => text().nullable()();
  TextColumn get postpartumStatus => text().nullable()();
  DateTimeColumn get createdAt => dateTime().nullable()();
  DateTimeColumn get updatedAt => dateTime().nullable()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  IntColumn get createdBy => integer().nullable()();
  IntColumn get updatedBy => integer().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
}

class PregnancyAssignments extends Table with SyncMetadataColumns {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get pregnancyId => integer().references(Pregnancies, #id)();
  IntColumn get midwifeId => integer().references(Users, #id)();
  DateTimeColumn get assignedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get endedAt => dateTime().nullable()();
  TextColumn get status => text().withDefault(const Constant('AKTIF'))();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  IntColumn get createdBy => integer().nullable()();
  IntColumn get updatedBy => integer().nullable()();
  DateTimeColumn get updatedAt => dateTime().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
}

class Appointments extends Table with SyncMetadataColumns {
  IntColumn get id => integer().autoIncrement()();
  @ReferenceName('motherAppointments')
  IntColumn get motherId => integer().references(Users, #id)();
  @ReferenceName('midwifeAppointments')
  IntColumn get midwifeId => integer().references(Users, #id)();
  DateTimeColumn get requestedAt => dateTime()();
  DateTimeColumn get endAt => dateTime().nullable()();
  TextColumn get purpose => text()();
  TextColumn get status => text().withDefault(const Constant('PENDING'))();
  TextColumn get cancellationReason => text().nullable()();
  IntColumn get rescheduledFromId => integer().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().nullable()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  IntColumn get createdBy => integer().nullable()();
  IntColumn get updatedBy => integer().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
}

class AppointmentSlots extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get midwifeId => integer().references(Users, #id)();
  DateTimeColumn get startsAt => dateTime()();
  DateTimeColumn get endsAt => dateTime()();
  TextColumn get status => text().withDefault(const Constant('AVAILABLE'))();
  IntColumn get appointmentId =>
      integer().nullable().references(Appointments, #id)();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().nullable()();
  IntColumn get createdBy => integer().nullable()();
  IntColumn get updatedBy => integer().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
}

class AppointmentEvents extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get appointmentId => integer().references(Appointments, #id)();
  TextColumn get fromStatus => text().nullable()();
  TextColumn get toStatus => text()();
  TextColumn get reason => text().nullable()();
  IntColumn get createdBy => integer().references(Users, #id)();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  IntColumn get version => integer().withDefault(const Constant(1))();
}

class Checkups extends Table with SyncMetadataColumns {
  IntColumn get id => integer().autoIncrement()();
  @ReferenceName('motherCheckups')
  IntColumn get motherId => integer().references(Users, #id)();
  @ReferenceName('midwifeCheckups')
  IntColumn get midwifeId => integer().references(Users, #id)();
  DateTimeColumn get checkedAt => dateTime()();
  IntColumn get gestationalWeeks => integer()();
  TextColumn get status => text().withDefault(const Constant('Tercatat'))();
  TextColumn get notes => text().nullable()();
  TextColumn get correctionReason => text().nullable()();
  IntColumn get revisionOfId => integer().nullable()();
  IntColumn get revisionNumber => integer().withDefault(const Constant(1))();
  DateTimeColumn get supersededAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime().nullable()();
  DateTimeColumn get updatedAt => dateTime().nullable()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  IntColumn get createdBy => integer().nullable()();
  IntColumn get updatedBy => integer().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
}

class Articles extends Table with SyncMetadataColumns {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text()();
  TextColumn get summary => text()();
  TextColumn get content => text()();
  TextColumn get trimester => text()();
  TextColumn get author => text()();
  DateTimeColumn get publishedAt => dateTime()();
  DateTimeColumn get createdAt => dateTime().nullable()();
  DateTimeColumn get updatedAt => dateTime().nullable()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  IntColumn get createdBy => integer().nullable()();
  IntColumn get updatedBy => integer().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
}

class Notifications extends Table with SyncMetadataColumns {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get userId => integer().references(Users, #id)();
  TextColumn get type => text().withDefault(const Constant('SYSTEM'))();
  TextColumn get title => text()();
  TextColumn get message => text()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  BoolColumn get isRead => boolean().withDefault(const Constant(false))();
  DateTimeColumn get readAt => dateTime().nullable()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  IntColumn get createdBy => integer().nullable()();
  DateTimeColumn get updatedAt => dateTime().nullable()();
  IntColumn get updatedBy => integer().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
}

class NotificationPreferences extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get userId => integer().references(Users, #id).unique()();
  BoolColumn get appointments => boolean().withDefault(const Constant(true))();
  BoolColumn get checkups => boolean().withDefault(const Constant(true))();
  BoolColumn get chats => boolean().withDefault(const Constant(true))();
  BoolColumn get referrals => boolean().withDefault(const Constant(true))();
  BoolColumn get articles => boolean().withDefault(const Constant(true))();
  TextColumn get quietHoursStart => text().nullable()();
  TextColumn get quietHoursEnd => text().nullable()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  IntColumn get updatedBy => integer().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
}

class ChatThreads extends Table with SyncMetadataColumns {
  IntColumn get id => integer().autoIncrement()();
  @ReferenceName('motherChatThreads')
  IntColumn get motherId => integer().references(Users, #id)();
  @ReferenceName('midwifeChatThreads')
  IntColumn get midwifeId => integer().references(Users, #id)();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  IntColumn get createdBy => integer().nullable()();
  IntColumn get updatedBy => integer().nullable()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();

  @override
  List<Set<Column<Object>>> get uniqueKeys => [
    {motherId, midwifeId},
  ];
}

class Messages extends Table with SyncMetadataColumns {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get threadId => integer().nullable().references(ChatThreads, #id)();
  @ReferenceName('sentMessages')
  IntColumn get senderId => integer().references(Users, #id)();
  @ReferenceName('receivedMessages')
  IntColumn get receiverId => integer().references(Users, #id)();
  TextColumn get body => text()();
  TextColumn get messageType => text().withDefault(const Constant('TEXT'))();
  TextColumn get status => text().withDefault(const Constant('SENT'))();
  TextColumn get clientMessageId => text().nullable()();
  DateTimeColumn get sentAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deliveredAt => dateTime().nullable()();
  DateTimeColumn get readAt => dateTime().nullable()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  IntColumn get createdBy => integer().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
}

class AncSchedules extends Table with SyncMetadataColumns {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get pregnancyId => integer().references(Pregnancies, #id)();
  @ReferenceName('motherAncSchedules')
  IntColumn get motherId => integer().references(Users, #id)();
  @ReferenceName('midwifeAncSchedules')
  IntColumn get midwifeId => integer().references(Users, #id)();
  DateTimeColumn get scheduledAt => dateTime()();
  TextColumn get label => text()();
  TextColumn get status => text().withDefault(const Constant('DIJADWALKAN'))();
  TextColumn get notes => text().nullable()();
  DateTimeColumn get completedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().nullable()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  IntColumn get createdBy => integer().nullable()();
  IntColumn get updatedBy => integer().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
}

class Referrals extends Table with SyncMetadataColumns {
  IntColumn get id => integer().autoIncrement()();
  @ReferenceName('motherReferrals')
  IntColumn get motherId => integer().references(Users, #id)();
  @ReferenceName('midwifeReferrals')
  IntColumn get midwifeId => integer().references(Users, #id)();
  DateTimeColumn get referredAt => dateTime()();
  TextColumn get destinationFacility => text()();
  TextColumn get reason => text()();
  TextColumn get priority => text()();
  TextColumn get notes => text().nullable()();
  TextColumn get status => text().withDefault(const Constant('DRAFT'))();
  DateTimeColumn get completedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().nullable()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  IntColumn get createdBy => integer().nullable()();
  IntColumn get updatedBy => integer().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
}

class ReferralEvents extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get referralId => integer().references(Referrals, #id)();
  TextColumn get fromStatus => text().nullable()();
  TextColumn get toStatus => text()();
  TextColumn get notes => text().nullable()();
  IntColumn get createdBy => integer().references(Users, #id)();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  IntColumn get version => integer().withDefault(const Constant(1))();
}

class SupplementLogs extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get motherId => integer().references(Users, #id)();
  TextColumn get supplementName => text()();
  DateTimeColumn get consumedAt => dateTime()();
  TextColumn get notes => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().nullable()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  IntColumn get createdBy => integer().nullable()();
  IntColumn get updatedBy => integer().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
}

class ChecklistItems extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get motherId => integer().references(Users, #id)();
  TextColumn get category => text()();
  TextColumn get label => text()();
  BoolColumn get isCompleted => boolean().withDefault(const Constant(false))();
  DateTimeColumn get completedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().nullable()();
  IntColumn get createdBy => integer().nullable()();
  IntColumn get updatedBy => integer().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
}

class FollowUpTasks extends Table {
  IntColumn get id => integer().autoIncrement()();
  @ReferenceName('motherFollowUpTasks')
  IntColumn get motherId => integer().references(Users, #id)();
  @ReferenceName('midwifeFollowUpTasks')
  IntColumn get midwifeId => integer().references(Users, #id)();
  TextColumn get title => text()();
  TextColumn get notes => text().nullable()();
  DateTimeColumn get dueAt => dateTime()();
  TextColumn get status => text().withDefault(const Constant('OPEN'))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().nullable()();
  IntColumn get createdBy => integer().nullable()();
  IntColumn get updatedBy => integer().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
}

class PostpartumFollowUps extends Table with SyncMetadataColumns {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get pregnancyId => integer().references(Pregnancies, #id)();
  @ReferenceName('motherPostpartumFollowUps')
  IntColumn get motherId => integer().references(Users, #id)();
  @ReferenceName('midwifePostpartumFollowUps')
  IntColumn get midwifeId => integer().references(Users, #id)();
  DateTimeColumn get scheduledAt => dateTime()();
  DateTimeColumn get completedAt => dateTime().nullable()();
  TextColumn get motherStatus => text().nullable()();
  TextColumn get notes => text().nullable()();
  TextColumn get status => text().withDefault(const Constant('DIJADWALKAN'))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().nullable()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  IntColumn get createdBy => integer().nullable()();
  IntColumn get updatedBy => integer().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
}

class ActivityLogs extends Table with SyncMetadataColumns {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get actorId => integer().nullable()();
  TextColumn get actorName => text()();
  TextColumn get actorRole => text()();
  TextColumn get category => text()();
  TextColumn get action => text()();
  TextColumn get description => text()();
  DateTimeColumn get occurredAt => dateTime().withDefault(currentDateAndTime)();
  IntColumn get version => integer().withDefault(const Constant(1))();
}

class AppSettings extends Table with SyncMetadataColumns {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get key => text().unique()();
  TextColumn get value => text()();
  TextColumn get valueType => text().withDefault(const Constant('STRING'))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  IntColumn get createdBy => integer().nullable()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  IntColumn get updatedBy => integer().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
}

class BackupHistories extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get fileName => text()();
  TextColumn get operation => text()();
  TextColumn get checksum => text()();
  IntColumn get sizeBytes => integer()();
  IntColumn get schemaVersion => integer()();
  TextColumn get status => text()();
  IntColumn get createdBy => integer().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  IntColumn get version => integer().withDefault(const Constant(1))();
}

class SyncQueue extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get operationId => text().unique()();
  TextColumn get entityType => text()();
  TextColumn get entityKey => text()();
  TextColumn get operation => text().withDefault(const Constant('UPSERT'))();
  TextColumn get payload => text()();
  TextColumn get ownerEmail => text().nullable()();
  IntColumn get baseVersion => integer().withDefault(const Constant(0))();
  TextColumn get status => text().withDefault(const Constant('PENDING'))();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  TextColumn get lastError => text().nullable()();
  DateTimeColumn get nextRetryAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

class SyncStates extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  @override
  Set<Column<Object>> get primaryKey => {key};
}

class SyncConflicts extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get operationId => text()();
  TextColumn get entityType => text()();
  TextColumn get entityKey => text()();
  TextColumn get localPayload => text()();
  TextColumn get serverPayload => text().nullable()();
  IntColumn get serverVersion => integer().nullable()();
  TextColumn get resolution => text().withDefault(const Constant('PENDING'))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get resolvedAt => dateTime().nullable()();
}

class RemoteIdentities extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get entityType => text()();
  IntColumn get localId => integer()();
  TextColumn get entityKey => text()();
  IntColumn get serverVersion => integer().withDefault(const Constant(0))();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  @override
  List<Set<Column<Object>>> get uniqueKeys => [
    {entityType, localId},
    {entityType, entityKey},
  ];
}

@DriftDatabase(
  tables: [
    Users,
    Sessions,
    ProfilePhotos,
    Pregnancies,
    PregnancyAssignments,
    Appointments,
    AppointmentSlots,
    AppointmentEvents,
    Checkups,
    Articles,
    Notifications,
    NotificationPreferences,
    ChatThreads,
    Messages,
    AncSchedules,
    Referrals,
    ReferralEvents,
    SupplementLogs,
    ChecklistItems,
    FollowUpTasks,
    PostpartumFollowUps,
    ActivityLogs,
    AppSettings,
    BackupHistories,
    SyncQueue,
    SyncStates,
    SyncConflicts,
    RemoteIdentities,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase()
    : super(
        driftDatabase(
          name: 'sip_bumil_wabula',
          web: DriftWebOptions(
            sqlite3Wasm: Uri.parse('sqlite3.wasm'),
            driftWorker: Uri.parse('drift_worker.js'),
          ),
        ),
      );

  AppDatabase.forTesting(super.e);

  static const currentSchemaVersion = 21;

  @override
  int get schemaVersion => currentSchemaVersion;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
    onCreate: (m) async {
      await m.createAll();
      await _createIndexes();
      await _createRemoteIdIndexes();
      await _createSyncStatusIndexes();
    },
    onUpgrade: (m, from, to) async {
      if (from < 2) await m.createTable(activityLogs);
      if (from < 3) {
        await _addV3Columns(m);
        await m.createTable(sessions);
        await m.createTable(pregnancyAssignments);
        await m.createTable(appointmentSlots);
        await m.createTable(appointmentEvents);
        await m.createTable(notificationPreferences);
        await m.createTable(chatThreads);
        await m.createTable(ancSchedules);
        await m.createTable(referrals);
        await m.createTable(referralEvents);
        await m.createTable(supplementLogs);
        await m.createTable(checklistItems);
        await m.createTable(followUpTasks);
        await m.createTable(postpartumFollowUps);
        await m.createTable(appSettings);
        await m.createTable(backupHistories);
        await customStatement(
          "UPDATE appointments SET status = CASE status WHEN 'Menunggu' THEN 'PENDING' WHEN 'Disetujui' THEN 'APPROVED' WHEN 'Ditolak' THEN 'REJECTED' ELSE status END",
        );
        await _createIndexes(includeSync: false);
      }
      if (from < 4) {
        await m.createTable(syncQueue);
        await m.createTable(syncStates);
        await m.createTable(syncConflicts);
        await m.createTable(remoteIdentities);
        await _createIndexes();
      }
      if (from < 5) {
        await m.addColumn(users, users.onlineValidatedAt);
        await m.addColumn(users, users.offlineAccessExpiresAt);
      }
      if (from >= 3 && from < 6) {
        await m.addColumn(pregnancyAssignments, pregnancyAssignments.deletedAt);
        await m.addColumn(appSettings, appSettings.createdAt);
        await m.addColumn(appSettings, appSettings.deletedAt);
        await m.addColumn(appSettings, appSettings.createdBy);
      }
      if (from < 7) {
        await _addRemoteIdColumns(m);
        await _backfillRemoteIds();
        await _createRemoteIdIndexes();
      }
      if (from < 8) {
        await _addSyncStatusColumns();
        await _createSyncStatusIndexes();
      }
      if (from < 9) {
        await _addLocalVersionColumns();
      }
      if (from < 10) {
        await _addServerVersionColumns();
        await _backfillServerVersions();
      }
      if (from < 11) {
        await _addLastSyncedAtColumns();
        await _backfillLastSyncedAt();
      }
      if (from < 12) {
        await _addSyncErrorColumns();
      }
      if (from < 13) {
        await _addIsDeletedColumns();
        await _backfillIsDeleted();
      }
      if (from < 14) {
        await _addOperationIdColumns();
        await _backfillOperationIds();
      }
      if (from < 15) {
        await _migrateLocalOnlyStatus();
        await _createLocalOnlyCompatibilityTriggers();
      }
      if (from < 16) {
        await _migratePendingCreateStatus();
      }
      if (from < 17) {
        await _migratePendingUpdateStatus();
      }
      if (from < 18) {
        await _migratePendingDeleteStatus();
      }
      if (from < 19) {
        await _migrateFailedStatus();
      }
      if (from < 20) {
        if (await _tableExists('pregnancy_assignments') &&
            !await _columnExists('pregnancy_assignments', 'created_at')) {
          // SQLite rejects ALTER TABLE ADD COLUMN when the new column uses
          // a non-constant CURRENT_TIMESTAMP default and the legacy table
          // already contains rows. Rebuild transactionally so existing
          // assignments are copied and created_at receives its table default.
          await m.alterTable(
            TableMigration(
              pregnancyAssignments,
              newColumns: [pregnancyAssignments.createdAt],
            ),
          );
        }
        if (await _tableExists('checkups') &&
            !await _columnExists('checkups', 'revision_of_id'))
          await m.addColumn(checkups, checkups.revisionOfId);
        if (await _tableExists('checkups') &&
            !await _columnExists('checkups', 'revision_number'))
          await m.addColumn(checkups, checkups.revisionNumber);
        if (await _tableExists('checkups') &&
            !await _columnExists('checkups', 'superseded_at'))
          await m.addColumn(checkups, checkups.supersededAt);
        if (await _tableExists('notifications') &&
            !await _columnExists('notifications', 'updated_at'))
          await m.addColumn(notifications, notifications.updatedAt);
        if (await _tableExists('notifications') &&
            !await _columnExists('notifications', 'updated_by'))
          await m.addColumn(notifications, notifications.updatedBy);
        if (await _tableExists('chat_threads') &&
            !await _columnExists('chat_threads', 'updated_by'))
          await m.addColumn(chatThreads, chatThreads.updatedBy);
        if (await _tableExists('chat_threads') &&
            !await _columnExists('chat_threads', 'deleted_at'))
          await m.addColumn(chatThreads, chatThreads.deletedAt);
        if (await _tableExists('messages') &&
            !await _columnExists('messages', 'client_message_id'))
          await m.addColumn(messages, messages.clientMessageId);
        if (await _tableExists('messages') &&
            !await _columnExists('messages', 'delivered_at'))
          await m.addColumn(messages, messages.deliveredAt);
        if (await _tableExists('postpartum_follow_ups') &&
            !await _columnExists('postpartum_follow_ups', 'deleted_at'))
          await m.addColumn(postpartumFollowUps, postpartumFollowUps.deletedAt);
        if (await _tableExists('postpartum_follow_ups') &&
            !await _columnExists('postpartum_follow_ups', 'is_active'))
          await m.addColumn(postpartumFollowUps, postpartumFollowUps.isActive);
        if (await _tableExists('messages')) {
          await customStatement(
            'CREATE UNIQUE INDEX IF NOT EXISTS idx_messages_client_message_id '
            'ON messages(client_message_id) WHERE client_message_id IS NOT NULL',
          );
        }
      }
      if (from < 21) {
        await m.createTable(profilePhotos);
      }
    },
  );

  Future<void> _addV3Columns(Migrator m) async {
    for (final column in [
      users.passwordSalt,
      users.isActive,
      users.failedLoginAttempts,
      users.lockedUntil,
      users.consentAcceptedAt,
      users.createdAt,
      users.updatedAt,
      users.deletedAt,
      users.createdBy,
      users.updatedBy,
      users.version,
    ]) {
      await m.addColumn(users, column);
    }
    for (final column in [
      pregnancies.completedAt,
      pregnancies.deliveryOutcome,
      pregnancies.postpartumStatus,
      pregnancies.createdAt,
      pregnancies.updatedAt,
      pregnancies.deletedAt,
      pregnancies.createdBy,
      pregnancies.updatedBy,
      pregnancies.version,
      pregnancies.isActive,
    ]) {
      await m.addColumn(pregnancies, column);
    }
    for (final column in [
      appointments.endAt,
      appointments.cancellationReason,
      appointments.rescheduledFromId,
      appointments.updatedAt,
      appointments.deletedAt,
      appointments.createdBy,
      appointments.updatedBy,
      appointments.version,
      appointments.isActive,
    ]) {
      await m.addColumn(appointments, column);
    }
    for (final column in [
      checkups.correctionReason,
      checkups.createdAt,
      checkups.updatedAt,
      checkups.deletedAt,
      checkups.createdBy,
      checkups.updatedBy,
      checkups.version,
      checkups.isActive,
    ]) {
      await m.addColumn(checkups, column);
    }
    for (final column in [
      articles.createdAt,
      articles.updatedAt,
      articles.deletedAt,
      articles.createdBy,
      articles.updatedBy,
      articles.version,
      articles.isActive,
    ]) {
      await m.addColumn(articles, column);
    }
    for (final column in [
      notifications.type,
      notifications.readAt,
      notifications.deletedAt,
      notifications.createdBy,
      notifications.version,
    ]) {
      await m.addColumn(notifications, column);
    }
    for (final column in [
      messages.threadId,
      messages.messageType,
      messages.status,
      messages.readAt,
      messages.deletedAt,
      messages.createdBy,
      messages.version,
    ]) {
      await m.addColumn(messages, column);
    }
    for (final column in [activityLogs.actorId, activityLogs.version]) {
      await m.addColumn(activityLogs, column);
    }
  }

  Future<void> _createIndexes({bool includeSync = true}) async {
    final statements = <String>[
      'CREATE INDEX IF NOT EXISTS idx_users_role_active ON users(role, is_active)',
      'CREATE INDEX IF NOT EXISTS idx_appointments_midwife_time ON appointments(midwife_id, requested_at)',
      'CREATE INDEX IF NOT EXISTS idx_anc_midwife_time ON anc_schedules(midwife_id, scheduled_at)',
      'CREATE INDEX IF NOT EXISTS idx_referrals_status ON referrals(status, referred_at)',
      'CREATE INDEX IF NOT EXISTS idx_messages_thread_time ON messages(thread_id, sent_at)',
      'CREATE INDEX IF NOT EXISTS idx_notifications_user_read ON notifications(user_id, is_read)',
      'CREATE INDEX IF NOT EXISTS idx_audit_time ON activity_logs(occurred_at)',
    ];
    if (includeSync) {
      statements.addAll([
        'CREATE INDEX IF NOT EXISTS idx_sync_queue_status ON sync_queue(status, next_retry_at)',
        'CREATE INDEX IF NOT EXISTS idx_sync_conflicts_resolution ON sync_conflicts(resolution)',
      ]);
    }
    for (final sql in statements) {
      await customStatement(sql);
    }
    if (await _tableExists('messages') &&
        await _columnExists('messages', 'client_message_id')) {
      await customStatement(
        'CREATE UNIQUE INDEX IF NOT EXISTS idx_messages_client_message_id '
        'ON messages(client_message_id) WHERE client_message_id IS NOT NULL',
      );
    }
  }

  Future<void> _createRemoteIdIndexes() async {
    for (final table in [
      'users',
      'pregnancies',
      'pregnancy_assignments',
      'appointments',
      'checkups',
      'articles',
      'notifications',
      'chat_threads',
      'messages',
      'anc_schedules',
      'referrals',
      'postpartum_follow_ups',
      'activity_logs',
      'app_settings',
    ]) {
      if (!await _tableExists(table)) continue;
      await customStatement(
        'CREATE UNIQUE INDEX IF NOT EXISTS idx_${table}_remote_id '
        'ON $table(remote_id) WHERE remote_id IS NOT NULL',
      );
    }
  }

  Future<void> _createSyncStatusIndexes() async {
    for (final table in _syncEntityTables) {
      if (!await _tableExists(table) ||
          !await _columnExists(table, 'sync_status')) {
        continue;
      }
      await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_${table}_sync_status '
        'ON $table(sync_status)',
      );
    }
  }

  Future<void> _addSyncStatusColumns() async {
    for (final table in _syncEntityTables) {
      if (!await _tableExists(table) ||
          await _columnExists(table, 'sync_status')) {
        continue;
      }
      await customStatement(
        "ALTER TABLE $table ADD COLUMN sync_status TEXT NOT NULL DEFAULT 'PENDING'",
      );
    }
  }

  Future<void> _addLocalVersionColumns() async {
    for (final table in _syncEntityTables) {
      if (!await _tableExists(table) ||
          await _columnExists(table, 'local_version')) {
        continue;
      }
      await customStatement(
        'ALTER TABLE $table ADD COLUMN local_version INTEGER NOT NULL DEFAULT 1',
      );
    }
  }

  Future<void> _addServerVersionColumns() async {
    for (final table in _syncEntityTables) {
      if (!await _tableExists(table) ||
          await _columnExists(table, 'server_version')) {
        continue;
      }
      await customStatement(
        'ALTER TABLE $table ADD COLUMN server_version INTEGER NOT NULL DEFAULT 0',
      );
    }
  }

  Future<void> _backfillServerVersions() async {
    if (!await _tableExists('remote_identities')) return;
    const mappings = {
      'users': 'user',
      'appointments': 'appointment',
      'checkups': 'checkup',
      'articles': 'article',
      'messages': 'message',
      'anc_schedules': 'anc',
      'referrals': 'referral',
      'activity_logs': 'activity',
    };
    for (final entry in mappings.entries) {
      if (!await _tableExists(entry.key) ||
          !await _columnExists(entry.key, 'server_version')) {
        continue;
      }
      await customStatement(
        'UPDATE ${entry.key} SET server_version = COALESCE(('
        'SELECT server_version FROM remote_identities '
        'WHERE entity_type = ? AND local_id = ${entry.key}.id LIMIT 1), 0)',
        [entry.value],
      );
    }
  }

  Future<void> _addLastSyncedAtColumns() async {
    for (final table in _syncEntityTables) {
      if (!await _tableExists(table) ||
          await _columnExists(table, 'last_synced_at')) {
        continue;
      }
      await customStatement(
        'ALTER TABLE $table ADD COLUMN last_synced_at INTEGER NULL',
      );
    }
  }

  Future<void> _backfillLastSyncedAt() async {
    if (!await _tableExists('remote_identities')) return;
    const mappings = {
      'users': 'user',
      'appointments': 'appointment',
      'checkups': 'checkup',
      'articles': 'article',
      'messages': 'message',
      'anc_schedules': 'anc',
      'referrals': 'referral',
      'activity_logs': 'activity',
    };
    for (final entry in mappings.entries) {
      if (!await _tableExists(entry.key) ||
          !await _columnExists(entry.key, 'last_synced_at')) {
        continue;
      }
      await customStatement(
        'UPDATE ${entry.key} SET last_synced_at = ('
        'SELECT updated_at FROM remote_identities '
        'WHERE entity_type = ? AND local_id = ${entry.key}.id '
        'AND server_version > 0 LIMIT 1)',
        [entry.value],
      );
    }
  }

  Future<void> _addSyncErrorColumns() async {
    for (final table in _syncEntityTables) {
      if (!await _tableExists(table) ||
          await _columnExists(table, 'sync_error')) {
        continue;
      }
      await customStatement(
        'ALTER TABLE $table ADD COLUMN sync_error TEXT NULL',
      );
    }
  }

  Future<void> _addIsDeletedColumns() async {
    for (final table in _syncEntityTables) {
      if (!await _tableExists(table) ||
          await _columnExists(table, 'is_deleted')) {
        continue;
      }
      await customStatement(
        'ALTER TABLE $table ADD COLUMN is_deleted INTEGER NOT NULL DEFAULT 0',
      );
    }
  }

  Future<void> _backfillIsDeleted() async {
    for (final table in _syncEntityTables) {
      if (!await _tableExists(table) ||
          !await _columnExists(table, 'is_deleted') ||
          !await _columnExists(table, 'deleted_at')) {
        continue;
      }
      await customStatement(
        'UPDATE $table SET is_deleted = CASE '
        'WHEN deleted_at IS NULL THEN 0 ELSE 1 END',
      );
    }
  }

  Future<void> _addOperationIdColumns() async {
    for (final table in _syncEntityTables) {
      if (!await _tableExists(table) ||
          await _columnExists(table, 'operation_id')) {
        continue;
      }
      await customStatement(
        'ALTER TABLE $table ADD COLUMN operation_id TEXT NULL',
      );
    }
  }

  Future<void> _backfillOperationIds() async {
    if (!await _tableExists('remote_identities') ||
        !await _tableExists('sync_queue')) {
      return;
    }
    const mappings = {
      'users': 'user',
      'appointments': 'appointment',
      'checkups': 'checkup',
      'articles': 'article',
      'messages': 'message',
      'anc_schedules': 'anc',
      'referrals': 'referral',
      'activity_logs': 'activity',
    };
    for (final entry in mappings.entries) {
      if (!await _tableExists(entry.key) ||
          !await _columnExists(entry.key, 'operation_id')) {
        continue;
      }
      await customStatement(
        'UPDATE ${entry.key} SET operation_id = ('
        'SELECT q.operation_id FROM remote_identities r '
        'JOIN sync_queue q ON q.entity_type = r.entity_type '
        'AND q.entity_key = r.entity_key '
        'WHERE r.entity_type = ? AND r.local_id = ${entry.key}.id '
        "AND q.status IN ('PENDING','PROCESSING','FAILED','CONFLICT') "
        'ORDER BY q.created_at DESC, q.id DESC LIMIT 1) '
        'WHERE EXISTS ('
        'SELECT 1 FROM remote_identities r '
        'JOIN sync_queue q ON q.entity_type = r.entity_type '
        'AND q.entity_key = r.entity_key '
        'WHERE r.entity_type = ? AND r.local_id = ${entry.key}.id '
        "AND q.status IN ('PENDING','PROCESSING','FAILED','CONFLICT'))",
        [entry.value, entry.value],
      );
    }
  }

  Future<void> _migrateLocalOnlyStatus() async {
    const mappings = {
      'users': 'user',
      'appointments': 'appointment',
      'checkups': 'checkup',
      'articles': 'article',
      'messages': 'message',
      'anc_schedules': 'anc',
      'referrals': 'referral',
      'activity_logs': 'activity',
    };
    final hasOutbox =
        await _tableExists('remote_identities') &&
        await _tableExists('sync_queue');
    for (final table in _syncEntityTables) {
      if (!await _tableExists(table) ||
          !await _columnExists(table, 'sync_status')) {
        continue;
      }
      final entityType = mappings[table];
      if (!hasOutbox || entityType == null) {
        await customStatement(
          "UPDATE $table SET sync_status = 'LOCAL_ONLY' "
          "WHERE sync_status = 'PENDING'",
        );
        continue;
      }
      await customStatement(
        "UPDATE $table SET sync_status = 'LOCAL_ONLY' "
        "WHERE sync_status = 'PENDING' AND NOT EXISTS ("
        'SELECT 1 FROM remote_identities r '
        'JOIN sync_queue q ON q.entity_type = r.entity_type '
        'AND q.entity_key = r.entity_key '
        'WHERE r.entity_type = ? AND r.local_id = $table.id '
        "AND q.status IN ('PENDING','PROCESSING','FAILED','CONFLICT'))",
        [entityType],
      );
    }
  }

  Future<void> _createLocalOnlyCompatibilityTriggers() async {
    for (final table in _syncEntityTables) {
      if (!await _tableExists(table) ||
          !await _columnExists(table, 'sync_status') ||
          !await _columnExists(table, 'operation_id')) {
        continue;
      }
      await customStatement(
        'CREATE TRIGGER IF NOT EXISTS ${table}_local_only_after_insert '
        'AFTER INSERT ON $table '
        "WHEN NEW.sync_status = 'PENDING' AND NEW.operation_id IS NULL "
        'BEGIN '
        "UPDATE $table SET sync_status = 'LOCAL_ONLY' WHERE id = NEW.id; "
        'END',
      );
    }
  }

  Future<void> _migratePendingCreateStatus() async {
    if (!await _tableExists('remote_identities') ||
        !await _columnExists('remote_identities', 'server_version') ||
        !await _tableExists('sync_queue')) {
      return;
    }
    const mappings = {
      'users': 'user',
      'appointments': 'appointment',
      'checkups': 'checkup',
      'articles': 'article',
      'messages': 'message',
      'anc_schedules': 'anc',
      'referrals': 'referral',
      'activity_logs': 'activity',
    };
    for (final entry in mappings.entries) {
      if (!await _tableExists(entry.key) ||
          !await _columnExists(entry.key, 'sync_status')) {
        continue;
      }
      await customStatement(
        "UPDATE ${entry.key} SET sync_status = 'PENDING_CREATE' "
        "WHERE sync_status = 'PENDING' AND EXISTS ("
        'SELECT 1 FROM remote_identities r '
        'JOIN sync_queue q ON q.entity_type = r.entity_type '
        'AND q.entity_key = r.entity_key '
        'WHERE r.entity_type = ? AND r.local_id = ${entry.key}.id '
        "AND r.server_version = 0 AND q.status IN ('PENDING','PROCESSING','FAILED'))",
        [entry.value],
      );
    }
  }

  Future<void> _migratePendingUpdateStatus() async {
    if (!await _tableExists('remote_identities') ||
        !await _columnExists('remote_identities', 'server_version') ||
        !await _tableExists('sync_queue') ||
        !await _columnExists('sync_queue', 'operation')) {
      return;
    }
    const mappings = {
      'users': 'user',
      'appointments': 'appointment',
      'checkups': 'checkup',
      'articles': 'article',
      'messages': 'message',
      'anc_schedules': 'anc',
      'referrals': 'referral',
      'activity_logs': 'activity',
    };
    for (final entry in mappings.entries) {
      if (!await _tableExists(entry.key) ||
          !await _columnExists(entry.key, 'sync_status')) {
        continue;
      }
      await customStatement(
        "UPDATE ${entry.key} SET sync_status = 'PENDING_UPDATE' "
        "WHERE sync_status = 'PENDING' AND EXISTS ("
        'SELECT 1 FROM remote_identities r '
        'JOIN sync_queue q ON q.entity_type = r.entity_type '
        'AND q.entity_key = r.entity_key '
        'WHERE r.entity_type = ? AND r.local_id = ${entry.key}.id '
        "AND r.server_version > 0 AND q.operation = 'UPSERT' "
        "AND q.status IN ('PENDING','PROCESSING','FAILED'))",
        [entry.value],
      );
    }
  }

  Future<void> _migratePendingDeleteStatus() async {
    if (!await _tableExists('remote_identities') ||
        !await _tableExists('sync_queue') ||
        !await _columnExists('sync_queue', 'operation')) {
      return;
    }
    const mappings = {
      'users': 'user',
      'appointments': 'appointment',
      'checkups': 'checkup',
      'articles': 'article',
      'messages': 'message',
      'anc_schedules': 'anc',
      'referrals': 'referral',
      'activity_logs': 'activity',
    };
    for (final entry in mappings.entries) {
      if (!await _tableExists(entry.key) ||
          !await _columnExists(entry.key, 'sync_status')) {
        continue;
      }
      await customStatement(
        "UPDATE ${entry.key} SET sync_status = 'PENDING_DELETE' "
        "WHERE sync_status IN ('PENDING','PENDING_CREATE','PENDING_UPDATE') "
        'AND EXISTS ('
        'SELECT 1 FROM remote_identities r '
        'JOIN sync_queue q ON q.entity_type = r.entity_type '
        'AND q.entity_key = r.entity_key '
        'WHERE r.entity_type = ? AND r.local_id = ${entry.key}.id '
        "AND q.operation = 'DELETE' "
        "AND q.status IN ('PENDING','PROCESSING','FAILED'))",
        [entry.value],
      );
    }
  }

  Future<void> _migrateFailedStatus() async {
    for (final table in _syncEntityTables) {
      if (!await _tableExists(table) ||
          !await _columnExists(table, 'sync_status')) {
        continue;
      }
      await customStatement(
        "UPDATE $table SET sync_status = 'FAILED' "
        "WHERE sync_status = 'ERROR'",
      );
    }
  }

  static const _syncEntityTables = [
    'users',
    'pregnancies',
    'pregnancy_assignments',
    'appointments',
    'checkups',
    'articles',
    'notifications',
    'chat_threads',
    'messages',
    'anc_schedules',
    'referrals',
    'postpartum_follow_ups',
    'activity_logs',
    'app_settings',
  ];

  Future<void> _backfillRemoteIds() async {
    if (!await _tableExists('remote_identities')) return;
    const mappings = {
      'users': 'user',
      'appointments': 'appointment',
      'checkups': 'checkup',
      'articles': 'article',
      'messages': 'message',
      'anc_schedules': 'anc',
      'referrals': 'referral',
      'activity_logs': 'activity',
    };
    for (final entry in mappings.entries) {
      if (!await _tableExists(entry.key)) continue;
      await customStatement(
        'UPDATE ${entry.key} SET remote_id = ('
        'SELECT substr(entity_key, instr(entity_key, \':\') + 1) '
        'FROM remote_identities WHERE entity_type = ? '
        'AND local_id = ${entry.key}.id '
        'AND length(substr(entity_key, instr(entity_key, \':\') + 1)) = 36 '
        'LIMIT 1) WHERE remote_id IS NULL',
        [entry.value],
      );
    }
  }

  Future<void> _addRemoteIdColumns(Migrator m) async {
    if (await _needsRemoteId('users')) await m.addColumn(users, users.remoteId);
    if (await _needsRemoteId('pregnancies')) {
      await m.addColumn(pregnancies, pregnancies.remoteId);
    }
    if (await _needsRemoteId('pregnancy_assignments')) {
      await m.addColumn(pregnancyAssignments, pregnancyAssignments.remoteId);
    }
    if (await _needsRemoteId('appointments')) {
      await m.addColumn(appointments, appointments.remoteId);
    }
    if (await _needsRemoteId('checkups')) {
      await m.addColumn(checkups, checkups.remoteId);
    }
    if (await _needsRemoteId('articles')) {
      await m.addColumn(articles, articles.remoteId);
    }
    if (await _needsRemoteId('notifications')) {
      await m.addColumn(notifications, notifications.remoteId);
    }
    if (await _needsRemoteId('chat_threads')) {
      await m.addColumn(chatThreads, chatThreads.remoteId);
    }
    if (await _needsRemoteId('messages')) {
      await m.addColumn(messages, messages.remoteId);
    }
    if (await _needsRemoteId('anc_schedules')) {
      await m.addColumn(ancSchedules, ancSchedules.remoteId);
    }
    if (await _needsRemoteId('referrals')) {
      await m.addColumn(referrals, referrals.remoteId);
    }
    if (await _needsRemoteId('postpartum_follow_ups')) {
      await m.addColumn(postpartumFollowUps, postpartumFollowUps.remoteId);
    }
    if (await _needsRemoteId('activity_logs')) {
      await m.addColumn(activityLogs, activityLogs.remoteId);
    }
    if (await _needsRemoteId('app_settings')) {
      await m.addColumn(appSettings, appSettings.remoteId);
    }
  }

  Future<bool> _needsRemoteId(String table) async =>
      await _tableExists(table) && !await _columnExists(table, 'remote_id');

  Future<bool> _columnExists(String table, String column) async =>
      (await customSelect(
        'PRAGMA table_info("$table")',
      ).get()).any((row) => row.read<String>('name') == column);

  Future<bool> _tableExists(String table) async =>
      (await customSelect(
        "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = ? LIMIT 1",
        variables: [Variable.withString(table)],
      ).getSingleOrNull()) !=
      null;
}
