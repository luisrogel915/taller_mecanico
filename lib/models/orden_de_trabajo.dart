import 'estado_orden.dart';
import 'vehiculo.dart';

/// Orden de trabajo del taller.
///
/// Mapea la tabla `public.orden_de_trabajo` de PostgreSQL:
/// `id, vehiculo_id, fecha_de_ingreso, estado, costo, anticipo, kilometraje,
///  fecha_de_entrega, descripcion_del_caso, created_at`
class OrdenDeTrabajo {
  const OrdenDeTrabajo({
    this.id,
    required this.vehiculoId,
    required this.fechaDeIngreso,
    required this.estado,
    required this.costo,
    this.anticipo = 0,
    this.kilometraje,
    this.fechaDeEntrega,
    this.descripcionDelCaso,
    this.garantiaHasta,
    this.garantiaKm,
    this.garantiaCondiciones,
    this.kmEntrega,
    this.vehiculo,
  });

  /// Identificador autoincremental. `null` en registros nuevos.
  final int? id;

  /// Vehículo al que corresponde la orden.
  final int vehiculoId;

  /// Fecha de ingreso del vehículo (columna `date`).
  ///
  /// Es nullable porque en la base de datos la columna admite `NULL`. Si se
  /// sustituyera por la fecha de hoy al leer, al guardar se persistiría una
  /// fecha que el usuario nunca confirmó.
  final DateTime? fechaDeIngreso;

  /// Estado de la orden. Columna `enum(estado_orden)`.
  final EstadoOrden estado;

  /// Costo estimado de la reparación. Columna `numeric`.
  final double costo;

  /// Monto que el cliente deja abonado por adelantado. Columna `numeric`.
  ///
  /// Es `0` cuando el cliente no ha abonado nada.
  final double anticipo;

  /// Kilometraje con el que ingresa el vehículo al taller. Columna `integer`.
  ///
  /// Es `null` cuando no se registró: las órdenes anteriores a este campo no
  /// tienen kilometraje y no se inventa uno.
  final int? kilometraje;

  /// Fecha de entrega. Columna `date`, opcional.
  final DateTime? fechaDeEntrega;

  /// Descripción del caso reportado por el cliente.
  final String? descripcionDelCaso;

  /// Fecha hasta la que aplica la garantía (columna `date`, opcional).
  final DateTime? garantiaHasta;

  /// Kilometraje límite de la garantía (columna `integer`, opcional).
  final int? garantiaKm;

  /// Condiciones de la garantía aplicables a esta orden.
  final String? garantiaCondiciones;

  /// Kilometraje con el que se entrega el vehículo (columna `integer`, opcional).
  final int? kmEntrega;

  /// Vehículo con su cliente, presente solo cuando la consulta incluye el
  /// join `vehiculos(*,Cliente(*))`.
  final Vehiculo? vehiculo;

  /// Saldo pendiente: lo que el cliente debe pagar al retirar el vehículo.
  ///
  /// La base de datos lo calcula con una columna generada
  /// (`costo - anticipo`). Aquí se repite la misma fórmula para que el valor
  /// sea correcto aunque el bloque 4 del esquema todavía no se haya aplicado.
  double get saldoPendiente => costo - anticipo;

  /// Construye una orden desde una fila de PostgreSQL.
  factory OrdenDeTrabajo.fromMap(Map<String, dynamic> map) {
    return OrdenDeTrabajo(
      id: _toInt(map['id']),
      vehiculoId: _toInt(map['vehiculo_id']) ?? 0,
      fechaDeIngreso: _toDate(map['fecha_de_ingreso']),
      estado: EstadoOrden.fromPostgres(map['estado'] as String?) ??
          EstadoOrden.pendiente,
      costo: _toDouble(map['costo']),
      anticipo: _toDouble(map['anticipo']),
      kilometraje: _toInt(map['kilometraje']),
      fechaDeEntrega: _toDate(map['fecha_de_entrega']),
      descripcionDelCaso: map['descripcion_del_caso'] as String?,
      garantiaHasta: _toDate(map['garantia_hasta']),
      garantiaKm: _toInt(map['garantia_km']),
      garantiaCondiciones: map['garantia_condiciones'] as String?,
      kmEntrega: _toInt(map['km_entrega']),
      vehiculo: _vehiculoAnidado(map['vehiculos']),
    );
  }

  /// Convierte la orden a una fila de PostgreSQL.
  ///
  /// Las fechas se envían en formato `YYYY-MM-DD`, que es lo que acepta la
  /// columna `date`. `id` se omite cuando es `null` para que PostgreSQL use
  /// la secuencia.
  ///
  /// `saldo_pendiente` no se envía: es una columna generada por PostgreSQL y
  /// la base de datos rechaza las escrituras en las columnas generadas.
  Map<String, dynamic> toMap() {
    final map = <String, dynamic>{
      'vehiculo_id': vehiculoId,
      'fecha_de_ingreso': fechaDeIngreso == null
          ? null
          : _formatFecha(fechaDeIngreso!),
      'estado': estado.toPostgres(),
      'costo': costo,
      'anticipo': anticipo,
      'kilometraje': kilometraje,
      'fecha_de_entrega':
          fechaDeEntrega == null ? null : _formatFecha(fechaDeEntrega!),
      'descripcion_del_caso': descripcionDelCaso,
      'garantia_hasta':
          garantiaHasta == null ? null : _formatFecha(garantiaHasta!),
      'garantia_km': garantiaKm,
      'garantia_condiciones': garantiaCondiciones,
      'km_entrega': kmEntrega,
    };
    if (id != null) {
      map['id'] = id;
    }
    return map;
  }

  /// Copia la orden con los campos indicados reemplazados.
  OrdenDeTrabajo copyWith({
    int? id,
    int? vehiculoId,
    DateTime? fechaDeIngreso,
    EstadoOrden? estado,
    double? costo,
    double? anticipo,
    int? kilometraje,
    DateTime? fechaDeEntrega,
    String? descripcionDelCaso,
    DateTime? garantiaHasta,
    int? garantiaKm,
    String? garantiaCondiciones,
    int? kmEntrega,
    Vehiculo? vehiculo,
    bool limpiarGarantiaHasta = false,
    bool limpiarGarantiaKm = false,
    bool limpiarGarantiaCondiciones = false,
    bool limpiarKmEntrega = false,
  }) {
    return OrdenDeTrabajo(
      id: id ?? this.id,
      vehiculoId: vehiculoId ?? this.vehiculoId,
      fechaDeIngreso: fechaDeIngreso ?? this.fechaDeIngreso,
      estado: estado ?? this.estado,
      costo: costo ?? this.costo,
      anticipo: anticipo ?? this.anticipo,
      kilometraje: kilometraje ?? this.kilometraje,
      fechaDeEntrega: fechaDeEntrega ?? this.fechaDeEntrega,
      descripcionDelCaso: descripcionDelCaso ?? this.descripcionDelCaso,
      garantiaHasta:
          limpiarGarantiaHasta ? null : (garantiaHasta ?? this.garantiaHasta),
      garantiaKm:
          limpiarGarantiaKm ? null : (garantiaKm ?? this.garantiaKm),
      garantiaCondiciones: limpiarGarantiaCondiciones
          ? null
          : (garantiaCondiciones ?? this.garantiaCondiciones),
      kmEntrega: limpiarKmEntrega ? null : (kmEntrega ?? this.kmEntrega),
      vehiculo: vehiculo ?? this.vehiculo,
    );
  }

  /// Convierte un `date` de PostgreSQL a [DateTime].
  ///
  /// Postgres devuelve las fechas como texto `YYYY-MM-DD`.
  static DateTime? _toDate(Object? valor) {
    if (valor == null) return null;
    if (valor is DateTime) return valor;
    return DateTime.tryParse(valor.toString());
  }

  /// Formatea una fecha como `YYYY-MM-DD`.
  static String _formatFecha(DateTime fecha) {
    final mes = fecha.month.toString().padLeft(2, '0');
    final dia = fecha.day.toString().padLeft(2, '0');
    return '${fecha.year}-$mes-$dia';
  }

  /// Convierte un `numeric` de PostgreSQL a `double`.
  ///
  /// Postgres puede devolver `numeric` como número o como texto según la
  /// precisión, por eso se contemplan ambos casos.
  static double _toDouble(Object? valor) {
    if (valor == null) return 0;
    if (valor is num) return valor.toDouble();
    return double.tryParse(valor.toString()) ?? 0;
  }

  /// Convierte un entero de PostgreSQL (bigint) a `int`.
  static int? _toInt(Object? valor) {
    if (valor == null) return null;
    if (valor is int) return valor;
    if (valor is num) return valor.toInt();
    return int.tryParse(valor.toString());
  }

  /// Extrae el vehículo anidado de un embedded resource de PostgREST.
  static Vehiculo? _vehiculoAnidado(Object? valor) {
    if (valor is Map<String, dynamic>) {
      return Vehiculo.fromMap(valor);
    }
    return null;
  }

  @override
  String toString() =>
      'OrdenDeTrabajo(id: $id, vehiculoId: $vehiculoId, estado: ${estado.valorPostgres})';
}
