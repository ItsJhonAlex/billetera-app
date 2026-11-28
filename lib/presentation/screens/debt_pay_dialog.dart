import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/money.dart';
import '../../data/database/app_database.dart';
import '../../domain/debt.dart';
import '../../domain/enums.dart';
import '../providers/providers.dart';
import '../widgets/amount_field.dart';

/// Diálogo para registrar un abono a una deuda/préstamo. Devuelve el monto, la
/// cuenta del movimiento (opcional) y la fecha.
class DebtPayDialog extends ConsumerStatefulWidget {
  const DebtPayDialog({super.key, required this.debt});
  final DebtRow debt;

  @override
  ConsumerState<DebtPayDialog> createState() => _DebtPayDialogState();
}

class _DebtPayDialogState extends ConsumerState<DebtPayDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amount;
  String? _accountId;
  DateTime _date = DateTime.now();
  String? _error;

  @override
  void initState() {
    super.initState();
    _amount = TextEditingController(
      text: Money.toUnits(widget.debt.outstandingMinor).toString(),
    );
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final amount = Money.parseExpression(_amount.text);
    if (amount == null) return;

    final paymentError = validateDebtPayment(
      outstanding: widget.debt.outstandingMinor,
      amount: amount,
    );
    if (paymentError != null) {
      setState(() => _error = paymentError);
      return;
    }

    // Abonar una deuda (owe) saca dinero de la cuenta: no permitir saldo insuficiente.
    if (_accountId != null && widget.debt.direction == DebtDirection.owe) {
      final bal = ref.read(balancesProvider)[_accountId!] ?? 0;
      if (amount > bal) {
        setState(() => _error = 'Saldo insuficiente en la cuenta seleccionada.');
        return;
      }
    }

    Navigator.pop(context, (amount: amount, accountId: _accountId, date: _date));
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    return AlertDialog(
      title: const Text('Registrar abono'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AmountField(
              controller: _amount,
              label: 'Monto del abono',
              autofocus: true,
              requirePositive: true,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              initialValue: _accountId,
              decoration: const InputDecoration(
                labelText: 'Cuenta (opcional)',
                helperText: 'Crea el movimiento y ajusta el saldo',
              ),
              items: [
                const DropdownMenuItem(
                    value: null, child: Text('Sin movimiento')),
                for (final a in accounts)
                  DropdownMenuItem(value: a.id, child: Text(a.name)),
              ],
              onChanged: (v) => setState(() {
                _accountId = v;
                _error = null;
              }),
            ),
            const SizedBox(height: 4),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event),
              title: const Text('Fecha'),
              subtitle: Text(DateFormat('d MMM y', 'es').format(_date)),
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _date,
                  firstDate: DateTime(2020),
                  lastDate: DateTime(2100),
                );
                if (picked != null) setState(() => _date = picked);
              },
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Abonar'),
        ),
      ],
    );
  }
}
