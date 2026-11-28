import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../domain/debt.dart';
import '../../domain/enums.dart';
import '../../domain/recurrence.dart';
import '../../domain/transaction_validation.dart';
import '../database/app_database.dart';

const _uuid = Uuid();

/// Punto único de acceso a los datos de la billetera.
///
/// Expone streams de lectura (para Riverpod) y métodos de escritura que se
/// encargan de generar ids, marcar `updatedAt` y validar antes de persistir.
/// La UI nunca toca los DAOs directamente.
class WalletRepository {
  WalletRepository(this._db);

  final AppDatabase _db;

  // ---- Lectura (reactiva) ----

  Stream<List<AccountRow>> watchAccounts() => _db.accountsDao.watchActive();
  Stream<List<CategoryRow>> watchCategories() => _db.categoriesDao.watchActive();
  Stream<List<TransactionRow>> watchTransactions() => _db.transactionsDao.watchAll();
  Stream<List<TransactionRow>> watchTransactionsByAccount(String accountId) =>
      _db.transactionsDao.watchByAccount(accountId);

  Future<List<AccountRow>> getAccounts() => _db.accountsDao.getAll();

  // ---- Cuentas ----

  Future<String> createAccount({
    required String name,
    required AccountType type,
    int initialBalanceMinor = 0,
    String currency = 'CUP',
    bool includeInBudget = true,
  }) async {
    final now = DateTime.now();
    final id = _uuid.v4();
    await _db.accountsDao.upsert(AccountsCompanion.insert(
      id: id,
      name: name,
      type: type,
      initialBalanceMinor: Value(initialBalanceMinor),
      currency: Value(currency),
      includeInBudget: Value(includeInBudget),
      createdAt: now,
      updatedAt: now,
    ));
    return id;
  }

  Future<void> updateAccount(AccountRow account) {
    return _db.accountsDao.upsert(
      account.copyWith(updatedAt: DateTime.now()).toCompanion(true),
    );
  }

  Future<void> archiveAccount(String id) =>
      _db.accountsDao.archive(id, DateTime.now());

  // ---- Categorías ----

  Future<String> createCategory({
    required String name,
    required CategoryKind kind,
    required int iconCodePoint,
    required int colorValue,
  }) async {
    final id = _uuid.v4();
    await _db.categoriesDao.upsert(CategoriesCompanion.insert(
      id: id,
      name: name,
      kind: kind,
      iconCodePoint: iconCodePoint,
      colorValue: colorValue,
      updatedAt: DateTime.now(),
    ));
    return id;
  }

  Future<void> updateCategory(CategoryRow category) {
    return _db.categoriesDao.upsert(
      category.copyWith(updatedAt: DateTime.now()).toCompanion(true),
    );
  }

  Future<void> archiveCategory(String id) =>
      _db.categoriesDao.archive(id, DateTime.now());

  // ---- Movimientos ----

  /// Crea un movimiento. Lanza [ArgumentError] si el borrador no es válido.
  Future<String> createTransaction({
    required TransactionDraft draft,
    required DateTime date,
    String? note,
  }) async {
    final error = validateTransaction(draft);
    if (error != null) throw ArgumentError(error);

    final now = DateTime.now();
    final id = _uuid.v4();
    await _db.transactionsDao.upsert(TransactionsCompanion.insert(
      id: id,
      accountId: draft.accountId,
      categoryId: Value(draft.categoryId),
      type: draft.type,
      amountMinor: draft.amountMinor,
      note: Value(note),
      date: date,
      transferAccountId: Value(draft.transferAccountId),
      transferAmountMinor: Value(draft.transferAmountMinor),
      feeMinor: Value(draft.feeMinor),
      createdAt: now,
      updatedAt: now,
    ));
    return id;
  }

  /// Edita un movimiento existente. Conserva su [id] y [createdAt] y refresca
  /// `updatedAt`. Lanza [ArgumentError] si el borrador no es válido.
  Future<void> updateTransaction({
    required String id,
    required TransactionDraft draft,
    required DateTime date,
    required DateTime createdAt,
    String? note,
  }) async {
    final error = validateTransaction(draft);
    if (error != null) throw ArgumentError(error);

    await _db.transactionsDao.upsert(TransactionsCompanion.insert(
      id: id,
      accountId: draft.accountId,
      categoryId: Value(draft.categoryId),
      type: draft.type,
      amountMinor: draft.amountMinor,
      note: Value(note),
      date: date,
      transferAccountId: Value(draft.transferAccountId),
      transferAmountMinor: Value(draft.transferAmountMinor),
      feeMinor: Value(draft.feeMinor),
      createdAt: createdAt,
      updatedAt: DateTime.now(),
    ));
  }

  Future<void> deleteTransaction(String id) =>
      _db.transactionsDao.deleteById(id);

  // ---- Monedas y tasas ----

  Stream<List<CurrencyRow>> watchCurrencies() => _db.currenciesDao.watchAll();

  Future<List<CurrencyRow>> getCurrencies() => _db.currenciesDao.getAll();

  Future<CurrencyRow?> getDefaultCurrency() => _db.currenciesDao.getDefault();

  Future<void> saveCurrency({
    required String code,
    required String name,
    required String symbol,
    int decimalDigits = 2,
  }) {
    final now = DateTime.now();
    return _db.currenciesDao.upsert(CurrenciesCompanion.insert(
      code: code,
      name: name,
      symbol: symbol,
      decimalDigits: Value(decimalDigits),
      createdAt: now,
      updatedAt: now,
    ));
  }

  Future<void> setDefaultCurrency(String code) =>
      _db.currenciesDao.setDefault(code, DateTime.now());

  /// Borra una moneda y sus tasas. Lanza si es la predeterminada o si alguna
  /// cuenta activa/archivada la usa.
  Future<void> deleteCurrency(String code) async {
    final currencies = await _db.currenciesDao.getAll();
    final row = currencies.where((c) => c.code == code).firstOrNull;
    if (row == null) return;
    if (row.isDefault) {
      throw ArgumentError(
        'No se puede borrar la moneda predeterminada ($code).',
      );
    }
    final accounts = await _db.accountsDao.getAll();
    final inUse = accounts.where((a) => a.currency == code).length;
    if (inUse > 0) {
      throw ArgumentError(
        'No se puede borrar $code: la usan $inUse cuenta(s).',
      );
    }
    await _db.transaction(() async {
      await _db.exchangeRatesDao.deleteByCurrency(code);
      await _db.currenciesDao.deleteByCode(code);
    });
  }

  Stream<List<ExchangeRateRow>> watchExchangeRates() =>
      _db.exchangeRatesDao.watchAll();

  Future<List<ExchangeRateRow>> getExchangeRates() =>
      _db.exchangeRatesDao.getAll();

  Future<void> saveRate({
    String? id,
    required String fromCode,
    required String toCode,
    required double rate,
  }) {
    return _db.exchangeRatesDao.upsert(ExchangeRatesCompanion.insert(
      id: id ?? _uuid.v4(),
      fromCode: fromCode,
      toCode: toCode,
      rate: rate,
      updatedAt: DateTime.now(),
    ));
  }

  Future<void> deleteRate(String id) => _db.exchangeRatesDao.deleteById(id);

  // ---- Reglas recurrentes ----

  Stream<List<RecurringRuleRow>> watchRecurringRules() =>
      _db.recurringRulesDao.watchActive();

  /// Crea una regla recurrente. [start] es la fecha base elegida; el primer
  /// vencimiento se calcula con [firstDueFrom].
  Future<String> createRule({
    required String name,
    required TransactionType txType,
    required RecurringMode mode,
    required RecurringSchedule scheduleType,
    int? dayOfMonth,
    int? intervalDays,
    required int amountMinor,
    required String accountId,
    String? categoryId,
    String? note,
    required DateTime start,
  }) async {
    final now = DateTime.now();
    final id = _uuid.v4();
    final firstDue = firstDueFrom(
      scheduleType,
      dayOfMonth: dayOfMonth,
      intervalDays: intervalDays,
      start: start,
    );
    await _db.recurringRulesDao.upsert(RecurringRulesCompanion.insert(
      id: id,
      name: name,
      txType: txType,
      mode: mode,
      scheduleType: scheduleType,
      dayOfMonth: Value(dayOfMonth),
      intervalDays: Value(intervalDays),
      amountMinor: amountMinor,
      accountId: accountId,
      categoryId: Value(categoryId),
      note: Value(note),
      nextDueDate: firstDue,
      createdAt: now,
      updatedAt: now,
    ));
    return id;
  }

  /// Edita los datos de una regla. Conserva `nextDueDate` y `lastPaidDate`.
  Future<void> updateRule({
    required String id,
    required String name,
    required TransactionType txType,
    required RecurringMode mode,
    required RecurringSchedule scheduleType,
    int? dayOfMonth,
    int? intervalDays,
    required int amountMinor,
    required String accountId,
    String? categoryId,
    String? note,
  }) async {
    final rule = await _db.recurringRulesDao.getById(id);
    if (rule == null) throw ArgumentError('Regla no encontrada: $id');
    await _db.recurringRulesDao.upsert(rule
        .copyWith(
          name: name,
          txType: txType,
          mode: mode,
          scheduleType: scheduleType,
          dayOfMonth: Value(dayOfMonth),
          intervalDays: Value(intervalDays),
          amountMinor: amountMinor,
          accountId: accountId,
          categoryId: Value(categoryId),
          note: Value(note),
          updatedAt: DateTime.now(),
        )
        .toCompanion(true));
  }

  Future<void> setRuleActive(String id, bool active) {
    return _db.recurringRulesDao.upsert(RecurringRulesCompanion(
      id: Value(id),
      active: Value(active),
      updatedAt: Value(DateTime.now()),
    ));
  }

  Future<void> archiveRule(String id) =>
      _db.recurringRulesDao.archive(id, DateTime.now());

  /// Registra el pago de una regla manual (o un cobro puntual): crea el
  /// movimiento, avanza [RecurringRuleRow.nextDueDate] y fija `lastPaidDate`.
  Future<void> payRecurring({
    required String ruleId,
    required int amountMinor,
    required DateTime date,
  }) async {
    final rule = await _db.recurringRulesDao.getById(ruleId);
    if (rule == null) throw ArgumentError('Regla no encontrada: $ruleId');

    await _db.transaction(() async {
      await _insertRuleTransaction(rule, amountMinor: amountMinor, date: date);

      final next = advanceAfterPayment(
        rule.scheduleType,
        dayOfMonth: rule.dayOfMonth,
        intervalDays: rule.intervalDays,
        currentDue: rule.nextDueDate,
        paidDate: date,
      );
      await _db.recurringRulesDao.upsert(rule
          .copyWith(
            nextDueDate: next,
            lastPaidDate: Value(date),
            updatedAt: DateTime.now(),
          )
          .toCompanion(true));
    });
  }

  /// Recuperación al abrir la app: registra los cobros vencidos de las reglas
  /// automáticas, uno por cada fecha que tocó, y avanza su vencimiento.
  /// Devuelve cuántos movimientos creó.
  ///
  /// Cada regla se procesa en su propia transacción: si falla a mitad, no deja
  /// movimientos sin avanzar [RecurringRuleRow.nextDueDate] (evita duplicados).
  Future<int> runRecurringCatchUp(DateTime now) async {
    final rules = await _db.recurringRulesDao.getActiveAutomatic();
    var created = 0;
    for (final rule in rules) {
      final dates = dueOccurrences(
        nextDue: rule.nextDueDate,
        type: rule.scheduleType,
        dayOfMonth: rule.dayOfMonth,
        intervalDays: rule.intervalDays,
        now: now,
      );
      if (dates.isEmpty) continue;
      await _db.transaction(() async {
        for (final d in dates) {
          await _insertRuleTransaction(rule,
              amountMinor: rule.amountMinor, date: d);
        }
        final next = nextDueAfter(
          rule.scheduleType,
          dayOfMonth: rule.dayOfMonth,
          intervalDays: rule.intervalDays,
          from: dates.last,
        );
        await _db.recurringRulesDao.upsert(rule
            .copyWith(
              nextDueDate: next,
              lastPaidDate: Value(dates.last),
              updatedAt: DateTime.now(),
            )
            .toCompanion(true));
      });
      created += dates.length;
    }
    return created;
  }

  // ---- Presupuestos ----

  Stream<List<BudgetRow>> watchBudgets() => _db.budgetsDao.watchActive();

  Future<List<BudgetRow>> getBudgets() => _db.budgetsDao.getActive();

  /// Crea o reemplaza el presupuesto de una categoría.
  Future<void> saveBudget({
    String? id,
    required String categoryId,
    required BudgetLimitType limitType,
    int? amountMinor,
    int? percent,
  }) async {
    final now = DateTime.now();
    await _db.budgetsDao.upsert(BudgetsCompanion.insert(
      id: id ?? _uuid.v4(),
      categoryId: categoryId,
      limitType: limitType,
      amountMinor: Value(amountMinor),
      percent: Value(percent),
      createdAt: now,
      updatedAt: now,
    ));
  }

  Future<void> archiveBudget(String id) =>
      _db.budgetsDao.archive(id, DateTime.now());

  /// Persiste el estado de alertas tras evaluarlas (Fase B).
  Future<void> updateBudgetAlertState(
    BudgetRow budget, {
    required int alertMonthKey,
    required int alertMaxThreshold,
  }) {
    return _db.budgetsDao.upsert(budget
        .copyWith(
          alertMonthKey: alertMonthKey,
          alertMaxThreshold: alertMaxThreshold,
          updatedAt: DateTime.now(),
        )
        .toCompanion(true));
  }

  /// Inserta el movimiento que genera una regla (gasto o ingreso).
  Future<void> _insertRuleTransaction(
    RecurringRuleRow rule, {
    required int amountMinor,
    required DateTime date,
  }) {
    final now = DateTime.now();
    return _db.transactionsDao.upsert(TransactionsCompanion.insert(
      id: _uuid.v4(),
      accountId: rule.accountId,
      categoryId: Value(rule.categoryId),
      type: rule.txType,
      amountMinor: amountMinor,
      note: Value(rule.note),
      date: date,
      createdAt: now,
      updatedAt: now,
    ));
  }

  // ---- Deudas y préstamos ----

  Stream<List<DebtRow>> watchDebts() => _db.debtsDao.watchActive();

  Future<List<DebtRow>> getDebts() => _db.debtsDao.getActive();

  /// Crea una deuda/préstamo. Si [movementAccountId] no es nulo, crea el
  /// movimiento inicial de desembolso (deuda recibida = ingreso; préstamo dado
  /// = gasto; contraparte interna = transferencia).
  Future<String> createDebt({
    required DebtDirection direction,
    required DebtCounterpart counterpartType,
    String? personName,
    String? counterpartAccountId,
    required String currency,
    required int amountMinor,
    String? accountId,
    DateTime? dueDate,
    String? note,
    String? movementAccountId,
    DateTime? movementDate,
  }) async {
    if (amountMinor <= 0) {
      throw ArgumentError('El importe debe ser mayor que cero.');
    }
    await _requireAccountIfPresent(movementAccountId);
    await _requireAccountIfPresent(accountId);
    await _requireAccountIfPresent(counterpartAccountId);

    final now = DateTime.now();
    final id = _uuid.v4();
    await _db.transaction(() async {
      await _db.debtsDao.upsert(DebtsCompanion.insert(
        id: id,
        direction: direction,
        counterpartType: counterpartType,
        personName: Value(personName),
        counterpartAccountId: Value(counterpartAccountId),
        currency: currency,
        originalAmountMinor: amountMinor,
        outstandingMinor: amountMinor,
        accountId: Value(accountId),
        dueDate: Value(dueDate),
        note: Value(note),
        createdAt: now,
        updatedAt: now,
      ));

      if (movementAccountId != null) {
        // Desembolso: deuda (owe) = entra dinero; préstamo (lent) = sale dinero.
        await _insertDebtMovement(
          direction: direction,
          counterpartType: counterpartType,
          counterpartAccountId: counterpartAccountId,
          accountId: movementAccountId,
          amountMinor: amountMinor,
          note: note,
          date: movementDate ?? now,
          inflow: direction == DebtDirection.owe,
        );
      }
    });
    return id;
  }

  /// Registra un abono: baja el pendiente y, si hay [movementAccountId], crea
  /// el movimiento (deuda = gasto; préstamo = ingreso; contraparte interna =
  /// transferencia). Todo en una sola transacción.
  Future<void> payDebt({
    required String debtId,
    required int amountMinor,
    String? movementAccountId,
    required DateTime date,
  }) async {
    final debt = await _db.debtsDao.getById(debtId);
    if (debt == null) throw ArgumentError('Deuda no encontrada: $debtId');

    final error = validateDebtPayment(
      outstanding: debt.outstandingMinor,
      amount: amountMinor,
    );
    if (error != null) throw ArgumentError(error);
    await _requireAccountIfPresent(movementAccountId);

    final newOutstanding = applyPayment(debt.outstandingMinor, amountMinor);
    await _db.transaction(() async {
      await _db.debtsDao.upsert(debt
          .copyWith(outstandingMinor: newOutstanding, updatedAt: DateTime.now())
          .toCompanion(true));

      if (movementAccountId != null) {
        // Abonar: deuda (owe) = sale dinero; préstamo (lent) = entra dinero.
        await _insertDebtMovement(
          direction: debt.direction,
          counterpartType: debt.counterpartType,
          counterpartAccountId: debt.counterpartAccountId,
          accountId: movementAccountId,
          amountMinor: amountMinor,
          note: debt.note,
          date: date,
          inflow: debt.direction == DebtDirection.lent,
        );
      }
    });
  }

  /// Lanza si [id] no es nulo y la cuenta no existe.
  Future<void> _requireAccountIfPresent(String? id) async {
    if (id == null) return;
    final account = await _db.accountsDao.getById(id);
    if (account == null) {
      throw ArgumentError('Cuenta no encontrada: $id');
    }
  }

  /// Edita los datos de una deuda (no la dirección ni los montos, que dependen
  /// de los abonos).
  Future<void> updateDebt({
    required String id,
    required DebtCounterpart counterpartType,
    String? personName,
    String? counterpartAccountId,
    required String currency,
    String? accountId,
    DateTime? dueDate,
    String? note,
  }) async {
    final debt = await _db.debtsDao.getById(id);
    if (debt == null) throw ArgumentError('Deuda no encontrada: $id');
    await _db.debtsDao.upsert(debt
        .copyWith(
          counterpartType: counterpartType,
          personName: Value(personName),
          counterpartAccountId: Value(counterpartAccountId),
          currency: currency,
          accountId: Value(accountId),
          dueDate: Value(dueDate),
          note: Value(note),
          updatedAt: DateTime.now(),
        )
        .toCompanion(true));
  }

  Future<void> archiveDebt(String id) =>
      _db.debtsDao.archive(id, DateTime.now());

  /// Crea el movimiento asociado a una deuda. [inflow] = el dinero ENTRA a
  /// [accountId]. Para contraparte interna es una transferencia entre cuentas.
  Future<void> _insertDebtMovement({
    required DebtDirection direction,
    required DebtCounterpart counterpartType,
    String? counterpartAccountId,
    required String accountId,
    required int amountMinor,
    String? note,
    required DateTime date,
    required bool inflow,
  }) async {
    final now = DateTime.now();
    if (counterpartType == DebtCounterpart.account &&
        counterpartAccountId != null) {
      // Transferencia entre cuentas propias.
      final origin = inflow ? counterpartAccountId : accountId;
      final dest = inflow ? accountId : counterpartAccountId;
      await _db.transactionsDao.upsert(TransactionsCompanion.insert(
        id: _uuid.v4(),
        accountId: origin,
        type: TransactionType.transferencia,
        amountMinor: amountMinor,
        transferAccountId: Value(dest),
        transferAmountMinor: Value(amountMinor),
        note: Value(note),
        date: date,
        createdAt: now,
        updatedAt: now,
      ));
      return;
    }
    // Persona externa: ingreso o gasto con categoría de deudas/préstamos.
    final categoryId = await _ensureDebtMovementCategory(inflow: inflow);
    await _db.transactionsDao.upsert(TransactionsCompanion.insert(
      id: _uuid.v4(),
      accountId: accountId,
      categoryId: Value(categoryId),
      type: inflow ? TransactionType.ingreso : TransactionType.gasto,
      amountMinor: amountMinor,
      note: Value(note),
      date: date,
      createdAt: now,
      updatedAt: now,
    ));
  }

  /// Resuelve la categoría para movimientos de deuda con persona externa.
  /// Prefiere "Deudas" / "Cobros de préstamos"; si no existen (DB antigua),
  /// cae a "Otros gastos" / "Otros ingresos".
  Future<String?> _ensureDebtMovementCategory({required bool inflow}) async {
    final kind = inflow ? CategoryKind.ingreso : CategoryKind.gasto;
    final preferred =
        inflow ? kDebtIncomeCategoryName : kDebtExpenseCategoryName;
    final fallback = inflow ? 'Otros ingresos' : 'Otros gastos';
    final cats = await _db.categoriesDao.getAll();
    String? preferredId;
    String? fallbackId;
    for (final c in cats) {
      if (c.archived || c.kind != kind) continue;
      if (c.name == preferred) preferredId = c.id;
      if (c.name == fallback) fallbackId = c.id;
    }
    return preferredId ?? fallbackId;
  }
}
