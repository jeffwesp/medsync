// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'vitals_dao.dart';

// ignore_for_file: type=lint
mixin _$VitalsDaoMixin on DatabaseAccessor<AppDatabase> {
  $PatientsTable get patients => attachedDatabase.patients;
  $UsersTable get users => attachedDatabase.users;
  $VisitsTable get visits => attachedDatabase.visits;
  $VitalsTable get vitals => attachedDatabase.vitals;
  $SyncQueueTable get syncQueue => attachedDatabase.syncQueue;
  VitalsDaoManager get managers => VitalsDaoManager(this);
}

class VitalsDaoManager {
  final _$VitalsDaoMixin _db;
  VitalsDaoManager(this._db);
  $$PatientsTableTableManager get patients =>
      $$PatientsTableTableManager(_db.attachedDatabase, _db.patients);
  $$UsersTableTableManager get users =>
      $$UsersTableTableManager(_db.attachedDatabase, _db.users);
  $$VisitsTableTableManager get visits =>
      $$VisitsTableTableManager(_db.attachedDatabase, _db.visits);
  $$VitalsTableTableManager get vitals =>
      $$VitalsTableTableManager(_db.attachedDatabase, _db.vitals);
  $$SyncQueueTableTableManager get syncQueue =>
      $$SyncQueueTableTableManager(_db.attachedDatabase, _db.syncQueue);
}
