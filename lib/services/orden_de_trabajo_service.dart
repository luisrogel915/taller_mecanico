import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/app_exception.dart';
import '../core/sesion.dart';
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

  /// `true` si en este momento hay una sesión iniciada.
  ///
  /// Se consulta en el momento del error porque la misma respuesta `42501`
  /// significa cosas distintas con y sin sesión: sin sesión hay que volver al
  /// login; con sesión es un problema de política RLS y no se debe cerrar.
  bool get _haySesion => _db.auth.currentSession != null;

  /// Columnas usadas para traer el vehículo y su cliente junto a la orden.
  ///
  /// Incluye el teléfono, el correo y la dirección porque el recibo en PDF los
  /// imprime. El NIT se incluye solo si la base de datos tiene esa columna: si
  /// no, la consulta se repite con [selectSinNit].
  ///
  /// Se expone para las pruebas, que comprueban que el join no vuelva a
  /// perder columnas.
  static const String selectConVehiculo =
      '*,vehiculos(*,Cliente(id,nombre,apellido,telefono,correo,direccion,nit))';

  /// Select de respaldo para cuando `Cliente` todavía no tiene la columna
  /// `nit`.
  ///
  /// El fallback solo elimina el NIT: conserva los datos de contacto.
  static const String selectSinNit =
      '*,vehiculos(*,Cliente(id,nombre,apellido,telefono,correo,direccion))';

  /// Columnas que solo existen después de aplicar el bloque 4 del esquema.
  static const List<String> _columnasNuevas = ['kilometraje', 'anticipo'];

  /// `false` cuando la base de datos todavía no tiene esas columnas.
  ///
  /// Se consulta al guardar para poder avisar al usuario de que el
  /// kilometraje y el anticipo no se pudieron guardar.
  bool hayColumnasNuevas = true;

  /// `true` cuando la base de datos todavía no tiene la columna `nit` en
  /// `Cliente` y las consultas se hacen sin ella.
  bool clienteSinNit = false;

  /// `true` cuando el error indica que la base de datos todavía no conoce la
  /// columna `nit` de `Cliente`.
  ///
  /// Se aceptan los dos códigos posibles según quién resuelva la columna:
  /// PostgreSQL responde `42703` ("column Cliente.nit does not exist") al
  /// resolver el `select` del join, y la caché de esquema de PostgREST
  /// responde `PGRST204` ("Could not find the 'nit' column of 'Cliente' in the
  /// schema cache").
  static bool esColumnaNitDesconocida(PostgrestException e) =>
      e.code == '42703' || e.code == 'PGRST204';

  /// Obtiene todas las órdenes, más recientes primero.
  Future<List<OrdenDeTrabajo>> obtenerOrdenes() async {
    return _ejecutar('obtener las órdenes', () async {
      final respuesta = await _consultar(
        (select) => _db
            .from('orden_de_trabajo')
            .select(select)
            .order('fecha_de_ingreso', ascending: false),
      );
      return respuesta.map(OrdenDeTrabajo.fromMap).toList();
    });
  }

  /// Obtiene las órdenes de un vehículo concreto.
  Future<List<OrdenDeTrabajo>> obtenerOrdenesPorVehiculo(int vehiculoId) async {
    return _ejecutar('obtener las órdenes del vehículo', () async {
      final respuesta = await _consultar(
        (select) => _db
            .from('orden_de_trabajo')
            .select(select)
            .eq('vehiculo_id', vehiculoId)
            .order('fecha_de_ingreso', ascending: false),
      );
      return respuesta.map(OrdenDeTrabajo.fromMap).toList();
    });
  }

  /// Obtiene una orden por su identificador.
  Future<OrdenDeTrabajo?> obtenerOrdenPorId(int id) async {
    return _ejecutar('obtener la orden', () async {
      final respuesta = await _consultar(
        (select) => _db
            .from('orden_de_trabajo')
            .select(select)
            .eq('id', id)
            .limit(1),
      );
      if (respuesta.isEmpty) return null;
      return OrdenDeTrabajo.fromMap(respuesta.first);
    });
  }

  /// Ejecuta una consulta de órdenes con el join del vehículo y su cliente.
  ///
  /// Si `Cliente` no tiene la columna `nit`, PostgREST responde `42703`
  /// ("column Cliente.nit does not exist") y la consulta se repite con el
  /// select de respaldo. Así el listado de órdenes nunca deja de cargar por
  /// un `ALTER TABLE` pendiente.
  ///
  /// Cuando ya se sabe que la columna no existe, se consulta directo con el
  /// select de respaldo: reintentar con el select completo fallaría otra vez
  /// con el mismo error.
  Future<List<Map<String, dynamic>>> _consultar(
    Future<List<Map<String, dynamic>>> Function(String select) consulta,
  ) async {
    if (clienteSinNit) {
      return consulta(selectSinNit);
    }

    try {
      return await consulta(selectConVehiculo);
    } on PostgrestException catch (e) {
      if (!esColumnaNitDesconocida(e)) rethrow;

      clienteSinNit = true;
      return consulta(selectSinNit);
    }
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

  /// Actualiza solo el costo de una orden existente.
  ///
  /// Se usa para sincronizar el costo calculado desde las l?neas de servicio
  /// sin sobrescribir otros campos del formulario que puedan no estar guardados.
  Future<void> actualizarCosto(int id, double costo) async {
    await _ejecutar('actualizar el costo de la orden', () async {
      final filas = await _db
          .from('orden_de_trabajo')
          .update({'costo': costo})
          .eq('id', id)
          .select('id');
      if (filas.isEmpty) {
        throw const AppException(
          'La orden no existe o no tienes permiso para actualizarla.',
        );
      }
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
    // Cuando ya se sabe que las columnas no existen, se escribe sin ellas
    // desde el principio: reintentar con la misma operación volvería a fallar.
    if (!hayColumnasNuevas) {
      return operacion(_sinColumnasNuevas(datos));
    }

    try {
      return await operacion(datos);
    } on PostgrestException catch (e) {
      if (e.code != 'PGRST204') rethrow;

      hayColumnasNuevas = false;
      return operacion(_sinColumnasNuevas(datos));
    }
  }

  /// Copia de [datos] sin las columnas nuevas (`kilometraje`, `anticipo`).
  Map<String, dynamic> _sinColumnasNuevas(Map<String, dynamic> datos) {
    return Map<String, dynamic>.from(datos)
      ..removeWhere((clave, _) => _columnasNuevas.contains(clave));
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
