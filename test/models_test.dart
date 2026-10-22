import 'package:flutter_test/flutter_test.dart';
import 'package:taller_mecanico/models/cliente.dart';
import 'package:taller_mecanico/models/estado_orden.dart';
import 'package:taller_mecanico/models/orden_de_trabajo.dart';
import 'package:taller_mecanico/models/vehiculo.dart';

void main() {
  group('Cliente', () {
    test('fromMap lee la columna real "correo" (no "email")', () {
      final cliente = Cliente.fromMap({
        'id': 7,
        'nombre': 'Ana',
        'apellido': 'Ruiz',
        'telefono': '3001234567',
        'correo': 'ana@correo.com',
        'direccion': 'Calle 1 #2-3',
      });

      expect(cliente.id, 7);
      expect(cliente.nombre, 'Ana');
      expect(cliente.apellido, 'Ruiz');
      expect(cliente.telefono, '3001234567');
      expect(cliente.correo, 'ana@correo.com');
      expect(cliente.direccion, 'Calle 1 #2-3');
      expect(cliente.nombreCompleto, 'Ana Ruiz');
    });

    test('toMap omite "id" cuando es null para que use la secuencia', () {
      final cliente = Cliente(
        nombre: 'Ana',
        apellido: 'Ruiz',
        telefono: '3001234567',
      );

      final mapa = cliente.toMap();

      expect(mapa.containsKey('id'), isFalse,
          reason: 'Enviar id: null viola el NOT NULL en vez de autogenerarse');
      expect(mapa['nombre'], 'Ana');
      expect(mapa['correo'], isNull);
    });

    test('toMap incluye "id" cuando el registro ya existe', () {
      final cliente = Cliente(
        id: 12,
        nombre: 'Ana',
        apellido: 'Ruiz',
        telefono: '3001234567',
      );

      expect(cliente.toMap()['id'], 12);
    });

    test('copyWith solo reemplaza los campos indicados', () {
      final original = Cliente(
        id: 1,
        nombre: 'Ana',
        apellido: 'Ruiz',
        telefono: '3001234567',
        correo: 'ana@correo.com',
      );

      final copia = original.copyWith(nombre: 'Ana María');

      expect(copia.nombre, 'Ana María');
      expect(copia.apellido, 'Ruiz');
      expect(copia.id, 1);
      expect(copia.correo, 'ana@correo.com');
    });

    test('fromMap tolera una fila con valores nulos', () {
      final cliente = Cliente.fromMap({
        'id': null,
        'nombre': 'Ana',
        'apellido': 'Ruiz',
        'telefono': '3001234567',
        'correo': null,
        'direccion': null,
      });

      expect(cliente.id, isNull);
      expect(cliente.correo, isNull);
      expect(cliente.direccion, isNull);
    });

    test('fromMap lee el nit', () {
      final cliente = Cliente.fromMap({
        'id': 7,
        'nombre': 'Ana',
        'apellido': 'Ruiz',
        'telefono': '3001234567',
        'nit': '9001234567',
      });

      expect(cliente.nit, '9001234567');
    });

    test('fromMap usa C/F cuando la columna nit no viene o viene vacía', () {
      final sinColumna = Cliente.fromMap({
        'id': 7,
        'nombre': 'Ana',
        'apellido': 'Ruiz',
        'telefono': '3001234567',
      });
      final vacia = Cliente.fromMap({
        'id': 8,
        'nombre': 'Luis',
        'apellido': 'Paz',
        'telefono': '3001234567',
        'nit': '   ',
      });

      expect(sinColumna.nit, 'C/F');
      expect(vacia.nit, 'C/F');
    });

    test('el nit por defecto es C/F', () {
      final cliente = Cliente(
        nombre: 'Ana',
        apellido: 'Ruiz',
        telefono: '3001234567',
      );

      expect(cliente.nit, 'C/F');
      expect(Cliente.nitPorDefecto, 'C/F');
      expect(cliente.toMap()['nit'], 'C/F');
    });

    test('toMap envía el nit', () {
      final cliente = Cliente(
        nombre: 'Ana',
        apellido: 'Ruiz',
        telefono: '3001234567',
        nit: '9001234567',
      );

      expect(cliente.toMap()['nit'], '9001234567');
    });

    test('copyWith reemplaza el nit', () {
      final original = Cliente(
        id: 1,
        nombre: 'Ana',
        apellido: 'Ruiz',
        telefono: '3001234567',
        nit: '9001234567',
      );

      final copia = original.copyWith(nit: '8001234567');

      expect(copia.nit, '8001234567');
      expect(copia.nombre, 'Ana');
      expect(original.nit, '9001234567');
    });
  });

  group('Vehiculo', () {
    test('fromMap lee la columna "año" con eñe', () {
      final vehiculo = Vehiculo.fromMap({
        'id': 3,
        'cliente_id': 9,
        'modelo': 'Corolla',
        'marca': 'Toyota',
        'año': 2019,
        'placa': 'ABC123',
      });

      expect(vehiculo.id, 3);
      expect(vehiculo.clienteId, 9);
      expect(vehiculo.anio, 2019);
      expect(vehiculo.placa, 'ABC123');
      expect(vehiculo.descripcion, 'Toyota Corolla · ABC123');
    });

    test('fromMap toma el cliente del join embebido "Cliente"', () {
      final vehiculo = Vehiculo.fromMap({
        'id': 3,
        'cliente_id': 9,
        'modelo': 'Corolla',
        'marca': 'Toyota',
        'año': 2019,
        'placa': 'ABC123',
        'Cliente': {
          'id': 9,
          'nombre': 'Ana',
          'apellido': 'Ruiz',
          'telefono': '3001234567',
        },
      });

      expect(vehiculo.cliente, isNotNull);
      expect(vehiculo.cliente!.id, 9);
      expect(vehiculo.cliente!.nombreCompleto, 'Ana Ruiz');
    });

    test('fromMap funciona sin join (cliente queda null)', () {
      final vehiculo = Vehiculo.fromMap({
        'id': 3,
        'cliente_id': 9,
        'modelo': 'Corolla',
        'marca': 'Toyota',
        'año': 2019,
        'placa': 'ABC123',
      });

      expect(vehiculo.cliente, isNull);
    });

    test('toMap omite "id" cuando es null', () {
      final vehiculo = Vehiculo(
        clienteId: 9,
        modelo: 'Corolla',
        marca: 'Toyota',
        anio: 2019,
        placa: 'ABC123',
      );

      expect(vehiculo.toMap().containsKey('id'), isFalse);
      expect(vehiculo.toMap()['año'], 2019);
      expect(vehiculo.toMap()['cliente_id'], 9);
    });
  });

  group('EstadoOrden', () {
    test('mapea exactamente los valores del enum de PostgreSQL', () {
      expect(EstadoOrden.pendiente.toPostgres(), 'pendiente');
      expect(EstadoOrden.enProceso.toPostgres(), 'en_proceso');
      expect(EstadoOrden.entregado.toPostgres(), 'entregado');
    });

    test('fromPostgres reconoce los tres valores válidos', () {
      expect(EstadoOrden.fromPostgres('pendiente'), EstadoOrden.pendiente);
      expect(EstadoOrden.fromPostgres('en_proceso'), EstadoOrden.enProceso);
      expect(EstadoOrden.fromPostgres('entregado'), EstadoOrden.entregado);
    });

    test('fromPostgres devuelve null para un valor desconocido', () {
      expect(EstadoOrden.fromPostgres('en_revision'), isNull);
      expect(EstadoOrden.fromPostgres(null), isNull);
    });
  });

  group('OrdenDeTrabajo', () {
    test('fromMap lee el estado como enum y las fechas como date', () {
      final orden = OrdenDeTrabajo.fromMap({
        'id': 5,
        'vehiculo_id': 3,
        'fecha_de_ingreso': '2026-03-14',
        'estado': 'en_proceso',
        'costo': 450000.50,
        'fecha_de_entrega': '2026-03-20',
        'descripcion_del_caso': 'Cambio de frenos',
      });

      expect(orden.id, 5);
      expect(orden.vehiculoId, 3);
      expect(orden.estado, EstadoOrden.enProceso);
      expect(orden.fechaDeIngreso, DateTime(2026, 3, 14));
      expect(orden.fechaDeEntrega, DateTime(2026, 3, 20));
      expect(orden.costo, 450000.50);
      expect(orden.descripcionDelCaso, 'Cambio de frenos');
    });

    test('fromMap acepta "costo" numérico devuelto como texto', () {
      final orden = OrdenDeTrabajo.fromMap({
        'id': 5,
        'vehiculo_id': 3,
        'fecha_de_ingreso': '2026-03-14',
        'estado': 'pendiente',
        'costo': '450000.50',
      });

      expect(orden.costo, 450000.50);
    });

    test('fromMap toma el vehículo y su cliente del join anidado', () {
      final orden = OrdenDeTrabajo.fromMap({
        'id': 5,
        'vehiculo_id': 3,
        'fecha_de_ingreso': '2026-03-14',
        'estado': 'pendiente',
        'costo': 100,
        'vehiculos': {
          'id': 3,
          'cliente_id': 9,
          'modelo': 'Corolla',
          'marca': 'Toyota',
          'año': 2019,
          'placa': 'ABC123',
          'Cliente': {
            'id': 9,
            'nombre': 'Ana',
            'apellido': 'Ruiz',
            'telefono': '3001234567',
          },
        },
      });

      expect(orden.vehiculo, isNotNull);
      expect(orden.vehiculo!.placa, 'ABC123');
      expect(orden.vehiculo!.cliente!.nombreCompleto, 'Ana Ruiz');
    });

    test('toMap formatea las fechas como YYYY-MM-DD y omite id null', () {
      final orden = OrdenDeTrabajo(
        vehiculoId: 3,
        fechaDeIngreso: DateTime(2026, 3, 14),
        estado: EstadoOrden.enProceso,
        costo: 450000.5,
        fechaDeEntrega: DateTime(2026, 3, 20),
        descripcionDelCaso: 'Cambio de frenos',
      );

      final mapa = orden.toMap();

      expect(mapa.containsKey('id'), isFalse);
      expect(mapa['fecha_de_ingreso'], '2026-03-14');
      expect(mapa['fecha_de_entrega'], '2026-03-20');
      expect(mapa['estado'], 'en_proceso');
      expect(mapa['vehiculo_id'], 3);
    });

    test('toMap deja fecha_de_entrega en null cuando no hay entrega', () {
      final orden = OrdenDeTrabajo(
        vehiculoId: 3,
        fechaDeIngreso: DateTime(2026, 3, 14),
        estado: EstadoOrden.pendiente,
        costo: 0,
      );

      expect(orden.toMap()['fecha_de_entrega'], isNull);
    });

    test('conserva una fecha_de_ingreso nula en vez de poner la de hoy', () {
      final orden = OrdenDeTrabajo.fromMap({
        'id': 5,
        'vehiculo_id': 3,
        'fecha_de_ingreso': null,
        'estado': 'pendiente',
        'costo': 0,
      });

      expect(orden.fechaDeIngreso, isNull);
      expect(
        orden.toMap()['fecha_de_ingreso'],
        isNull,
        reason: 'Guardar una orden sin fecha no debe inventar la fecha de hoy',
      );
    });

    test('fromMap lee kilometraje y anticipo', () {
      final orden = OrdenDeTrabajo.fromMap({
        'id': 9,
        'vehiculo_id': 3,
        'fecha_de_ingreso': '2026-03-14',
        'estado': 'en_proceso',
        'costo': 450000.0,
        'anticipo': 100000.0,
        'kilometraje': 45000,
      });

      expect(orden.kilometraje, 45000);
      expect(orden.anticipo, 100000.0);
      expect(orden.saldoPendiente, 350000.0);
    });

    test('fromMap sin las columnas nuevas usa anticipo 0 y sin kilometraje', () {
      final orden = OrdenDeTrabajo.fromMap({
        'id': 10,
        'vehiculo_id': 3,
        'fecha_de_ingreso': '2026-03-14',
        'estado': 'pendiente',
        'costo': 250000.0,
      });

      expect(orden.anticipo, 0);
      expect(orden.kilometraje, isNull);
      expect(
        orden.saldoPendiente,
        250000.0,
        reason: 'Sin anticipo, el saldo pendiente es el costo completo',
      );
    });

    test('toMap envía kilometraje y anticipo', () {
      final orden = OrdenDeTrabajo(
        vehiculoId: 3,
        fechaDeIngreso: DateTime(2026, 3, 14),
        estado: EstadoOrden.pendiente,
        costo: 450000,
        anticipo: 100000,
        kilometraje: 45000,
      );

      final mapa = orden.toMap();

      expect(mapa['anticipo'], 100000.0);
      expect(mapa['kilometraje'], 45000);
    });

    test('toMap no envía saldo_pendiente porque es columna generada', () {
      final orden = OrdenDeTrabajo(
        vehiculoId: 3,
        fechaDeIngreso: DateTime(2026, 3, 14),
        estado: EstadoOrden.pendiente,
        costo: 450000,
        anticipo: 100000,
      );

      expect(
        orden.toMap().containsKey('saldo_pendiente'),
        isFalse,
        reason: 'PostgreSQL rechaza las escrituras en columnas generadas',
      );
    });

    test('saldoPendiente es el costo menos el anticipo', () {
      final orden = OrdenDeTrabajo(
        vehiculoId: 3,
        fechaDeIngreso: DateTime(2026, 3, 14),
        estado: EstadoOrden.pendiente,
        costo: 450000,
        anticipo: 100000,
      );

      expect(orden.saldoPendiente, 350000.0);
    });

    test('saldoPendiente queda en negativo si el anticipo supera el costo', () {
      final orden = OrdenDeTrabajo(
        vehiculoId: 3,
        fechaDeIngreso: DateTime(2026, 3, 14),
        estado: EstadoOrden.pendiente,
        costo: 1000,
        anticipo: 1500,
      );

      expect(orden.saldoPendiente, -500.0);
    });

    test('copyWith conserva y reemplaza kilometraje y anticipo', () {
      final orden = OrdenDeTrabajo(
        vehiculoId: 3,
        fechaDeIngreso: DateTime(2026, 3, 14),
        estado: EstadoOrden.pendiente,
        costo: 450000,
        anticipo: 100000,
        kilometraje: 45000,
      );

      final copia = orden.copyWith(anticipo: 150000);

      expect(copia.anticipo, 150000.0);
      expect(copia.kilometraje, 45000);
      expect(copia.saldoPendiente, 300000.0);
    });
  });
}
