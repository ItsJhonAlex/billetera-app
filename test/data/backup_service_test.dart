import 'dart:convert';

import 'package:billetera/data/backup/backup_service.dart';
import 'package:billetera/data/database/app_database.dart';
import 'package:billetera/data/repositories/wallet_repository.dart';
import 'package:billetera/domain/enums.dart';
import 'package:billetera/domain/transaction_validation.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late WalletRepository repo;
  late BackupService backup;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = WalletRepository(db);
    backup = BackupService(db);
  });

  tearDown(() async => db.close());

  test('round-trip: exportar y reimportar reemplaza y conserva los datos',
      () async {
    final accId = await repo.createAccount(
        name: 'Banco', type: AccountType.banco, initialBalanceMinor: 50000);
    final cat = (await db.categoriesDao.getAll())
        .firstWhere((c) => c.kind == CategoryKind.gasto);
    await repo.createTransaction(
      draft: TransactionDraft(
        type: TransactionType.gasto,
        amountMinor: 1234,
        accountId: accId,
        categoryId: cat.id,
      ),
      date: DateTime(2026, 3, 1),
      note: 'café',
    );
    final debtId = await repo.createDebt(
      direction: DebtDirection.owe,
      counterpartType: DebtCounterpart.person,
      personName: 'Juan',
      currency: 'CUP',
      amountMinor: 100000,
      note: 'préstamo',
      dueDate: DateTime(2026, 8, 1),
    );
    await repo.payDebt(
      debtId: debtId,
      amountMinor: 25000,
      date: DateTime(2026, 6, 1),
    );

    final json = await backup.exportJson(now: DateTime(2026, 6, 17));

    // Cambiar el estado: cuenta y deuda extras que NO deben sobrevivir al import.
    await repo.createAccount(name: 'Extra', type: AccountType.efectivo);
    await repo.createDebt(
      direction: DebtDirection.lent,
      counterpartType: DebtCounterpart.person,
      personName: 'ExtraDebt',
      currency: 'CUP',
      amountMinor: 1,
    );
    expect((await db.accountsDao.getAll()).length, 2);
    expect((await db.debtsDao.getActive()).length, 2);

    await backup.importJson(json);

    final accounts = await db.accountsDao.getAll();
    expect(accounts.length, 1, reason: 'el import reemplaza todo');
    expect(accounts.single.name, 'Banco');
    expect(accounts.single.initialBalanceMinor, 50000);

    final txns = await db.transactionsDao.watchAll().first;
    expect(txns.length, 1);
    expect(txns.single.amountMinor, 1234);
    expect(txns.single.note, 'café');

    final debts = await db.debtsDao.getActive();
    expect(debts.length, 1, reason: 'las deudas deben sobrevivir al backup');
    expect(debts.single.id, debtId);
    expect(debts.single.personName, 'Juan');
    expect(debts.single.originalAmountMinor, 100000);
    expect(debts.single.outstandingMinor, 75000);
    expect(debts.single.note, 'préstamo');
  });

  test('importJson acepta backups sin clave debts (compatibilidad)', () async {
    final accId = await repo.createAccount(
        name: 'Banco', type: AccountType.banco, initialBalanceMinor: 1000);
    await repo.createDebt(
      direction: DebtDirection.lent,
      counterpartType: DebtCounterpart.person,
      personName: 'Ana',
      currency: 'CUP',
      amountMinor: 5000,
    );

    final exported = jsonDecode(
      await backup.exportJson(now: DateTime(2026, 6, 17)),
    ) as Map<String, dynamic>;
    (exported['data'] as Map<String, dynamic>).remove('debts');

    await backup.importJson(jsonEncode(exported));

    expect((await db.accountsDao.getAll()).single.id, accId);
    expect(await db.debtsDao.getActive(), isEmpty);
  });

  test('importJson rechaza un archivo que no es de Billetera', () async {
    expect(
      () => backup.importJson('{"app":"otra","schemaVersion":4,"data":{}}'),
      throwsA(isA<FormatException>()),
    );
  });

  test('importJson rechaza un esquema más nuevo que la app', () async {
    expect(
      () => backup.importJson('{"app":"billetera","schemaVersion":999,"data":{}}'),
      throwsA(isA<FormatException>()),
    );
  });

  test('importJson acepta un esquema más antiguo (claves faltantes = vacío)',
      () async {
    await repo.createAccount(name: 'Vieja', type: AccountType.efectivo);
    await repo.createDebt(
      direction: DebtDirection.owe,
      counterpartType: DebtCounterpart.person,
      personName: 'X',
      currency: 'CUP',
      amountMinor: 100,
    );

    final payload = {
      'app': 'billetera',
      'schemaVersion': 4,
      'data': {
        'currencies': (await db.select(db.currencies).get())
            .map((e) => e.toJson())
            .toList(),
        'accounts': (await db.select(db.accounts).get())
            .map((e) => e.toJson())
            .toList(),
        'categories': (await db.select(db.categories).get())
            .map((e) => e.toJson())
            .toList(),
      },
    };

    await backup.importJson(jsonEncode(payload));

    expect((await db.accountsDao.getAll()).length, 1);
    expect(await db.debtsDao.getActive(), isEmpty);
    expect(await db.transactionsDao.watchAll().first, isEmpty);
  });

  test('importJson rechaza texto inválido', () async {
    expect(
      () => backup.importJson('no es json'),
      throwsA(isA<FormatException>()),
    );
  });
}
