import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/database/app_database.dart';
import '../../domain/debt.dart';
import '../../domain/enums.dart';
import '../providers/providers.dart';
import '../widgets/confirm_dialog.dart';
import 'debt_form_screen.dart';
import 'debt_pay_dialog.dart';

/// Lista de deudas y préstamos, agrupados por dirección con vencidos destacados.
class DebtsScreen extends ConsumerWidget {
  const DebtsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final debts = ref.watch(debtsProvider).asData?.value ?? const [];
    final accountsById = ref.watch(accountsByIdProvider);
    final currenciesByCode = ref.watch(currenciesByCodeProvider);
    final now = DateTime.now();

    final owe = debts.where((d) => d.direction == DebtDirection.owe).toList();
    final lent = debts.where((d) => d.direction == DebtDirection.lent).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Deudas')),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _openForm(context),
        child: const Icon(Icons.add),
      ),
      body: debts.isEmpty
          ? const _Empty()
          : ListView(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 110),
              children: [
                if (owe.isNotEmpty) ...[
                  _GroupHeader(
                    icon: Icons.call_made,
                    label: 'Debo',
                    color: t.expense,
                    count: owe.length,
                  ),
                  for (final d in _sorted(owe, now))
                    _DebtCard(
                      debt: d,
                      accountsById: accountsById,
                      symbol:
                          currenciesByCode[d.currency]?.symbol ?? d.currency,
                    ),
                ],
                if (lent.isNotEmpty) ...[
                  _GroupHeader(
                    icon: Icons.call_received,
                    label: 'Me deben',
                    color: t.income,
                    count: lent.length,
                  ),
                  for (final d in _sorted(lent, now))
                    _DebtCard(
                      debt: d,
                      accountsById: accountsById,
                      symbol:
                          currenciesByCode[d.currency]?.symbol ?? d.currency,
                    ),
                ],
              ],
            ),
    );
  }

  // Vencidos primero, luego por vencimiento/creación.
  List<DebtRow> _sorted(List<DebtRow> list, DateTime now) {
    int rank(DebtRow d) {
      final s = debtStatus(
          outstanding: d.outstandingMinor, dueDate: d.dueDate, now: now);
      return switch (s) {
        DebtStatus.overdue => 0,
        DebtStatus.active => 1,
        DebtStatus.paid => 2,
      };
    }

    return [...list]..sort((a, b) => rank(a).compareTo(rank(b)));
  }

  void _openForm(BuildContext context, {DebtRow? debt}) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => DebtFormScreen(debt: debt)),
    );
  }
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({
    required this.icon,
    required this.label,
    required this.color,
    required this.count,
  });

  final IconData icon;
  final String label;
  final Color color;
  final int count;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 10),
      child: Row(
        children: [
          Icon(icon, size: 17, color: color),
          const SizedBox(width: 8),
          Text(label.toUpperCase(),
              style: TextStyle(
                  color: color,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3)),
          const SizedBox(width: 8),
          Text('$count',
              style: TextStyle(
                  color: t.txd, fontSize: 12, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _DebtCard extends ConsumerWidget {
  const _DebtCard({
    required this.debt,
    required this.accountsById,
    required this.symbol,
  });

  final DebtRow debt;
  final Map<String, AccountRow> accountsById;
  final String symbol;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final now = DateTime.now();
    final status =
        debtStatus(outstanding: debt.outstandingMinor, dueDate: debt.dueDate, now: now);
    final fraction = paidFraction(debt.originalAmountMinor, debt.outstandingMinor);
    final isOwe = debt.direction == DebtDirection.owe;
    final accent = isOwe ? t.expense : t.income;

    final name = debt.counterpartType == DebtCounterpart.person
        ? (debt.personName ?? 'Persona')
        : (accountsById[debt.counterpartAccountId]?.name ?? 'Cuenta');

    final barColor = switch (status) {
      DebtStatus.paid => t.income,
      DebtStatus.overdue => t.expense,
      DebtStatus.active => t.gold,
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: t.surfaceGradient,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
            color: status == DebtStatus.overdue
                ? t.expense.withValues(alpha: 0.4)
                : t.bd1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                    debt.counterpartType == DebtCounterpart.account
                        ? Icons.account_balance_wallet
                        : Icons.person,
                    size: 22,
                    color: accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: t.tx1,
                            fontSize: 15,
                            fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(_subtitle(status, now),
                        style: TextStyle(
                            color: status == DebtStatus.overdue
                                ? t.expense
                                : t.txm,
                            fontSize: 11.5,
                            fontWeight: status == DebtStatus.overdue
                                ? FontWeight.w600
                                : FontWeight.normal)),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('${Money.grouped(debt.outstandingMinor)} $symbol',
                      style: TextStyle(
                          fontFamily: BilleteraTheme.numberFont,
                          color: accent,
                          fontSize: 16,
                          fontWeight: FontWeight.w600)),
                  Text('de ${Money.grouped(debt.originalAmountMinor)}',
                      style: TextStyle(color: t.txm, fontSize: 11)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: fraction,
              minHeight: 8,
              backgroundColor: t.bg,
              color: barColor,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              if (status != DebtStatus.paid)
                FilledButton.tonalIcon(
                  onPressed: () => _pay(context, ref),
                  icon: const Icon(Icons.payments, size: 18),
                  label: const Text('Abonar'),
                )
              else
                Row(
                  children: [
                    Icon(Icons.check_circle, size: 18, color: t.income),
                    const SizedBox(width: 6),
                    Text('Pagada',
                        style: TextStyle(
                            color: t.income,
                            fontSize: 13,
                            fontWeight: FontWeight.w600)),
                  ],
                ),
              const Spacer(),
              IconButton(
                icon: Icon(Icons.more_vert, color: t.txm),
                onPressed: () => _showActions(context, ref),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _subtitle(DebtStatus status, DateTime now) {
    final label = debt.direction.let();
    if (debt.dueDate == null) return label;
    final df = DateFormat('d MMM', 'es');
    if (status == DebtStatus.overdue) {
      return 'Vencida · ${df.format(debt.dueDate!)}';
    }
    return '$label · vence ${df.format(debt.dueDate!)}';
  }

  Future<void> _pay(BuildContext context, WidgetRef ref) async {
    final result = await showDialog<({int amount, String? accountId, DateTime date})>(
      context: context,
      builder: (_) => DebtPayDialog(debt: debt),
    );
    if (result == null) return;
    try {
      await ref.read(walletRepositoryProvider).payDebt(
            debtId: debt.id,
            amountMinor: result.amount,
            movementAccountId: result.accountId,
            date: result.date,
          );
    } on ArgumentError catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message.toString())),
      );
    }
  }

  Future<void> _showActions(BuildContext context, WidgetRef ref) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (_) => SafeArea(
        child: Wrap(children: [
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: const Text('Editar'),
            onTap: () => Navigator.pop(context, 'edit'),
          ),
          ListTile(
            leading: const Icon(Icons.delete_outline, color: Colors.redAccent),
            title: const Text('Borrar'),
            onTap: () => Navigator.pop(context, 'delete'),
          ),
        ]),
      ),
    );
    if (!context.mounted || action == null) return;
    if (action == 'edit') {
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => DebtFormScreen(debt: debt)),
      );
    } else if (action == 'delete') {
      final ok = await confirmDialog(
        context,
        title: '¿Borrar este registro?',
        message: 'Se quita de la lista. Los movimientos ya registrados se '
            'conservan.',
        confirmLabel: 'Borrar',
      );
      if (ok) await ref.read(walletRepositoryProvider).archiveDebt(debt.id);
    }
  }
}

extension on DebtDirection {
  String let() => this == DebtDirection.owe ? 'Deuda' : 'Préstamo';
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 92,
              height: 92,
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [t.surf2A, t.surfB]),
                borderRadius: BorderRadius.circular(26),
                border: Border.all(color: t.bd3, width: 1.5),
              ),
              alignment: Alignment.center,
              child: Icon(Icons.handshake, size: 42, color: t.txf),
            ),
            const SizedBox(height: 20),
            Text('Sin deudas ni préstamos',
                style: TextStyle(
                    color: t.tx1, fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(
              'Registra lo que debes o lo que te deben —a una persona o a tu '
              'cuenta de ahorros— y lleva el saldo pendiente.',
              textAlign: TextAlign.center,
              style: TextStyle(color: t.txm, fontSize: 13, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }
}
