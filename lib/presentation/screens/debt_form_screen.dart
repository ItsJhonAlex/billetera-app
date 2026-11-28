import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/money.dart';
import '../../data/database/app_database.dart';
import '../../domain/enums.dart';
import '../labels.dart';
import '../providers/providers.dart';
import '../widgets/amount_field.dart';

/// Crea o edita una deuda/préstamo.
class DebtFormScreen extends ConsumerStatefulWidget {
  const DebtFormScreen({super.key, this.debt});
  final DebtRow? debt;

  @override
  ConsumerState<DebtFormScreen> createState() => _DebtFormScreenState();
}

class _DebtFormScreenState extends ConsumerState<DebtFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _person;
  late final TextEditingController _amount;
  late final TextEditingController _note;

  DebtDirection _direction = DebtDirection.owe;
  DebtCounterpart _counterpart = DebtCounterpart.person;
  String? _counterpartAccountId;
  String? _currency;
  String? _movementAccountId;
  bool _createMovement = false;
  DateTime? _dueDate;

  bool get _isEdit => widget.debt != null;

  @override
  void initState() {
    super.initState();
    final d = widget.debt;
    _person = TextEditingController(text: d?.personName ?? '');
    _amount = TextEditingController(
      text: d == null ? '' : Money.toUnits(d.originalAmountMinor).toString(),
    );
    _note = TextEditingController(text: d?.note ?? '');
    if (d != null) {
      _direction = d.direction;
      _counterpart = d.counterpartType;
      _counterpartAccountId = d.counterpartAccountId;
      _currency = d.currency;
      _movementAccountId = d.accountId;
      _dueDate = d.dueDate;
    }
  }

  @override
  void dispose() {
    _person.dispose();
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final repo = ref.read(walletRepositoryProvider);
    final currency =
        _currency ?? ref.read(defaultCurrencyProvider)?.code ?? 'CUP';
    final person = _counterpart == DebtCounterpart.person
        ? _person.text.trim()
        : null;
    final counterAcc =
        _counterpart == DebtCounterpart.account ? _counterpartAccountId : null;
    final note = _note.text.trim().isEmpty ? null : _note.text.trim();

    if (_isEdit) {
      await repo.updateDebt(
        id: widget.debt!.id,
        counterpartType: _counterpart,
        personName: person,
        counterpartAccountId: counterAcc,
        currency: currency,
        accountId: _movementAccountId,
        dueDate: _dueDate,
        note: note,
      );
    } else {
      final amount = Money.parseExpression(_amount.text);
      if (amount == null) return;
      await repo.createDebt(
        direction: _direction,
        counterpartType: _counterpart,
        personName: person,
        counterpartAccountId: counterAcc,
        currency: currency,
        amountMinor: amount,
        accountId: _movementAccountId,
        dueDate: _dueDate,
        note: note,
        movementAccountId:
            _createMovement ? _movementAccountId : null,
      );
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final defCode = ref.watch(defaultCurrencyProvider)?.code;
    final currency = _currency ?? defCode;

    return Scaffold(
      appBar: AppBar(
          title: Text(_isEdit ? 'Editar registro' : 'Nueva deuda/préstamo')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: EdgeInsets.fromLTRB(
              16, 16, 16, 16 + MediaQuery.of(context).viewPadding.bottom),
          children: [
            SegmentedButton<DebtDirection>(
              segments: [
                for (final d in DebtDirection.values)
                  ButtonSegment(value: d, label: Text(d.label)),
              ],
              selected: {_direction},
              onSelectionChanged:
                  _isEdit ? null : (s) => setState(() => _direction = s.first),
            ),
            const SizedBox(height: 16),
            SegmentedButton<DebtCounterpart>(
              segments: [
                for (final c in DebtCounterpart.values)
                  ButtonSegment(value: c, label: Text(c.label)),
              ],
              selected: {_counterpart},
              onSelectionChanged: (s) => setState(() {
                _counterpart = s.first;
                _counterpartAccountId = null;
              }),
            ),
            const SizedBox(height: 16),
            if (_counterpart == DebtCounterpart.person)
              TextFormField(
                controller: _person,
                decoration: const InputDecoration(
                    labelText: 'Persona', hintText: 'Nombre'),
                textCapitalization: TextCapitalization.words,
                validator: (v) => (_counterpart == DebtCounterpart.person &&
                        (v == null || v.trim().isEmpty))
                    ? 'Escribe un nombre'
                    : null,
              )
            else
              DropdownButtonFormField<String>(
                initialValue: _counterpartAccountId,
                decoration:
                    const InputDecoration(labelText: 'Cuenta (ej. ahorros)'),
                items: [
                  for (final a in accounts)
                    DropdownMenuItem(value: a.id, child: Text(a.name)),
                ],
                validator: (v) => (_counterpart == DebtCounterpart.account &&
                        v == null)
                    ? 'Selecciona una cuenta'
                    : null,
                onChanged: (v) => setState(() => _counterpartAccountId = v),
              ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: currency,
              decoration: const InputDecoration(labelText: 'Moneda'),
              items: [
                for (final c in currencies)
                  DropdownMenuItem(value: c.code, child: Text(c.code)),
              ],
              onChanged: (v) => setState(() => _currency = v),
            ),
            const SizedBox(height: 16),
            AmountField(
              controller: _amount,
              label: _isEdit ? 'Monto original' : 'Monto',
              requirePositive: true,
            ),
            if (_isEdit)
              Padding(
                padding: const EdgeInsets.only(top: 4, left: 4),
                child: Text('El monto original no se edita aquí.',
                    style: Theme.of(context).textTheme.bodySmall),
              ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _movementAccountId,
              decoration: const InputDecoration(
                  labelText: 'Cuenta del movimiento (opcional)'),
              items: [
                const DropdownMenuItem(value: null, child: Text('Ninguna')),
                for (final a in accounts)
                  DropdownMenuItem(value: a.id, child: Text(a.name)),
              ],
              onChanged: (v) => setState(() => _movementAccountId = v),
            ),
            if (!_isEdit && _movementAccountId != null)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _createMovement,
                onChanged: (v) => setState(() => _createMovement = v ?? false),
                title: Text(_direction == DebtDirection.owe
                    ? 'El dinero ya entró a esa cuenta'
                    : 'El dinero ya salió de esa cuenta'),
                subtitle: const Text('Crea el movimiento inicial'),
              ),
            const SizedBox(height: 8),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event),
              title: const Text('Vencimiento (opcional)'),
              subtitle: Text(_dueDate == null
                  ? 'Sin fecha'
                  : DateFormat('d MMM y', 'es').format(_dueDate!)),
              trailing: _dueDate == null
                  ? const Icon(Icons.chevron_right)
                  : IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () => setState(() => _dueDate = null),
                    ),
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _dueDate ?? DateTime.now(),
                  firstDate: DateTime(2020),
                  lastDate: DateTime(2100),
                );
                if (picked != null) setState(() => _dueDate = picked);
              },
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _note,
              decoration: const InputDecoration(labelText: 'Nota (opcional)'),
              textCapitalization: TextCapitalization.sentences,
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _save,
              icon: const Icon(Icons.check),
              label: Text(_isEdit ? 'Guardar cambios' : 'Crear'),
            ),
          ],
        ),
      ),
    );
  }
}
