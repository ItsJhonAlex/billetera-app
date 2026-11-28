import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../data/notifications/notification_service.dart';
import '../providers/budget_providers.dart';
import '../providers/providers.dart';
import 'accounts_screen.dart';
import 'add_transaction_screen.dart';
import 'budgets_screen.dart';
import 'home_screen.dart';
import 'recurring_screen.dart';
import 'transactions_screen.dart';

/// Contenedor principal con barra de navegación inferior.
///
/// Ejecuta la recuperación de movimientos recurrentes al iniciar y cada vez que
/// la app vuelve del segundo plano.
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell>
    with WidgetsBindingObserver {
  int _index = 0;

  static const _tabs = [
    HomeScreen(),
    TransactionsScreen(),
    AccountsScreen(),
    RecurringScreen(),
    BudgetsScreen(),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _runCatchUp();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _runCatchUp();
  }

  /// Registra los cobros automáticos vencidos desde la última vez.
  Future<void> _runCatchUp() async {
    await ref
        .read(walletRepositoryProvider)
        .runRecurringCatchUp(DateTime.now());
  }

  /// Reprograma todas las notificaciones (recurrentes + vencimientos de deudas).
  /// Espera a que ambas fuentes estén listas: `syncAll` hace `cancelAll` primero
  /// y una lista vacía por carga parcial borraría avisos válidos.
  void _syncNotifications() {
    final rules = ref.read(recurringRulesProvider).asData?.value;
    final debts = ref.read(debtsProvider).asData?.value;
    if (rules == null || debts == null) return;
    NotificationService.instance.syncAll(rules, debts);
  }

  void _openAddTransaction() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const AddTransactionScreen()));
  }

  @override
  Widget build(BuildContext context) {
    // Reprograma las notificaciones (recurrentes + vencimientos de deudas)
    // cuando cambia cualquiera de las dos.
    ref.listen(recurringRulesProvider, (_, _) => _syncNotifications());
    ref.listen(debtsProvider, (_, _) => _syncNotifications());

    // Evalúa las alertas de presupuesto cuando cambian los movimientos.
    ref.listen(transactionsProvider, (_, next) {
      if (next.asData?.value != null) evaluateBudgetAlerts(ref);
    });

    // El botón "+" de movimientos solo tiene sentido en Inicio y Movimientos.
    final showFab = _index == 0 || _index == 1;

    return Scaffold(
      body: IndexedStack(index: _index, children: _tabs),
      floatingActionButton: showFab
          ? FloatingActionButton(
              onPressed: _openAddTransaction,
              child: const Icon(Icons.add),
            )
          : null,
      bottomNavigationBar: _BottomNav(
        index: _index,
        onTap: (i) => setState(() => _index = i),
      ),
    );
  }
}

/// Barra inferior flotante redondeada, con el estilo cuero del diseño.
class _BottomNav extends StatelessWidget {
  const _BottomNav({required this.index, required this.onTap});

  final int index;
  final ValueChanged<int> onTap;

  static const _items = [
    (Icons.account_balance_wallet, 'Inicio'),
    (Icons.receipt_long, 'Movimientos'),
    (Icons.credit_card, 'Cuentas'),
    (Icons.event_repeat, 'Recurrentes'),
    (Icons.savings, 'Presupuestos'),
  ];

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      padding: EdgeInsets.fromLTRB(
          8, 8, 8, 10 + MediaQuery.of(context).viewPadding.bottom),
      color: t.nav,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [t.surfA, t.input],
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: t.bdSoft),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.35),
              blurRadius: 20,
              offset: const Offset(0, -6),
            ),
          ],
        ),
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Row(
          children: [
            for (var i = 0; i < _items.length; i++)
              Expanded(
                child: _NavItem(
                  icon: _items[i].$1,
                  label: _items[i].$2,
                  selected: i == index,
                  onTap: () => onTap(i),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final color = selected ? t.gold : t.txm;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 23, color: color),
            const SizedBox(height: 4),
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 9.5, fontWeight: FontWeight.w600, color: color)),
          ],
        ),
      ),
    );
  }
}
