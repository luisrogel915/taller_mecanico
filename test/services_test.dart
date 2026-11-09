import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:taller_mecanico/core/sesion.dart';
import 'package:taller_mecanico/services/almacenamiento_service.dart';
import 'package:taller_mecanico/services/cliente_service.dart';
import 'package:taller_mecanico/services/orden_de_trabajo_service.dart';
import 'package:taller_mecanico/services/vehiculo_service.dart';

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

    test('el join pide teléfono, correo y dirección del cliente', () {
      // Sin estas columnas el recibo en PDF muestra "No disponible": el
      // formulario y el guardado no tienen la culpa.
      for (final select in [
        OrdenDeTrabajoService.selectConVehiculo,
        OrdenDeTrabajoService.selectSinNit,
      ]) {
        expect(select, contains('telefono'));
        expect(select, contains('correo'));
        expect(select, contains('direccion'));
      }
    });

    test('solo el select completo pide el NIT', () {
      expect(OrdenDeTrabajoService.selectConVehiculo, contains('nit'));
      expect(OrdenDeTrabajoService.selectSinNit, isNot(contains('nit')));
    });
  });

  group('VehiculoService', () {
    test('el join del vehículo pide el contacto del cliente', () {
      final select = VehiculoService.selectConCliente;
      expect(select, contains('telefono'));
      expect(select, contains('correo'));
      expect(select, contains('direccion'));
    });
  });

  group('Mensajes de error de los servicios', () {
    test('42501 pide revisar las políticas de seguridad', () {
      // Es el rechazo de una política RLS con la sesión activa. El mensaje no
      // debe hablar de sesión expirada: el usuario sigue dentro de la app.
      for (final servicio in [
        ClienteService.mensajeDeError(error('42501'), 'guardar el cliente'),
        VehiculoService.mensajeDeError(error('42501'), 'guardar el vehículo'),
        OrdenDeTrabajoService.mensajeDeError(error('42501'), 'guardar la orden'),
      ]) {
        expect(servicio, mensajeSinPermiso);
      }
    });

    test('una clave duplicada se explica sin hablar de sesión', () {
      expect(
        ClienteService.mensajeDeError(error('23505'), 'guardar el cliente'),
        contains('Ya existe'),
      );
      expect(
        VehiculoService.mensajeDeError(error('23505'), 'guardar el vehículo'),
        contains('Ya existe'),
      );
      expect(
        OrdenDeTrabajoService.mensajeDeError(error('23505'), 'guardar la orden'),
        contains('Ya existe'),
      );
    });

    test('un error desconocido incluye la acción y el mensaje original', () {
      final mensaje = ClienteService.mensajeDeError(
        error('XX000'),
        'leer los clientes',
      );

      expect(mensaje, contains('No se pudo leer los clientes'));
      expect(mensaje, contains('error de prueba'));
    });

    test('Storage distingue sesión, permisos y bucket inexistente', () {
      expect(
        AlmacenamientoService.mensajeDeError(
          const StorageException('no autorizado', statusCode: '401'),
        ),
        contains('sesión'),
      );
      expect(
        AlmacenamientoService.mensajeDeError(
          const StorageException('denegado', statusCode: '403'),
        ),
        mensajeSinPermiso,
      );
      expect(
        AlmacenamientoService.mensajeDeError(
          const StorageException('no existe', statusCode: '404'),
        ),
        contains('bucket'),
      );
    });
  });
}
