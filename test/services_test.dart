import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:taller_mecanico/services/cliente_service.dart';
import 'package:taller_mecanico/services/orden_de_trabajo_service.dart';

/// Pruebas de la degradación segura: el código de error de PostgREST decide
/// si la app reintenta la operación sin la columna nueva.
///
/// Si PostgREST cambia esos códigos, estas pruebas fallan y avisan de que hay
/// que revisar los fallbacks de `ClienteService` y `OrdenDeTrabajoService`.
void main() {
  PostgrestException error(String? code) =>
      PostgrestException(message: 'error de prueba', code: code);

  group('ClienteService', () {
    test('PGRST204 activa el reintento sin la columna nit', () {
      // Es el código que devuelve PostgREST cuando el payload incluye una
      // columna que su caché de esquema todavía no conoce.
      expect(
        ClienteService.esColumnaNitDesconocida(error('PGRST204')),
        isTrue,
      );
    });

    test('otros códigos no activan el reintento', () {
      expect(
        ClienteService.esColumnaNitDesconocida(error('42703')),
        isFalse,
        reason: '42703 es el error de un SELECT, no de una escritura',
      );
      expect(
        ClienteService.esColumnaNitDesconocida(error('42501')),
        isFalse,
        reason: '42501 es un problema de permisos: hay que avisar al usuario',
      );
      expect(
        ClienteService.esColumnaNitDesconocida(error('PGRST116')),
        isFalse,
      );
      expect(ClienteService.esColumnaNitDesconocida(error(null)), isFalse);
    });
  });

  group('OrdenDeTrabajoService', () {
    test('42703 activa el reintento con el select de respaldo', () {
      // Es el código que devuelve PostgreSQL al resolver la columna `nit` del
      // join con `Cliente`.
      expect(
        OrdenDeTrabajoService.esColumnaNitDesconocida(error('42703')),
        isTrue,
      );
    });

    test('PGRST204 también activa el reintento', () {
      expect(
        OrdenDeTrabajoService.esColumnaNitDesconocida(error('PGRST204')),
        isTrue,
      );
    });

    test('otros códigos no activan el reintento', () {
      expect(
        OrdenDeTrabajoService.esColumnaNitDesconocida(error('42501')),
        isFalse,
        reason: '42501 es un problema de permisos: hay que avisar al usuario',
      );
      expect(
        OrdenDeTrabajoService.esColumnaNitDesconocida(error('PGRST116')),
        isFalse,
      );
      expect(OrdenDeTrabajoService.esColumnaNitDesconocida(error(null)), isFalse);
    });
  });
}
