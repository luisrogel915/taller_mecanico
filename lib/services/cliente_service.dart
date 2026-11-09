import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/app_exception.dart';
import '../core/sesion.dart';
import '../models/cliente.dart';

/// Capa de datos de [Cliente].
///
/// Habla con la tabla `public."Cliente"` de Supabase.
class ClienteService {
  ClienteService({SupabaseClient? client}) : _client = client;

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

  /// Columna que solo existe después de aplicar el bloque 5 del esquema.
  static const String _columnaNit = 'nit';

  /// `false` cuando la base de datos todavía no tiene la columna `nit`.
  ///
  /// Se consulta al guardar para poder avisar al usuario de que el NIT no se
  /// pudo guardar, sin impedir el registro del cliente.
  bool hayColumnaNit = true;

  /// `true` cuando el error indica que la base de datos todavía no conoce la
  /// columna `nit`.
  ///
  /// PostgREST responde `PGRST204` ("Could not find the 'nit' column of
  /// 'Cliente' in the schema cache") cuando el payload incluye una columna
  /// que su caché de esquema todavía no conoce.
  static bool esColumnaNitDesconocida(PostgrestException e) =>
      e.code == 'PGRST204';

  /// Obtiene todos los clientes.
  Future<List<Cliente>> obtenerClientes() async {
    return _ejecutar('obtener los clientes', () async {
      final respuesta = await _db
          .from('Cliente')
          .select('*')
          .order('id', ascending: false);
      return respuesta.map(Cliente.fromMap).toList();
    });
  }

  /// Obtiene un cliente por su identificador.
  Future<Cliente?> obtenerClientePorId(int id) async {
    return _ejecutar('obtener el cliente', () async {
      final respuesta = await _db
          .from('Cliente')
          .select('*')
          .eq('id', id)
          .maybeSingle();
      if (respuesta == null) return null;
      return Cliente.fromMap(respuesta);
    });
  }

  /// Inserta un cliente nuevo y devuelve el registro con su `id` asignado.
  Future<Cliente> guardarCliente(Cliente cliente) async {
    return _ejecutar('guardar el cliente', () async {
      final respuesta = await _escribir(
        cliente.toMap(),
        (datos) => _db.from('Cliente').insert(datos).select().single(),
      );
      return Cliente.fromMap(respuesta);
    });
  }

  /// Actualiza un cliente existente.
  Future<Cliente> actualizarCliente(Cliente cliente) async {
    final id = cliente.id;
    if (id == null) {
      throw const AppException('No se puede actualizar un cliente sin id');
    }
    return _ejecutar('actualizar el cliente', () async {
      final respuesta = await _escribir(
        cliente.toMap(),
        (datos) => _db
            .from('Cliente')
            .update(datos)
            .eq('id', id)
            .select()
            .single(),
      );
      return Cliente.fromMap(respuesta);
    });
  }

  /// Ejecuta una escritura y, si la base de datos todavía no tiene la columna
  /// `nit`, la reintenta sin ella.
  ///
  /// PostgREST responde `PGRST204` ("Could not find the 'nit' column of
  /// 'Cliente' in the schema cache") cuando se envía una columna que su caché
  /// de esquema todavía no conoce. En ese caso el cliente se guarda igual,
  /// pero sin NIT: es preferible a que no se pueda registrar ningún cliente
  /// hasta que el usuario aplique el `ALTER TABLE`.
  ///
  /// El reintento es seguro: el error se produce al resolver las columnas,
  /// antes de tocar la fila, así que no se escribe nada en el intento fallido.
  ///
  /// Cuando ya se sabe que la columna no existe, se escribe sin ella desde el
  /// principio: reintentar con la misma operación volvería a fallar.
  Future<T> _escribir<T>(
    Map<String, dynamic> datos,
    Future<T> Function(Map<String, dynamic> datos) operacion,
  ) async {
    if (!hayColumnaNit) {
      return operacion(_sinNit(datos));
    }

    try {
      return await operacion(datos);
    } on PostgrestException catch (e) {
      if (!esColumnaNitDesconocida(e)) rethrow;

      hayColumnaNit = false;
      return operacion(_sinNit(datos));
    }
  }

  /// Copia de [datos] sin la columna `nit`.
  Map<String, dynamic> _sinNit(Map<String, dynamic> datos) {
    return Map<String, dynamic>.from(datos)..remove(_columnaNit);
  }

  /// Elimina un cliente.
  ///
  /// Comprueba que la fila se borró de verdad: si la política RLS no deja
  /// eliminar esa fila, PostgREST responde 200 con un array vacío y sin error,
  /// y la app avisaría de un borrado que no ocurrió.
  Future<void> eliminarCliente(int id) async {
    await _ejecutar('eliminar el cliente', () async {
      final filas =
          await _db.from('Cliente').delete().eq('id', id).select('id');
      if (filas.isEmpty) {
        throw const AppException(
          'El cliente no existe o no tienes permiso para eliminarlo.',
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
        _mensajeDeError(e, accion),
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
  static String _mensajeDeError(PostgrestException e, String accion) {
    switch (e.code) {
      case '42501':
        return mensajeSinPermiso;
      case 'PGRST205':
        return 'La tabla "Cliente" no existe en la base de datos.';
      case 'PGRST116':
        return 'El registro ya no existe. Actualiza la lista e inténtalo de '
            'nuevo.';
      case '23505':
        return 'Ya existe un cliente con esos datos.';
      case '23502':
        return 'Faltan datos obligatorios del cliente. Revisa el formulario.';
      case '23503':
        return 'No se puede $accion: hay registros relacionados.';
      default:
        return 'No se pudo $accion. ${e.message}';
    }
  }
}
