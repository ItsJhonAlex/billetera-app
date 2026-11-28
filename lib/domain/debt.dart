// Lógica pura de deudas y préstamos. Sin Flutter ni Drift.

/// Categoría de gasto para desembolsos/abonos de deudas (persona externa).
const kDebtExpenseCategoryName = 'Deudas';

/// Categoría de ingreso al cobrar préstamos (persona externa).
const kDebtIncomeCategoryName = 'Cobros de préstamos';

/// Estado derivado de una deuda/préstamo.
enum DebtStatus { active, overdue, paid }

/// Calcula el estado a partir del pendiente y la fecha de vencimiento.
/// Pagada si no queda pendiente; vencida si pasó la fecha y sigue pendiente.
DebtStatus debtStatus({
  required int outstanding,
  DateTime? dueDate,
  required DateTime now,
}) {
  if (outstanding <= 0) return DebtStatus.paid;
  if (dueDate != null) {
    final due = DateTime(dueDate.year, dueDate.month, dueDate.day);
    final today = DateTime(now.year, now.month, now.day);
    if (due.isBefore(today)) return DebtStatus.overdue;
  }
  return DebtStatus.active;
}

/// Resta un abono al pendiente, acotado a un mínimo de 0 (no queda negativo).
int applyPayment(int outstanding, int amount) {
  final result = outstanding - amount;
  return result < 0 ? 0 : result;
}

/// Valida un abono. Devuelve mensaje legible o `null` si es válido.
String? validateDebtPayment({
  required int outstanding,
  required int amount,
}) {
  if (amount <= 0) {
    return 'El abono debe ser mayor que cero.';
  }
  if (amount > outstanding) {
    return 'El abono no puede superar el pendiente.';
  }
  return null;
}

/// Fracción pagada (0..1) de una deuda. 1 si el original es 0.
double paidFraction(int original, int outstanding) {
  if (original <= 0) return 1;
  final paid = original - outstanding;
  return (paid / original).clamp(0.0, 1.0);
}
