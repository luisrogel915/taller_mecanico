import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/app_exception.dart';
import '../core/sesion.dart';

/// Abstracción de la autenticación con Supabase Auth.
///
/// La interfaz existe para que la app se pueda probar sin inicializar Supabase
/// ni hacer peticiones de red, igual que [VozService] o [ImpresorService].
abstract class AuthService {
  /// `true` si hay una sesión iniciada y vigente.
  bool get haySesion;

  /// Correo del usuario con sesión iniciada, o `null` si no hay sesión.
  String? get correo;

  /// Emite `true` al iniciar sesión y `false` al cerrarla o expirar.
  ///
  /// Es una traducción de `onAuthStateChange`: la app solo necesita saber si
  /// hay sesión, no los detalles del token.
  Stream<bool> get cambiosDeSesion;

  /// Inicia sesión con correo y contraseña.
  ///
  /// Lanza [AppException] con un mensaje en español si las credenciales son
  /// incorrectas, el correo no está confirmado o falla la conexión.
  Future<void> iniciarSesion({
    required String correo,
    required String contrasena,
  });

  /// Cierra la sesión actual.
  Future<void> cerrarSesion();
}

/// Implementación real contra Supabase Auth.
class SupabaseAuthService implements AuthService {
  SupabaseAuthService({SupabaseClient? client}) : _client = client;

  /// Cliente de Supabase inyectado, si lo hay.
  ///
  /// Se resuelve de forma diferida para no exigir que Supabase esté
  /// inicializado al construir el servicio (por ejemplo, en pruebas).
  final SupabaseClient? _client;

  SupabaseClient get _db => _client ?? Supabase.instance.client;

  @override
  bool get haySesion => _db.auth.currentSession != null;

  @override
  String? get correo => _db.auth.currentUser?.email;

  @override
  Stream<bool> get cambiosDeSesion => _db.auth.onAuthStateChange.map((estado) {
        // El SDK cierra la sesión por su cuenta cuando el refresh token ya no
        // sirve. Se avisa para que el login explique por qué se salió; un
        // cierre voluntario (SignOutReason.userInitiated) no avisa.
        if (estado.event == AuthChangeEvent.signedOut &&
            (estado.signOutReason == SignOutReason.sessionExpired ||
                estado.signOutReason == SignOutReason.sessionMissing)) {
          AvisoSesion.instancia.notificar();
        }
        return estado.session != null;
      }).distinct();

  @override
  Future<void> iniciarSesion({
    required String correo,
    required String contrasena,
  }) async {
    try {
      await _db.auth.signInWithPassword(
        email: correo.trim(),
        password: contrasena,
      );
    } on AuthException catch (e) {
      throw AppException(
        mensajeDeError(e),
        codigo: e.statusCode,
        detalle: e.message,
      );
    } catch (e) {
      throw AppException(
        'No se pudo iniciar sesión. Inténtalo de nuevo.',
        detalle: e.toString(),
      );
    }
  }

  @override
  Future<void> cerrarSesion() async {
    try {
      await _db.auth.signOut();
    } on AuthException catch (e) {
      throw AppException(
        e is AuthRetryableFetchException
            ? 'No se pudo cerrar la sesión. Revisa tu conexión a internet.'
            : 'No se pudo cerrar la sesión.',
        codigo: e.statusCode,
        detalle: e.message,
      );
    } catch (e) {
      throw AppException(
        'No se pudo cerrar la sesión.',
        detalle: e.toString(),
      );
    }
  }

  /// Traduce un error de Supabase Auth a un mensaje en español.
  ///
  /// No distingue entre "el correo no existe" y "la contraseña es incorrecta":
  /// decir cuál de los dos falla facilitaría enumerar cuentas.
  static String mensajeDeError(AuthException e) {
    final codigo = e.code?.toLowerCase() ?? '';
    final mensaje = e.message.toLowerCase();

    if (e is AuthRetryableFetchException) {
      return 'No se pudo conectar con el servidor. Revisa tu conexión a '
          'internet.';
    }
    if (codigo == 'invalid_credentials' ||
        codigo == 'user_not_found' ||
        mensaje.contains('invalid login credentials')) {
      return 'Correo o contraseña incorrectos.';
    }
    if (codigo == 'email_not_confirmed' ||
        mensaje.contains('email not confirmed')) {
      return 'Debes confirmar tu correo antes de entrar. Revisa tu bandeja de '
          'entrada.';
    }
    if (codigo == 'too_many_requests' || e.statusCode == '429') {
      return 'Demasiados intentos fallidos. Espera un momento e inténtalo de '
          'nuevo.';
    }
    if (e.statusCode == '401' || e.statusCode == '403') {
      return 'Correo o contraseña incorrectos.';
    }
    if (e.statusCode == '500' || e.statusCode == '503') {
      return 'El servicio de autenticación no está disponible. Inténtalo más '
          'tarde.';
    }
    return 'No se pudo iniciar sesión. Inténtalo de nuevo.';
  }
}
