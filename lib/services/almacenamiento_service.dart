import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/app_exception.dart';
import '../core/sesion.dart';

/// Sube y borra archivos en Supabase Storage.
///
/// Se separa del [VehiculoService] porque Storage es un servicio distinto de
/// PostgREST: aunque los dos usen la misma clave `anon`, tienen sus propias
/// políticas RLS (`storage.objects`).
class AlmacenamientoService {
  AlmacenamientoService({SupabaseClient? client}) : _client = client;

  /// Cliente de Supabase inyectado, si lo hay.
  ///
  /// Se resuelve de forma diferida para no exigir que Supabase esté
  /// inicializado al construir el servicio (por ejemplo, en pruebas).
  final SupabaseClient? _client;

  SupabaseClient get _db => _client ?? Supabase.instance.client;

  /// `true` si en este momento hay una sesión iniciada.
  ///
  /// Storage responde `403` tanto si falta la política como si la petición fue
  /// anónima; con este dato se distingue un problema de permisos (no se cierra
  /// la sesión) de una sesión ausente (hay que volver al login).
  bool get _haySesion => _db.auth.currentSession != null;

  /// Bucket público donde se guardan las fotos de los vehículos.
  static const String bucket = 'fotos-vehiculos';

  /// Sube una imagen al bucket y devuelve su URL pública.
  ///
  /// El nombre del archivo se genera con la marca de tiempo para que dos
  /// fotos del mismo vehículo no se pisen entre sí.
  Future<String> subirFoto({
    required String nombreArchivo,
    required Uint8List datos,
    String contentType = 'image/jpeg',
  }) async {
    try {
      final ruta = 'vehiculos/$nombreArchivo';
      await _db.storage.from(bucket).uploadBinary(
            ruta,
            datos,
            fileOptions: FileOptions(contentType: contentType, upsert: false),
          );
      return _db.storage.from(bucket).getPublicUrl(ruta);
    } on StorageException catch (e) {
      avisarSiLaSesionNoSirve(e, haySesion: _haySesion);
      throw AppException(
        _mensajeDeError(e),
        codigo: e.statusCode,
        detalle: e.message,
      );
    } catch (e) {
      if (avisarSiLaSesionNoSirve(e, haySesion: _haySesion)) {
        throw AppException(mensajeSesionExpirada, detalle: e.toString());
      }
      throw AppException(
        'No se pudo subir la foto del vehículo.',
        detalle: e.toString(),
      );
    }
  }

  /// Elimina la foto almacenada en [urlPublica].
  ///
  /// Es una operación "best effort": si el archivo no se puede borrar no se
  /// avisa al usuario, porque un huérfano en el bucket no rompe la app.
  ///
  /// Lo que sí se avisa es un error de sesión: si el token dejó de servir, la
  /// app debe volver al login aunque el borrado se descarte.
  Future<void> eliminarFoto(String urlPublica) async {
    final ruta = rutaEnBucket(urlPublica);
    if (ruta == null) return;
    try {
      await _db.storage.from(bucket).remove([ruta]);
    } catch (e) {
      // Sin efecto sobre la UI: el archivo huérfano no afecta al
      // funcionamiento. Solo se propaga el aviso de sesión.
      avisarSiLaSesionNoSirve(e, haySesion: _haySesion);
    }
  }

  /// Extrae la ruta dentro del bucket a partir de la URL pública.
  ///
  /// Devuelve `null` si la URL no apunta al bucket de fotos.
  static String? rutaEnBucket(String urlPublica) {
    final marca = '/object/public/$bucket/';
    final indice = urlPublica.indexOf(marca);
    if (indice < 0) return null;
    final ruta = urlPublica.substring(indice + marca.length);
    return ruta.isEmpty ? null : ruta;
  }

  /// Traduce un error de Storage a un mensaje en español.
  static String _mensajeDeError(StorageException e) {
    final codigo = e.statusCode;
    if (codigo == '404') {
      return 'No se encontró el bucket "$bucket". Créalo en Supabase con el '
          'script de supabase/schema.sql.';
    }
    if (codigo == '400') {
      return 'El bucket "$bucket" no es público. Hazlo público en Supabase o '
          'ajusta sus políticas RLS.';
    }
    if (codigo == '401') {
      return 'Tu sesión ya no es válida. Vuelve a iniciar sesión.';
    }
    if (codigo == '403') {
      return mensajeSinPermiso;
    }
    return 'No se pudo subir la foto del vehículo. ${e.message}';
  }
}
