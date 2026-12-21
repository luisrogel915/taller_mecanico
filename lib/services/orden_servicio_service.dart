import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/app_exception.dart';
import '../core/sesion.dart';
import '../models/orden_servicio.dart';

/// Capa de datos de [OrdenServicio].
///
/// Habla con la tabla `public.orden_servicios` de Supabase.
class OrdenServicioService {
  OrdenServicioService({SupabaseClient? client}) : _client = client;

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

  /// Obtiene las líneas de servicio de una orden.
  Future<List<OrdenServicio>> obtenerPorOrden(int ordenId) async {
    return _ejecutar('obtener los servicios de la orden', () async {
      final respuesta = await _db
          .from('orden_servicios')
          .select('*')
          .eq('orden_id', ordenId)
          .order('id', ascending: true);
      return respuesta.map(OrdenServicio.fromMap).toList();
    });
  }

  /// Agrega una línea de servicio a una orden.
  /// Obtiene líneas recientes para calcular atajos (más usadas).
  ///
  /// Se ordena por `id` descendente para poder tomar el precio más reciente.
  Future<List<OrdenServicio>> obtenerLineasRecientes({int limite = 200}) async {
    return _ejecutar('obtener los servicios recientes', () async {
      final respuesta = await _db
          .from('orden_servicios')
          .select('*')
          .order('id', ascending: false)
          .limit(limite);
      return respuesta.map(OrdenServicio.fromMap).toList();
    });
  }

  Future<OrdenServicio> agregar(OrdenServicio linea) async {
    return _ejecutar('agregar el servicio a la orden', () async {
      final datos = linea.toMap()..remove('id');
      final respuesta = await _db
          .from('orden_servicios')
          .insert(datos)
          .select()
          .single();
      return OrdenServicio.fromMap(respuesta);
    });
  }

  /// Actualiza una línea de servicio existente.
  Future<OrdenServicio> actualizar(OrdenServicio linea) async {
    final id = linea.id;
    if (id == null) {
      throw const AppException(
        'No se puede actualizar un servicio de la orden sin id',
      );
    }
    return _ejecutar('actualizar el servicio de la orden', () async {
      final datos = linea.toMap()..remove('id');
      final respuesta = await _db
          .from('orden_servicios')
          .update(datos)
          .eq('id', id)
          .select()
          .single();
      return OrdenServicio.fromMap(respuesta);
    });
  }

  /// Elimina una línea de servicio de la orden.
  ///
  /// Comprueba que la fila se borró de verdad: si la política RLS no deja
  /// eliminar esa fila, PostgREST responde 200 con un array vacío y sin error,
  /// y la app avisaría de un borrado que no ocurrió.
  Future<void> eliminar(int id) async {
    await _ejecutar('eliminar el servicio de la orden', () async {
      final filas = await _db
          .from('orden_servicios')
          .delete()
          .eq('id', id)
          .select('id');
      if (filas.isEmpty) {
        throw const AppException(
          'El servicio no existe o no tienes permiso para eliminarlo.',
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
        return 'La tabla "orden_servicios" no existe en la base de datos.';
      case 'PGRST116':
        return 'El registro ya no existe. Actualiza la lista e inténtalo de '
            'nuevo.';
      case '23505':
        return 'Ya existe un registro con esos datos.';
      case '23502':
        return 'Faltan datos obligatorios del servicio. Revisa el formulario.';
      case '23503':
        return 'No se puede $accion: la orden o el servicio no existen.';
      case '22P02':
        return 'El precio o la cantidad tienen un formato inválido.';
      default:
        return 'No se pudo $accion. ${e.message}';
    }
  }
}
