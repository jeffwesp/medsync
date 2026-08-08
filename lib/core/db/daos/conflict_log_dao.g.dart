// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'conflict_log_dao.dart';

// ignore_for_file: type=lint
mixin _$ConflictLogDaoMixin on DatabaseAccessor<AppDatabase> {
  $ConflictLogTable get conflictLog => attachedDatabase.conflictLog;
  ConflictLogDaoManager get managers => ConflictLogDaoManager(this);
}

class ConflictLogDaoManager {
  final _$ConflictLogDaoMixin _db;
  ConflictLogDaoManager(this._db);
  $$ConflictLogTableTableManager get conflictLog =>
      $$ConflictLogTableTableManager(_db.attachedDatabase, _db.conflictLog);
}
