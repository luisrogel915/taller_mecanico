import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/app_exception.dart';
import '../core/sesion.dart';
import '../models/vehiculo.dart';

/// Capa de datos de [Vehiculo].
///
/// Habla con la tabla `public.vehiculos` de Supabase.
class VehiculoService {
  VehiculoService({SupabaseClient? client}) : _client = client;

  /// Cliente de Supabase inyectado, si lo hay.
  ///
  /// Se resuelve de forma diferida para no exigir que Supabase esté
  /// inicializado al construir el servicio (por ejemplo, en pruebas).
  final SupabaseClient? _client;

  SupabaseClient get _db => _client ?? Supabase.instance.client;

  /// `true` si en este momento hay una sesión iniciada.
  ///
  /// Se consulta en el momento del error porque la misma respuesta `42501`
  /// significa cosas distintas con y sin sesión: sin sesión hay que volver al
  /// login; con sesión es un problema de política RLS y no se debe cerrar.
  bool get _haySesion => _db.auth.currentSession != null;

  /// Columnas usadas para traer el cliente propietario junto al vehículo.
  ///
  /// Incluye los datos de contacto para que estén disponibles allí donde se
  /// muestre el cliente. Se expone para las pruebas, que comprueban que el
  /// join no vuelva a perder columnas.
  static const String selectConCliente =
      '*,Cliente(id,nombre,apellido,telefono,correo,direccion)';

  /// Obtiene todos los vehículos, incluyendo el cliente propietario.
  Future<List<Vehiculo>> obtenerVehiculos() async {
    return _ejecutar('obtener los vehículos', () async {
      final respuesta = await _db
          .from('vehiculos')
          .select(selectConCliente)
          .order('id', ascending: false);
      return respuesta.map(Vehiculo.fromMap).toList();
    });
  }

  /// Obtiene los vehículos de un cliente concreto.
  Future<List<Vehiculo>> obtenerVehiculosPorCliente(int clienteId) async {
    return _ejecutar('obtener los vehículos del cliente', () async {
      final respuesta = await _db
          .from('vehiculos')
          .select(selectConCliente)
          .eq('cliente_id', clienteId)
          .order('id', ascending: false);
      return respuesta.map(Vehiculo.fromMap).toList();
    });
  }

  /// Obtiene un vehículo por su identificador.
  Future<Vehiculo?> obtenerVehiculoPorId(int id) async {
    return _ejecutar('obtener el vehículo', () async {
      final respuesta = await _db
          .from('vehiculos')
          .select(selectConCliente)
          .eq('id', id)
          .maybeSingle();
      if (respuesta == null) return null;
      return Vehiculo.fromMap(respuesta);
    });
  }

  /// Inserta un vehículo nuevo y devuelve el registro con su `id` asignado.
  Future<Vehiculo> guardarVehiculo(Vehiculo vehiculo) async {
    return _ejecutar('guardar el vehículo', () async {
      final respuesta = await _db
          .from('vehiculos')
          .insert(vehiculo.toMap())
          .select()
          .single();
      return Vehiculo.fromMap(respuesta);
    });
  }

  /// Actualiza un vehículo existente.
  ///
  /// Con [quitarFoto] en `true` se envía `foto_url = null` aunque el vehículo
  /// no traiga foto: es la única forma de borrar la foto guardada, porque
  /// [Vehiculo.toMap] omite la columna cuando no hay valor.
  Future<Vehiculo> actualizarVehiculo(
    Vehiculo vehiculo, {
    bool quitarFoto = false,
  }) async {
    final id = vehiculo.id;
    if (id == null) {
      throw const AppException('No se puede actualizar un vehículo sin id');
    }
    return _ejecutar('actualizar el vehículo', () async {
      final datos = vehiculo.toMap();
      if (quitarFoto) {
        datos['foto_url'] = null;
      }
      final respuesta = await _db
          .from('vehiculos')
          .update(datos)
          .eq('id', id)
          .select()
          .single();
      return Vehiculo.fromMap(respuesta);
    });
  }

  /// Elimina un vehículo.
  ///
  /// Comprueba que la fila se borró de verdad: si la política RLS no deja
  /// eliminar esa fila, PostgREST responde 200 con un array vacío y sin error,
  /// y la app avisaría de un borrado que no ocurrió.
  Future<void> eliminarVehiculo(int id) async {
    await _ejecutar('eliminar el vehículo', () async {
      final filas =
          await _db.from('vehiculos').delete().eq('id', id).select('id');
      if (filas.isEmpty) {
        throw const AppException(
          'El vehículo no existe o no tienes permiso para eliminarlo.',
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
      avisarSiLaSesionNoSirve(e, haySesion: _haySesion);
      throw AppException(
        mensajeDeError(e, accion),
        codigo: e.code,
        detalle: e.message,
      );
    } catch (e) {
      if (avisarSiLaSesionNoSirve(e, haySesion: _haySesion)) {
        throw AppException(mensajeSesionExpirada, detalle: e.toString());
      }
      throw AppException(
        esErrorDeRed(e)
            ? 'No se pudo $accion. Revisa tu conexión a internet.'
            : 'No se pudo $accion.',
        detalle: e.toString(),
      );
    }
  }

  /// Traduce un error de PostgREST a un mensaje comprensible.
  static String mensajeDeError(PostgrestException e, String accion) {
    switch (e.code) {
      case '42501':
        return mensajeSinPermiso;
      case 'PGRST205':
        return 'La tabla "vehiculos" no existe en la base de datos.';
      case 'PGRST204':
        return 'La columna "foto_url" no existe en la tabla "vehiculos". '
            'Ejecuta el ALTER TABLE que está en supabase/schema.sql.';
      case 'PGRST116':
        return 'El registro ya no existe. Actualiza la lista e inténtalo de '
            'nuevo.';
      case '23505':
        return 'Ya existe un vehículo con esos datos.';
      case '23502':
        return 'Faltan datos obligatorios del vehículo. Revisa el formulario.';
      case '23503':
        return 'No se puede $accion: el vehículo tiene órdenes de trabajo '
            'asociadas.';
      case '22P02':
        return 'El año del vehículo no es un número válido.';
      default:
        return 'No se pudo $accion. ${e.message}';
    }
  }
}
