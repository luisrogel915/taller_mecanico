/// Cliente del taller mecánico.
///
/// Mapea la tabla `public."Cliente"` de PostgreSQL:
/// `id, nombre, apellido, telefono, correo, direccion, created_at`
class Cliente {
  const Cliente({
    this.id,
    required this.nombre,
    required this.apellido,
    required this.telefono,
    this.correo,
    this.direccion,
  });

  /// Identificador autoincremental. `null` en registros nuevos.
  final int? id;

  /// Nombres del cliente.
  final String nombre;

  /// Apellidos del cliente.
  final String apellido;

  /// Teléfono de contacto.
  final String telefono;

  /// Correo electrónico. Opcional en la base de datos.
  final String? correo;

  /// Dirección. Opcional en la base de datos.
  final String? direccion;

  /// Construye un cliente desde una fila de PostgreSQL.
  factory Cliente.fromMap(Map<String, dynamic> map) {
    return Cliente(
      id: _toInt(map['id']),
      nombre: (map['nombre'] as String?) ?? '',
      apellido: (map['apellido'] as String?) ?? '',
      telefono: (map['telefono'] as String?) ?? '',
      correo: map['correo'] as String?,
      direccion: map['direccion'] as String?,
    );
  }

  /// Convierte el cliente a una fila de PostgreSQL.
  ///
  /// `id` se omite cuando es `null` para que PostgreSQL use la secuencia; si
  /// se enviara `id: null` explícitamente, se violaría la restricción
  /// NOT NULL en vez de autogenerarse.
  Map<String, dynamic> toMap() {
    final map = <String, dynamic>{
      'nombre': nombre,
      'apellido': apellido,
      'telefono': telefono,
      'correo': correo,
      'direccion': direccion,
    };
    if (id != null) {
      map['id'] = id;
    }
    return map;
  }

  /// Copia el cliente con los campos indicados reemplazados.
  Cliente copyWith({
    int? id,
    String? nombre,
    String? apellido,
    String? telefono,
    String? correo,
    String? direccion,
  }) {
    return Cliente(
      id: id ?? this.id,
      nombre: nombre ?? this.nombre,
      apellido: apellido ?? this.apellido,
      telefono: telefono ?? this.telefono,
      correo: correo ?? this.correo,
      direccion: direccion ?? this.direccion,
    );
  }

  /// Nombre completo para mostrar en listas.
  String get nombreCompleto => '$nombre $apellido'.trim();

  /// Convierte un entero de PostgreSQL (bigint) a `int`.
  static int? _toInt(Object? valor) {
    if (valor == null) return null;
    if (valor is int) return valor;
    if (valor is num) return valor.toInt();
    return int.tryParse(valor.toString());
  }

  @override
  String toString() => 'Cliente(id: $id, nombre: $nombre, apellido: $apellido)';
}
