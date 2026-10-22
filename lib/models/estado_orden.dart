/// Estados posibles de una orden de trabajo.
///
/// Los valores de [valorPostgres] corresponden exactamente al enum
/// `estado_orden` de PostgreSQL:
///
/// ```sql
/// create type estado_orden as enum ('pendiente', 'en_proceso', 'entregado');
/// ```
///
/// Insertar un valor fuera de esta lista hace que Postgres rechace la fila.
enum EstadoOrden {
  pendiente('pendiente', 'Pendiente'),
  enProceso('en_proceso', 'En proceso'),
  entregado('entregado', 'Entregado');

  const EstadoOrden(this.valorPostgres, this.etiqueta);

  /// Valor exacto almacenado en la columna `estado`.
  final String valorPostgres;

  /// Texto a mostrar en la interfaz.
  final String etiqueta;

  /// Convierte el valor de Postgres a su enum de Dart.
  ///
  /// Devuelve `null` si el valor no es reconocido, para que el modelo pueda
  /// tratarlo como dato inválido en lugar de fallar en tiempo de ejecución.
  static EstadoOrden? fromPostgres(String? valor) {
    if (valor == null) return null;
    for (final estado in EstadoOrden.values) {
      if (estado.valorPostgres == valor) return estado;
    }
    return null;
  }

  /// Convierte el enum de Dart a su valor de Postgres.
  String toPostgres() => valorPostgres;
}
