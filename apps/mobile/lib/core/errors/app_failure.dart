enum FailureKind { offline, server, notFound, unknown }

/// Error surfaced by repositories. `offline` lets screens show the
/// disconnected state instead of a generic error.
class AppFailure implements Exception {
  const AppFailure(this.message, {this.kind = FailureKind.unknown});

  const AppFailure.offline([String message = 'Sin conexión con el servidor'])
    : this(message, kind: FailureKind.offline);

  final String message;
  final FailureKind kind;

  @override
  String toString() => 'AppFailure($kind): $message';
}
