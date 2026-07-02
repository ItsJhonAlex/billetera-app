part of '../app_database.dart';

/// Acceso a la tabla de deudas y préstamos.
@DriftAccessor(tables: [Debts])
class DebtsDao extends DatabaseAccessor<AppDatabase> with _$DebtsDaoMixin {
  DebtsDao(super.db);

  /// Deudas no archivadas, de la más reciente a la más antigua.
  Stream<List<DebtRow>> watchActive() {
    return (select(debts)
          ..where((d) => d.archived.equals(false))
          ..orderBy([(d) => OrderingTerm.desc(d.createdAt)]))
        .watch();
  }

  Future<List<DebtRow>> getActive() {
    return (select(debts)..where((d) => d.archived.equals(false))).get();
  }

  Future<DebtRow?> getById(String id) {
    return (select(debts)..where((d) => d.id.equals(id))).getSingleOrNull();
  }

  Future<void> upsert(DebtsCompanion debt) {
    return into(debts).insertOnConflictUpdate(debt);
  }

  Future<void> archive(String id, DateTime now) {
    return (update(debts)..where((d) => d.id.equals(id))).write(
      DebtsCompanion(archived: const Value(true), updatedAt: Value(now)),
    );
  }
}
