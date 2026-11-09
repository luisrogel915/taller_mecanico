import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:taller_mecanico/core/sesion.dart';

/// Pruebas de la regla que decide cuándo hay que volver al login.
///
/// La distinción importante es el `42501`:
///
///  * sin sesión → volver al login;
///  * con sesión → es una política RLS que niega la operación, no una sesión
///    vencida. Cerrar sesión aquí provocaría un bucle de login.
void main() {
  PostgrestException error(String? code) =>
      PostgrestException(message: 'error de prueba', code: code);

  group('esErrorDeSesion', () {
    test('PGRST301 es un error de sesión aunque haya sesión local', () {
      // Es lo que responde PostgREST cuando el JWT expiró o no es válido.
      expect(
        esErrorDeSesion(error('PGRST301'), haySesion: true),
        isTrue,
      );
      expect(
        esErrorDeSesion(error('PGRST301'), haySesion: false),
        isTrue,
      );
    });

    test('401 es un error de sesión', () {
      expect(esErrorDeSesion(error('401'), haySesion: true), isTrue);
    });

    test('42501 con sesión NO cierra la sesión', () {
      expect(
        esErrorDeSesion(error('42501'), haySesion: true),
        isFalse,
        reason: 'el usuario está dentro: el problema es la política RLS y '
            'cerrar sesión lo devolvería al mismo error',
      );
    });

    test('42501 sin sesión sí vuelve al login', () {
      expect(
        esErrorDeSesion(error('42501'), haySesion: false),
        isTrue,
        reason: 'la petición viajó como anon y no hay usuario dentro',
      );
    });

    test('un token que no se puede refrescar es un error de sesión', () {
      expect(
        esErrorDeSesion(
          const AuthException('Session expired.', code: 'session_expired'),
          haySesion: true,
        ),
        isTrue,
      );
      expect(
        esErrorDeSesion(
          const AuthException(
            'Invalid Refresh Token',
            code: 'refresh_token_not_found',
          ),
          haySesion: true,
        ),
        isTrue,
      );
      expect(
        esErrorDeSesion(
          const AuthException(
            'Refresh token already used',
            code: 'refresh_token_already_used',
          ),
          haySesion: true,
        ),
        isTrue,
      );
    });

    test('un fallo de red de Auth no cierra la sesión', () {
      expect(
        esErrorDeSesion(AuthRetryableFetchException(), haySesion: true),
        isFalse,
      );
    });

    test('Storage: 401 cierra la sesión y 403 solo sin sesión', () {
      expect(
        esErrorDeSesion(
          const StorageException('no autorizado', statusCode: '401'),
          haySesion: true,
        ),
        isTrue,
      );
      expect(
        esErrorDeSesion(
          const StorageException('denegado', statusCode: '403'),
          haySesion: true,
        ),
        isFalse,
        reason: 'con sesión es una política del bucket, no un token vencido',
      );
      expect(
        esErrorDeSesion(
          const StorageException('denegado', statusCode: '403'),
          haySesion: false,
        ),
        isTrue,
      );
    });

    test('los errores normales de la base de datos no son de sesión', () {
      for (final codigo in ['23505', '23502', 'PGRST204', 'PGRST116', null]) {
        expect(
          esErrorDeSesion(error(codigo), haySesion: true),
          isFalse,
          reason: 'el código $codigo no tiene que ver con la sesión',
        );
      }
      expect(esErrorDeSesion(StateError('otro'), haySesion: true), isFalse);
    });
  });

  group('avisarSiLaSesionNoSirve', () {
    test('avisa una sola vez cuando el error es de sesión', () {
      var avisos = 0;
      void escuchar() => avisos++;
      AvisoSesion.instancia.addListener(escuchar);
      addTearDown(() => AvisoSesion.instancia.removeListener(escuchar));

      final avisado = avisarSiLaSesionNoSirve(
        error('PGRST301'),
        haySesion: true,
      );

      expect(avisado, isTrue);
      expect(avisos, 1);
    });

    test('no avisa con un 42501 teniendo sesión', () {
      var avisos = 0;
      void escuchar() => avisos++;
      AvisoSesion.instancia.addListener(escuchar);
      addTearDown(() => AvisoSesion.instancia.removeListener(escuchar));

      final avisado = avisarSiLaSesionNoSirve(
        error('42501'),
        haySesion: true,
      );

      expect(avisado, isFalse);
      expect(avisos, 0);
    });
  });
}
