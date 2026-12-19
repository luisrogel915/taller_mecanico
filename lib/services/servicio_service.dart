import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/app_exception.dart';
import '../core/sesion.dart';
import '../models/servicio.dart';

/// Capa de datos de [Servicio].
///
/// Habla con la tabla `public.servicios` de Supabase.
class ServicioService {
  ServicioService({SupabaseClient? client}) : _client = client;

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

  /// Obtiene todos los servicios del catálogo.
  Future<List<Servicio>> obtenerServicios() async {
    return _ejecutar('obtener los servicios', () async {
      final respuesta = await _db
          .from('servicios')
          .select('*')
          .order('id', ascending: false);
      return respuesta.map(Servicio.fromMap).toList();
    });
  }

  /// Obtiene los servicios activos disponibles para agregar a una orden.
  Future<List<Servicio>> obtenerServiciosActivos() async {
    return _ejecutar('obtener los servicios', () async {
      final respuesta = await _db
          .from('servicios')
          .select('*')
          .eq('activo', true)
          .order('nombre', ascending: true);
      return respuesta.map(Servicio.fromMap).toList();
    });
  }

  /// Inserta un servicio nuevo y devuelve el registro con su `id` asignado.
  Future<Servicio> guardarServicio(Servicio servicio) async {
    return _ejecutar('guardar el servicio', () async {
      final datos = servicio.toMap()..remove('id');
      final respuesta = await _db
          .from('servicios')
          .insert(datos)
          .select()
          .single();
      return Servicio.fromMap(respuesta);
    });
  }

  /// Actualiza un servicio existente.
  Future<Servicio> actualizarServicio(Servicio servicio) async {
    final id = servicio.id;
    if (id == null) {
      throw const AppException('No se puede actualizar un servicio sin id');
    }
    return _ejecutar('actualizar el servicio', () async {
      final datos = servicio.toMap()..remove('id');
      final respuesta = await _db
          .from('servicios')
          .update(datos)
          .eq('id', id)
          .select()
          .single();
      return Servicio.fromMap(respuesta);
    });
  }

  /// Activa o desactiva un servicio.
  ///
  /// Comprueba que la fila se actualizó de verdad: si la política RLS no deja
  /// modificar esa fila, PostgREST responde 200 con un array vacío y sin error,
  /// y la app avisaría de un cambio que no ocurrió.
  Future<void> cambiarActivo(int id, {required bool activo}) async {
    await _ejecutar('actualizar el servicio', () async {
      final filas = await _db
          .from('servicios')
          .update({'activo': activo})
          .eq('id', id)
          .select('id');
      if (filas.isEmpty) {
        throw const AppException(
          'El servicio no existe o no tienes permiso para modificarlo.',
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
        return 'La tabla "servicios" no existe en la base de datos.';
      case 'PGRST116':
        return 'El registro ya no existe. Actualiza la lista e inténtalo de '
            'nuevo.';
      case '23505':
        return 'Ya existe un servicio con esos datos.';
      case '23502':
        return 'Faltan datos obligatorios del servicio. Revisa el formulario.';
      case '23503':
        return 'No se puede $accion: hay registros relacionados.';
      default:
        return 'No se pudo $accion. ${e.message}';
    }
  }
}
