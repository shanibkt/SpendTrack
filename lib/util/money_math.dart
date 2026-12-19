/// Exact integer-paise monetary helpers to prevent IEEE-754 floating-point drift.
class MoneyMath {
  MoneyMath._();

  static int toPaise(double amount) => (amount * 100).round();

  static double fromPaise(int paise) => paise / 100.0;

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
