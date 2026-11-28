import 'package:billetera/data/database/app_database.dart';
import 'package:billetera/data/repositories/wallet_repository.dart';
import 'package:billetera/domain/balance.dart';
import 'package:billetera/domain/enums.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late WalletRepository repo;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = WalletRepository(db);
  });

  tearDown(() async => db.close());

  Future<int> balanceOf(String accountId, int initial) async {
    final txns = await db.transactionsDao.watchAll().first;
    return computeAccountBalance(
      accountId: accountId,
      initialBalanceMinor: initial,
      entries: txns.map((t) => BalanceEntry(
            type: t.type,
            amountMinor: t.amountMinor,
            accountId: t.accountId,
            transferAccountId: t.transferAccountId,
            transferAmountMinor: t.transferAmountMinor,
          )),
    );
  }

  test('crear deuda a persona sin movimiento no toca saldos', () async {
    final id = await repo.createDebt(
      direction: DebtDirection.owe,
      counterpartType: DebtCounterpart.person,
      personName: 'Juan',
      currency: 'CUP',
      amountMinor: 100000,
    );
    final debt = await db.debtsDao.getById(id);
    expect(debt!.outstandingMinor, 100000);
    expect(await db.transactionsDao.watchAll().first, isEmpty);
  });

  test('abonar una deuda (owe) con cuenta crea un gasto y baja el pendiente',
      () async {
    final acc = await repo.createAccount(
        name: 'Efectivo', type: AccountType.efectivo, initialBalanceMinor: 50000);
    final id = await repo.createDebt(
      direction: DebtDirection.owe,
      counterpartType: DebtCounterpart.person,
      personName: 'Juan',
      currency: 'CUP',
      amountMinor: 100000,
    );

    await repo.payDebt(
        debtId: id, amountMinor: 30000, movementAccountId: acc, date: DateTime(2026, 6, 1));

    final debt = await db.debtsDao.getById(id);
    expect(debt!.outstandingMinor, 70000);
    // Un gasto de 30000 bajó el saldo de la cuenta.
    expect(await balanceOf(acc, 50000), 20000);
    final txn = (await db.transactionsDao.watchAll().first).single;
    expect(txn.categoryId, isNotNull, reason: 'gasto de deuda lleva categoría');
    final cat = await db.categoriesDao.getAll();
    expect(
      cat.firstWhere((c) => c.id == txn.categoryId).name,
      'Deudas',
    );
  });

  test('abonar un préstamo (lent) con cuenta crea un ingreso', () async {
    final acc = await repo.createAccount(
        name: 'Banco', type: AccountType.banco, initialBalanceMinor: 0);
    final id = await repo.createDebt(
      direction: DebtDirection.lent,
      counterpartType: DebtCounterpart.person,
      personName: 'María',
      currency: 'CUP',
      amountMinor: 80000,
    );

    await repo.payDebt(
        debtId: id, amountMinor: 80000, movementAccountId: acc, date: DateTime(2026, 6, 1));

    final debt = await db.debtsDao.getById(id);
    expect(debt!.outstandingMinor, 0); // pagada
    expect(await balanceOf(acc, 0), 80000); // entró el dinero
  });

  test('payDebt rechaza abono mayor al pendiente y no muta nada', () async {
    final acc = await repo.createAccount(
        name: 'Efectivo', type: AccountType.efectivo, initialBalanceMinor: 50000);
    final id = await repo.createDebt(
      direction: DebtDirection.owe,
      counterpartType: DebtCounterpart.person,
      personName: 'Juan',
      currency: 'CUP',
      amountMinor: 10000,
    );

    await expectLater(
      repo.payDebt(
        debtId: id,
        amountMinor: 10001,
        movementAccountId: acc,
        date: DateTime(2026, 6, 1),
      ),
      throwsA(isA<ArgumentError>()),
    );

    final debt = await db.debtsDao.getById(id);
    expect(debt!.outstandingMinor, 10000);
    expect(await db.transactionsDao.watchAll().first, isEmpty);
    expect(await balanceOf(acc, 50000), 50000);
  });

  test('createDebt con cuenta inexistente no deja deuda huérfana', () async {
    await expectLater(
      repo.createDebt(
        direction: DebtDirection.owe,
        counterpartType: DebtCounterpart.person,
        personName: 'Juan',
        currency: 'CUP',
        amountMinor: 100000,
        movementAccountId: 'cuenta-que-no-existe',
        movementDate: DateTime(2026, 6, 1),
      ),
      throwsA(isA<ArgumentError>()),
    );
    expect(await db.debtsDao.getActive(), isEmpty);
    expect(await db.transactionsDao.watchAll().first, isEmpty);
  });

  test('deuda a cuenta interna: abono es transferencia entre cuentas', () async {
    final ahorros = await repo.createAccount(
        name: 'Ahorros', type: AccountType.banco, initialBalanceMinor: 200000);
    final efectivo = await repo.createAccount(
        name: 'Efectivo', type: AccountType.efectivo, initialBalanceMinor: 0);

    // Debo 50000 a ahorros; abono devolviendo desde efectivo.
    final id = await repo.createDebt(
      direction: DebtDirection.owe,
      counterpartType: DebtCounterpart.account,
      counterpartAccountId: ahorros,
      currency: 'CUP',
      amountMinor: 50000,
    );
    await repo.payDebt(
        debtId: id, amountMinor: 50000, movementAccountId: efectivo, date: DateTime(2026, 6, 1));

    final debt = await db.debtsDao.getById(id);
    expect(debt!.outstandingMinor, 0);
    // Efectivo -50000, Ahorros +50000.
    expect(await balanceOf(efectivo, 0), -50000);
    expect(await balanceOf(ahorros, 200000), 250000);
  });
}
