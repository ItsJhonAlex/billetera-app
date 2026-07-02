import 'package:billetera/domain/debt.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 6, 19);

  group('debtStatus', () {
    test('pagada cuando no queda pendiente', () {
      expect(
        debtStatus(outstanding: 0, dueDate: DateTime(2026, 1, 1), now: now),
        DebtStatus.paid,
      );
    });

    test('activa sin fecha de vencimiento', () {
      expect(debtStatus(outstanding: 500, now: now), DebtStatus.active);
    });

    test('vencida si pasó la fecha y sigue pendiente', () {
      expect(
        debtStatus(outstanding: 500, dueDate: DateTime(2026, 6, 18), now: now),
        DebtStatus.overdue,
      );
    });

    test('activa si la fecha es hoy o futura', () {
      expect(
        debtStatus(outstanding: 500, dueDate: now, now: now),
        DebtStatus.active,
      );
      expect(
        debtStatus(outstanding: 500, dueDate: DateTime(2026, 7, 1), now: now),
        DebtStatus.active,
      );
    });
  });

  group('applyPayment', () {
    test('resta el abono', () {
      expect(applyPayment(1000, 300), 700);
    });
    test('no baja de cero', () {
      expect(applyPayment(200, 500), 0);
    });
  });

  group('paidFraction', () {
    test('mitad pagada', () {
      expect(paidFraction(1000, 500), 0.5);
    });
    test('original cero = 1', () {
      expect(paidFraction(0, 0), 1);
    });
  });
}
