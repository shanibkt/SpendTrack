/// Exact integer-paise monetary helpers to prevent IEEE-754 floating-point drift.
class MoneyMath {
  MoneyMath._();

  static int toPaise(double amount) => (amount * 100).round();

  static double fromPaise(int paise) => paise / 100.0;

  /// Safely converts a SQLite numeric column (`int`, `double`, or `String`)
  /// stored as integer paise into an `int` without throwing cast errors.
  static int paiseFromDb(Object? value) {
    if (value == null) return 0;
    if (value is int) return value;
    if (value is num) return value.round();
    if (value is String) {
      final parsed = num.tryParse(value.trim());
      return parsed?.round() ?? 0;
    }
    return 0;
  }

  /// Safely converts a SQLite paise value into rupees (`double`).
  static double fromDbPaise(Object? value) => fromPaise(paiseFromDb(value));

  static double add(double a, double b) => fromPaise(toPaise(a) + toPaise(b));

  static double subtract(double a, double b) =>
      fromPaise(toPaise(a) - toPaise(b));

  static double sum(Iterable<double> values) {
    int total = 0;
    for (final v in values) {
      total += toPaise(v);
    }
    return fromPaise(total);
  }
}
