// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'patients_dao.dart';

// ignore_for_file: type=lint
mixin _$PatientsDaoMixin on DatabaseAccessor<AppDatabase> {
  $PatientsTable get patients => attachedDatabase.patients;
  $SyncQueueTable get syncQueue => attachedDatabase.syncQueue;
  $UsersTable get users => attachedDatabase.users;
  $VisitsTable get visits => attachedDatabase.visits;
  $VitalsTable get vitals => attachedDatabase.vitals;
  PatientsDaoManager get managers => PatientsDaoManager(this);
}

class PatientsDaoManager {
  final _$PatientsDaoMixin _db;
  PatientsDaoManager(this._db);
  $$PatientsTableTableManager get patients =>
      $$PatientsTableTableManager(_db.attachedDatabase, _db.patients);
  $$SyncQueueTableTableManager get syncQueue =>
      $$SyncQueueTableTableManager(_db.attachedDatabase, _db.syncQueue);
  $$UsersTableTableManager get users =>
      $$UsersTableTableManager(_db.attachedDatabase, _db.users);
  $$VisitsTableTableManager get visits =>
      $$VisitsTableTableManager(_db.attachedDatabase, _db.visits);
  $$VitalsTableTableManager get vitals =>
      $$VitalsTableTableManager(_db.attachedDatabase, _db.vitals);
}
