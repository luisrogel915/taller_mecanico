/// Línea de servicio asociada a una orden de trabajo.
///
/// Mapea la tabla `public.orden_servicios` de PostgreSQL:
/// `id, orden_id, servicio_id, nombre, precio, cantidad, created_at`
class OrdenServicio {
  const OrdenServicio({
    this.id,
    required this.ordenId,
    this.servicioId,
    required this.nombre,
    required this.precio,
    required this.cantidad,
  });

  /// Identificador autoincremental. `null` en registros nuevos.
  final int? id;

  /// Orden a la que pertenece la línea.
  final int ordenId;

  /// Servicio del catálogo del que proviene la línea.
  ///
  /// Es `null` cuando la línea fue cargada como "servicio suelto".
  final int? servicioId;

  /// Nombre del servicio al momento de agregarlo a la orden.
  final String nombre;

  /// Precio unitario de la línea.
  final double precio;

  /// Cantidad de unidades del servicio.
  final double cantidad;

  /// Subtotal de la línea.
  double get subtotal => precio * cantidad;

  /// Construye una línea desde una fila de PostgreSQL.
  factory OrdenServicio.fromMap(Map<String, dynamic> map) {
    return OrdenServicio(
      id: _toInt(map['id']),
      ordenId: _toInt(map['orden_id']) ?? 0,
      servicioId: _toInt(map['servicio_id']),
      nombre: (map['nombre'] as String?) ?? '',
      precio: _toDouble(map['precio']) ?? 0,
      cantidad: _toDouble(map['cantidad']) ?? 0,
    );
  }

  /// Convierte la línea a una fila de PostgreSQL.
  ///
  /// `id` se omite siempre porque en la base de datos es una columna
  /// `generated always as identity`.
  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'orden_id': ordenId,
      'servicio_id': servicioId,
      'nombre': nombre,
      'precio': precio,
      'cantidad': cantidad,
    };
  }

  /// Copia la línea con los campos indicados reemplazados.
  OrdenServicio copyWith({
    int? id,
    int? ordenId,
    int? servicioId,
    String? nombre,
    double? precio,
    double? cantidad,
  }) {
    return OrdenServicio(
      id: id ?? this.id,
      ordenId: ordenId ?? this.ordenId,
      servicioId: servicioId ?? this.servicioId,
      nombre: nombre ?? this.nombre,
      precio: precio ?? this.precio,
      cantidad: cantidad ?? this.cantidad,
    );
  }

  /// Convierte un entero de PostgreSQL (bigint) a `int`.
  static int? _toInt(Object? valor) {
    if (valor == null) return null;
    if (valor is int) return valor;
    if (valor is num) return valor.toInt();
    return int.tryParse(valor.toString());
  }

  /// Convierte un valor numérico de PostgreSQL a `double`.
  static double? _toDouble(Object? valor) {
    if (valor == null) return null;
    if (valor is double) return valor;
    if (valor is num) return valor.toDouble();
    return double.tryParse(valor.toString());
  }

  @override
  String toString() =>
      'OrdenServicio(id: $id, ordenId: $ordenId, nombre: $nombre)';
}
