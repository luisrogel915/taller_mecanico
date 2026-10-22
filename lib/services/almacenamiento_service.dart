import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/app_exception.dart';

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
      throw AppException(
        _mensajeDeError(e),
        codigo: e.statusCode,
        detalle: e.message,
      );
    } catch (e) {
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
  Future<void> eliminarFoto(String urlPublica) async {
    final ruta = rutaEnBucket(urlPublica);
    if (ruta == null) return;
    try {
      await _db.storage.from(bucket).remove([ruta]);
    } catch (_) {
      // Sin efecto: el archivo huérfano no afecta al funcionamiento.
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
    if (codigo == '401' || codigo == '403') {
      return 'No tienes permisos para subir archivos. Revisa las políticas '
          'RLS de storage.objects en Supabase.';
    }
    return 'No se pudo subir la foto del vehículo. ${e.message}';
  }
}
