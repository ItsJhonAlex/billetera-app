import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../screens/categories_screen.dart';
import '../screens/currencies_screen.dart';
import '../screens/debts_screen.dart';
import '../screens/settings_screen.dart';

/// Menú lateral con estética de cartera de cuero: encabezado con logo "B",
/// y accesos a las secciones de gestión.
class AppDrawer extends StatelessWidget {
  const AppDrawer({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Drawer(
      backgroundColor: t.leatherB,
      width: MediaQuery.of(context).size.width * 0.8,
      child: Column(
        children: [
          _DrawerHeader(),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                  child: Text('GESTIONAR',
                      style: TextStyle(
                          color: t.txd,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.6)),
                ),
                _DrawerItem(
                  icon: Icons.handshake,
                  tint: t.income,
                  label: 'Deudas',
                  subtitle: 'Lo que debes y te deben',
                  builder: (_) => const DebtsScreen(),
                ),
                _DrawerItem(
                  icon: Icons.category,
                  tint: t.gold,
                  label: 'Categorías',
                  subtitle: 'Gastos e ingresos',
                  builder: (_) => const CategoriesScreen(),
                ),
                _DrawerItem(
                  icon: Icons.payments,
                  tint: t.transfer,
                  label: 'Monedas',
                  subtitle: 'Tipos de cambio',
                  builder: (_) => const CurrenciesScreen(),
                ),
                _DrawerItem(
                  icon: Icons.settings,
                  tint: t.txm,
                  label: 'Ajustes',
                  subtitle: 'Copia de seguridad y más',
                  builder: (_) => const SettingsScreen(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DrawerHeader extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
          22, 26 + MediaQuery.of(context).viewPadding.top, 22, 20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [t.leatherA, t.leatherB],
        ),
        border: Border(bottom: BorderSide(color: t.bd2)),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [t.bd3, t.surfA]),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: t.bd3),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: Container(
                    margin: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(
                          color: t.gold.withValues(alpha: 0.4)),
                    ),
                  ),
                ),
                Text('B',
                    style: TextStyle(
                        fontFamily: BilleteraTheme.displayFont,
                        fontWeight: FontWeight.w600,
                        color: t.gold,
                        fontSize: 26)),
              ],
            ),
          ),
          const SizedBox(width: 13),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Billetera',
                  style: TextStyle(
                      fontFamily: BilleteraTheme.displayFont,
                      fontSize: 22,
                      color: t.txBright)),
              const SizedBox(height: 2),
              Text('Tu presupuesto, sin conexión',
                  style: TextStyle(color: t.tx3, fontSize: 11.5)),
            ],
          ),
        ],
      ),
    );
  }
}

class _DrawerItem extends StatelessWidget {
  const _DrawerItem({
    required this.icon,
    required this.tint,
    required this.label,
    required this.subtitle,
    required this.builder,
  });

  final IconData icon;
  final Color tint;
  final String label;
  final String subtitle;
  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return InkWell(
      onTap: () {
        Navigator.of(context).pop();
        Navigator.of(context).push(MaterialPageRoute(builder: builder));
      },
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: tint.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 22, color: tint),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: TextStyle(
                          color: t.tx1,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(height: 1),
                  Text(subtitle,
                      style: TextStyle(color: t.txm, fontSize: 11.5)),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: t.txd, size: 20),
          ],
        ),
      ),
    );
  }
}
