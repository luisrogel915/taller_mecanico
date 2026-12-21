import 'tipo_linea.dart';

/// Servicio o repuesto del catálogo del taller.
///
/// Mapea la tabla `public.servicios` de PostgreSQL:
/// `id, nombre, descripcion, precio_base, activo, tipo, created_at`
class Servicio {
  const Servicio({
    this.id,
    required this.nombre,
    this.descripcion,
    required this.precioBase,
    this.activo = true,
    this.tipo = TipoLinea.servicio,
  });

  /// Identificador autoincremental. `null` en registros nuevos.
  final int? id;

  /// Nombre del servicio.
  final String nombre;

  /// Descripción del servicio. Opcional.
  final String? descripcion;

  /// Precio base del servicio.
  final double precioBase;

  /// Indica si el servicio está disponible para usarse.
  final bool activo;

  /// Tipo de ítem del catálogo: servicio o repuesto.
  final TipoLinea tipo;

  /// Construye un servicio desde una fila de PostgreSQL.
  factory Servicio.fromMap(Map<String, dynamic> map) {
    return Servicio(
      id: _toInt(map['id']),
      nombre: (map['nombre'] as String?) ?? '',
      descripcion: _textoOpcional(map['descripcion']),
      precioBase: _toDouble(map['precio_base']) ?? 0,
      activo: _toBool(map['activo']),
      tipo: TipoLinea.fromPostgres(map['tipo'] as String?),
    );
  }

  /// Convierte el servicio a una fila de PostgreSQL.
  ///
  /// `id` se omite cuando es `null` para que PostgreSQL use la secuencia.
  Map<String, dynamic> toMap() {
    final map = <String, dynamic>{
      'nombre': nombre,
      'descripcion': descripcion,
      'precio_base': precioBase,
      'activo': activo,
      'tipo': tipo.valorDb,
    };
    if (id != null) {
      map['id'] = id;
    }
    return map;
  }

  /// Copia el servicio con los campos indicados reemplazados.
  Servicio copyWith({
    int? id,
    String? nombre,
    String? descripcion,
    double? precioBase,
    bool? activo,
    TipoLinea? tipo,
  }) {
    return Servicio(
      id: id ?? this.id,
      nombre: nombre ?? this.nombre,
      descripcion: descripcion ?? this.descripcion,
      precioBase: precioBase ?? this.precioBase,
      activo: activo ?? this.activo,
      tipo: tipo ?? this.tipo,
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

  /// Convierte un valor booleano de PostgreSQL a `bool`.
  static bool _toBool(Object? valor) {
    if (valor is bool) return valor;
    if (valor is num) return valor != 0;
    if (valor is String) {
      final texto = valor.trim().toLowerCase();
      if (texto == 'true' || texto == '1') return true;
      if (texto == 'false' || texto == '0') return false;
    }
    return true;
  }

  /// Normaliza un texto opcional: una cadena vacía se trata como `null`.
  static String? _textoOpcional(Object? valor) {
    if (valor is! String) return null;
    final texto = valor.trim();
    return texto.isEmpty ? null : texto;
  }

  @override
  String toString() =>
      'Servicio(id: $id, nombre: $nombre, precioBase: $precioBase)';
}
