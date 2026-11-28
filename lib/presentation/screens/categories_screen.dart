import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/material_icon.dart';
import '../../core/theme.dart';
import '../../data/database/app_database.dart';
import '../../domain/enums.dart';
import '../providers/providers.dart';
import '../widgets/confirm_dialog.dart';
import 'category_form_screen.dart';

/// Gestión de categorías: pestañas gasto/ingreso y cuadrícula de categorías.
class CategoriesScreen extends ConsumerStatefulWidget {
  const CategoriesScreen({super.key});

  @override
  ConsumerState<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends ConsumerState<CategoriesScreen> {
  CategoryKind _kind = CategoryKind.gasto;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final categories = ref.watch(categoriesProvider).asData?.value ?? const [];
    final visible = categories.where((c) => c.kind == _kind).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Categorías')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 110),
        children: [
          // Pestañas gasto / ingreso.
          Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: t.bg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: t.bd1),
            ),
            child: Row(
              children: [
                for (final k in CategoryKind.values)
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _kind = k),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        decoration: _kind == k
                            ? BoxDecoration(
                                gradient: LinearGradient(
                                    colors: [t.leatherA, t.leatherB]),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: t.bd3),
                              )
                            : null,
                        alignment: Alignment.center,
                        child: Text(
                          k == CategoryKind.gasto ? 'Gastos' : 'Ingresos',
                          style: TextStyle(
                              color: _kind == k ? t.txBright : t.txm,
                              fontSize: 13,
                              fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 11,
            mainAxisSpacing: 11,
            childAspectRatio: 2.6,
            children: [
              for (final c in visible) _CategoryCell(category: c),
              _AddCell(onTap: () => _openForm(context)),
            ],
          ),
        ],
      ),
    );
  }

  void _openForm(BuildContext context, {CategoryRow? category}) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => CategoryFormScreen(category: category)),
    );
  }
}

class _CategoryCell extends ConsumerWidget {
  const _CategoryCell({required this.category});
  final CategoryRow category;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final color = Color(category.colorValue);
    return InkWell(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => CategoryFormScreen(category: category)),
      ),
      onLongPress: () => _confirmArchive(context, ref),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: t.surfaceGradient,
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: t.bd1),
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(materialIcon(category.iconCodePoint),
                  size: 22, color: color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(category.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: t.tx1,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      height: 1.2)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmArchive(BuildContext context, WidgetRef ref) async {
    final ok = await confirmDialog(
      context,
      title: '¿Borrar "${category.name}"?',
      message: 'Los movimientos que ya la usan conservan su importe; solo '
          'dejará de aparecer al crear nuevos.',
      confirmLabel: 'Borrar',
    );
    if (ok) {
      await ref.read(walletRepositoryProvider).archiveCategory(category.id);
    }
  }
}

class _AddCell extends StatelessWidget {
  const _AddCell({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: t.bd3, width: 1.5),
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: t.gold.withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(Icons.add, size: 22, color: t.gold),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text('Nueva',
                  style: TextStyle(
                      color: t.gold,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      ),
    );
  }
}
