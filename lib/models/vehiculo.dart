import 'cliente.dart';

/// Vehículo de un cliente del taller.
///
/// Mapea la tabla `public.vehiculos` de PostgreSQL:
/// `id, cliente_id, modelo, marca, "año", placa, foto_url, created_at`
///
/// Nota: la columna se llama `año` en la base de datos, pero Dart no admite
/// la `ñ` en identificadores, por eso la propiedad Dart es [anio].
class Vehiculo {
  const Vehiculo({
    this.id,
    required this.clienteId,
    required this.modelo,
    required this.marca,
    required this.anio,
    required this.placa,
    this.cliente,
    this.fotoUrl,
  });

  /// Identificador autoincremental. `null` en registros nuevos.
  final int? id;

  /// Cliente propietario del vehículo.
  final int clienteId;

  /// Modelo del vehículo.
  final String modelo;

  /// Marca del vehículo.
  final String marca;

  /// Año del vehículo. Columna `año` en PostgreSQL.
  final int anio;

  /// Placa de matrícula.
  final String placa;

  /// Cliente propietario, presente solo cuando la consulta incluye el join
  /// `Cliente(*)` (embedded resource de PostgREST).
  final Cliente? cliente;

  /// URL pública de la foto del vehículo en Supabase Storage.
  ///
  /// Es `null` cuando el vehículo todavía no tiene foto. La columna
  /// `foto_url` se añadió después que el resto de la tabla, por eso
  /// [toMap] solo la incluye cuando hay valor: así la app sigue guardando
  /// vehículos aunque el `ALTER TABLE` aún no se haya aplicado.
  final String? fotoUrl;

  /// Construye un vehículo desde una fila de PostgreSQL.
  ///
  /// Si la fila trae el join `Cliente(*)`, la clave `Cliente` del mapa
  /// contiene un `Map<String, dynamic>` con los datos del cliente.
  factory Vehiculo.fromMap(Map<String, dynamic> map) {
    return Vehiculo(
      id: _toInt(map['id']),
      clienteId: _toInt(map['cliente_id']) ?? 0,
      modelo: (map['modelo'] as String?) ?? '',
      marca: (map['marca'] as String?) ?? '',
      anio: _toInt(map['año']) ?? 0,
      placa: (map['placa'] as String?) ?? '',
      cliente: _clienteAnidado(map['Cliente']),
      fotoUrl: _fotoUrl(map['foto_url']),
    );
  }

  /// Convierte el vehículo a una fila de PostgreSQL.
  ///
  /// La columna `foto_url` solo se envía si el vehículo tiene foto: es una
  /// columna opcional y no siempre existe en la base de datos.
  Map<String, dynamic> toMap() {
    final map = <String, dynamic>{
      'cliente_id': clienteId,
      'modelo': modelo,
      'marca': marca,
      'año': anio,
      'placa': placa,
    };
    if (fotoUrl != null) {
      map['foto_url'] = fotoUrl;
    }
    if (id != null) {
      map['id'] = id;
    }
    return map;
  }

  /// Copia el vehículo con los campos indicados reemplazados.
  Vehiculo copyWith({
    int? id,
    int? clienteId,
    String? modelo,
    String? marca,
    int? anio,
    String? placa,
    Cliente? cliente,
    String? fotoUrl,
  }) {
    return Vehiculo(
      id: id ?? this.id,
      clienteId: clienteId ?? this.clienteId,
      modelo: modelo ?? this.modelo,
      marca: marca ?? this.marca,
      anio: anio ?? this.anio,
      placa: placa ?? this.placa,
      cliente: cliente ?? this.cliente,
      fotoUrl: fotoUrl ?? this.fotoUrl,
    );
  }

  /// Descripción corta para listas.
  String get descripcion => '$marca $modelo · $placa';

  /// Extrae el cliente anidado de un embedded resource de PostgREST.
  static Cliente? _clienteAnidado(Object? valor) {
    if (valor is Map<String, dynamic>) {
      return Cliente.fromMap(valor);
    }
    return null;
  }

  /// Normaliza la columna `foto_url`: una cadena vacía se trata como "sin foto".
  static String? _fotoUrl(Object? valor) {
    if (valor is! String) return null;
    final texto = valor.trim();
    return texto.isEmpty ? null : texto;
  }

  /// Convierte un entero de PostgreSQL (bigint) a `int`.
  static int? _toInt(Object? valor) {
    if (valor == null) return null;
    if (valor is int) return valor;
    if (valor is num) return valor.toInt();
    return int.tryParse(valor.toString());
  }

  @override
  String toString() => 'Vehiculo(id: $id, marca: $marca, modelo: $modelo, placa: $placa)';
}
