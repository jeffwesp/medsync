// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'visits_dao.dart';

// ignore_for_file: type=lint
mixin _$VisitsDaoMixin on DatabaseAccessor<AppDatabase> {
  $PatientsTable get patients => attachedDatabase.patients;
  $UsersTable get users => attachedDatabase.users;
  $VisitsTable get visits => attachedDatabase.visits;
  $SyncQueueTable get syncQueue => attachedDatabase.syncQueue;
  VisitsDaoManager get managers => VisitsDaoManager(this);
}

class VisitsDaoManager {
  final _$VisitsDaoMixin _db;
  VisitsDaoManager(this._db);
  $$PatientsTableTableManager get patients =>
      $$PatientsTableTableManager(_db.attachedDatabase, _db.patients);
  $$UsersTableTableManager get users =>
      $$UsersTableTableManager(_db.attachedDatabase, _db.users);
  $$VisitsTableTableManager get visits =>
      $$VisitsTableTableManager(_db.attachedDatabase, _db.visits);
  $$SyncQueueTableTableManager get syncQueue =>
      $$SyncQueueTableTableManager(_db.attachedDatabase, _db.syncQueue);
}
