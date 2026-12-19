/// Structured local/database exception replacing network ApiException.
class LocalException implements Exception {
  final String message;
  final Object? cause;

  const LocalException(this.message, {this.cause});

  @override
  String toString() => message;
}
