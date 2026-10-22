import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/app_exception.dart';
import '../models/orden_de_trabajo.dart';

/// Capa de datos de [OrdenDeTrabajo].
///
/// Habla con la tabla `public.orden_de_trabajo` de Supabase.
class OrdenDeTrabajoService {
  OrdenDeTrabajoService({SupabaseClient? client}) : _client = client;

  /// Cliente de Supabase inyectado, si lo hay.
  ///
  /// Se resuelve de forma diferida para no exigir que Supabase esté
  /// inicializado al construir el servicio (por ejemplo, en pruebas).
  final SupabaseClient? _client;

  SupabaseClient get _db => _client ?? Supabase.instance.client;

  /// Columnas usadas para traer el vehículo y su cliente junto a la orden.
  static const String _selectConVehiculo =
      '*,vehiculos(*,Cliente(id,nombre,apellido))';

  /// Columnas que solo existen después de aplicar el bloque 4 del esquema.
  static const List<String> _columnasNuevas = ['kilometraje', 'anticipo'];

  /// `false` cuando la base de datos todavía no tiene esas columnas.
  ///
  /// Se consulta al guardar para poder avisar al usuario de que el
  /// kilometraje y el anticipo no se pudieron guardar.
  bool hayColumnasNuevas = true;

  /// Obtiene todas las órdenes, más recientes primero.
  Future<List<OrdenDeTrabajo>> obtenerOrdenes() async {
    return _ejecutar('obtener las órdenes', () async {
      final respuesta = await _db
          .from('orden_de_trabajo')
          .select(_selectConVehiculo)
          .order('fecha_de_ingreso', ascending: false);
      return respuesta.map(OrdenDeTrabajo.fromMap).toList();
    });
  }

  /// Obtiene las órdenes de un vehículo concreto.
  Future<List<OrdenDeTrabajo>> obtenerOrdenesPorVehiculo(int vehiculoId) async {
    return _ejecutar('obtener las órdenes del vehículo', () async {
      final respuesta = await _db
          .from('orden_de_trabajo')
          .select(_selectConVehiculo)
          .eq('vehiculo_id', vehiculoId)
          .order('fecha_de_ingreso', ascending: false);
      return respuesta.map(OrdenDeTrabajo.fromMap).toList();
    });
  }

  /// Obtiene una orden por su identificador.
  Future<OrdenDeTrabajo?> obtenerOrdenPorId(int id) async {
    return _ejecutar('obtener la orden', () async {
      final respuesta = await _db
          .from('orden_de_trabajo')
          .select(_selectConVehiculo)
          .eq('id', id)
          .maybeSingle();
      if (respuesta == null) return null;
      return OrdenDeTrabajo.fromMap(respuesta);
    });
  }

  /// Inserta una orden nueva y devuelve el registro con su `id` asignado.
  Future<OrdenDeTrabajo> guardarOrden(OrdenDeTrabajo orden) async {
    return _ejecutar('guardar la orden', () async {
      final respuesta = await _escribir(
        orden.toMap(),
        (datos) => _db.from('orden_de_trabajo').insert(datos).select(),
      );
      return OrdenDeTrabajo.fromMap(respuesta.single);
    });
  }

  /// Actualiza una orden existente.
  Future<OrdenDeTrabajo> actualizarOrden(OrdenDeTrabajo orden) async {
    final id = orden.id;
    if (id == null) {
      throw const AppException('No se puede actualizar una orden sin id');
    }
    return _ejecutar('actualizar la orden', () async {
      final respuesta = await _escribir(
        orden.toMap(),
        (datos) => _db
            .from('orden_de_trabajo')
            .update(datos)
            .eq('id', id)
            .select(),
      );
      return OrdenDeTrabajo.fromMap(respuesta.single);
    });
  }

  /// Ejecuta una escritura y, si la base de datos todavía no tiene las
  /// columnas nuevas, la reintenta sin ellas.
  ///
  /// PostgREST responde `PGRST204` ("Could not find the 'anticipo' column ...")
  /// cuando se envía una columna que su caché de esquema todavía no conoce.
  /// En ese caso la orden se guarda igual, pero sin kilometraje ni anticipo:
  /// es preferible a que no se pueda guardar ninguna orden hasta que el
  /// usuario aplique el `ALTER TABLE`.
  ///
  /// El reintento es seguro: el error se produce al resolver las columnas,
  /// antes de tocar la fila, así que no se escribe nada en el intento fallido.
  Future<List<Map<String, dynamic>>> _escribir(
    Map<String, dynamic> datos,
    Future<List<Map<String, dynamic>>> Function(Map<String, dynamic> datos)
    operacion,
  ) async {
    try {
      return await operacion(datos);
    } on PostgrestException catch (e) {
      if (e.code != 'PGRST204' || !hayColumnasNuevas) rethrow;

      hayColumnasNuevas = false;
      final sinNuevas = Map<String, dynamic>.from(datos)
        ..removeWhere((clave, _) => _columnasNuevas.contains(clave));
      return operacion(sinNuevas);
    }
  }

  /// Elimina una orden.
  ///
  /// Comprueba que la fila se borró de verdad: si la política RLS no deja
  /// eliminar esa fila, PostgREST responde 200 con un array vacío y sin error,
  /// y la app avisaría de un borrado que no ocurrió.
  Future<void> eliminarOrden(int id) async {
    await _ejecutar('eliminar la orden', () async {
      final filas = await _db
          .from('orden_de_trabajo')
          .delete()
          .eq('id', id)
          .select('id');
      if (filas.isEmpty) {
        throw const AppException(
          'La orden no existe o no tienes permiso para eliminarla.',
        );
      }
    });
  }

  /// Ejecuta una operación de base de datos traduciendo los errores de
  /// Supabase a [AppException] con mensajes en español.
  Future<T> _ejecutar<T>(String accion, Future<T> Function() operacion) async {
    try {
      return await operacion();
    } on AppException {
      rethrow;
    } on PostgrestException catch (e) {
      throw AppException(
        _mensajeDeError(e, accion),
        codigo: e.code,
        detalle: e.message,
      );
    } catch (e) {
      throw AppException(
        esErrorDeRed(e)
            ? 'No se pudo $accion. Revisa tu conexión a internet.'
            : 'No se pudo $accion.',
        detalle: e.toString(),
      );
    }
  }

  /// Traduce un error de PostgREST a un mensaje comprensible.
  static String _mensajeDeError(PostgrestException e, String accion) {
    switch (e.code) {
      case '42501':
        return 'No tienes permisos para $accion. Revisa las políticas RLS '
            'de la tabla "orden_de_trabajo" en Supabase.';
      case 'PGRST205':
        return 'La tabla "orden_de_trabajo" no existe en la base de datos.';
      case 'PGRST116':
        return 'El registro ya no existe. Actualiza la lista e inténtalo de '
            'nuevo.';
      case '23505':
        return 'Ya existe una orden con esos datos.';
      case '23502':
        return 'Faltan datos obligatorios de la orden. Revisa el formulario.';
      case '23503':
        return 'No se puede $accion: el vehículo o el cliente no existen.';
      case '22P02':
        return 'El estado, la fecha o el costo tienen un formato inválido. '
            'El estado debe ser: pendiente, en_proceso o entregado.';
      default:
        return 'No se pudo $accion. ${e.message}';
    }
  }
}
