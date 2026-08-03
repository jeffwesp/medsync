import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:medsync/core/db/app_database.dart';

/// Singleton provider for [AppDatabase].
/// All features access the database through this provider.
final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});
