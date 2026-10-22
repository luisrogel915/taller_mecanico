/// Excepción de dominio para errores de la capa de datos.
///
/// Envuelve los errores de Supabase (PostgrestException) y los de red para
/// que la UI pueda mostrar un mensaje útil en español sin conocer detalles
/// técnicos de PostgREST.
class AppException implements Exception {
  const AppException(this.mensaje, {this.codigo, this.detalle});

  /// Mensaje listo para mostrar en un SnackBar.
  final String mensaje;

  /// Código de error de Postgres/PostgREST, si lo hubo (p. ej. '42501').
  final String? codigo;

  /// Detalle técnico original, útil para logs.
  final String? detalle;

  @override
  String toString() => mensaje;
}

/// Indica si el error es de red (conexión caída o tiempo de espera).
///
/// Se comprueba por nombre de tipo en lugar de capturar `SocketException`
/// directamente, porque `dart:io` no existe en web y la app también compila
/// para navegador.
bool esErrorDeRed(Object error) {
  final tipo = error.runtimeType.toString();
  return tipo == 'SocketException' ||
      tipo == 'ClientException' ||
      tipo == 'HandshakeException' ||
      tipo == 'TimeoutException';
}
