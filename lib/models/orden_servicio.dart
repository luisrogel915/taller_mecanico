import 'tipo_linea.dart';

/// Línea de servicio/repuesto asociada a una orden de trabajo.
///
/// Mapea la tabla `public.orden_servicios` de PostgreSQL:
/// `id, orden_id, servicio_id, nombre, precio, cantidad, tipo, factura_ref, created_at`
class OrdenServicio {
  const OrdenServicio({
    this.id,
    required this.ordenId,
    this.servicioId,
    required this.nombre,
    required this.precio,
    required this.cantidad,
    this.tipo = TipoLinea.servicio,
    this.facturaRef,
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

  /// Tipo de línea: servicio o repuesto.
  final TipoLinea tipo;

  /// Referencia de factura (opcional; normalmente usada en repuestos).
  final String? facturaRef;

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
      tipo: TipoLinea.fromPostgres(map['tipo'] as String?),
      facturaRef: _textoOpcional(map['factura_ref']),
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
      'tipo': tipo.valorDb,
      'factura_ref': facturaRef,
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
    TipoLinea? tipo,
    String? facturaRef,
    bool limpiarFacturaRef = false,
  }) {
    return OrdenServicio(
      id: id ?? this.id,
      ordenId: ordenId ?? this.ordenId,
      servicioId: servicioId ?? this.servicioId,
      nombre: nombre ?? this.nombre,
      precio: precio ?? this.precio,
      cantidad: cantidad ?? this.cantidad,
      tipo: tipo ?? this.tipo,
      facturaRef: limpiarFacturaRef ? null : (facturaRef ?? this.facturaRef),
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

  /// Normaliza texto opcional: vacío o solo espacios => `null`.
  static String? _textoOpcional(Object? valor) {
    final texto = (valor as String?)?.trim();
    if (texto == null || texto.isEmpty) return null;
    return texto;
  }

  @override
  String toString() =>
      'OrdenServicio(id: $id, ordenId: $ordenId, nombre: $nombre)';
}
