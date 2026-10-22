import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:taller_mecanico/core/app_exception.dart';
import 'package:taller_mecanico/models/cliente.dart';
import 'package:taller_mecanico/models/estado_orden.dart';
import 'package:taller_mecanico/models/orden_de_trabajo.dart';
import 'package:taller_mecanico/models/vehiculo.dart';
import 'package:taller_mecanico/services/cliente_service.dart';
import 'package:taller_mecanico/services/orden_de_trabajo_service.dart';
import 'package:taller_mecanico/services/vehiculo_service.dart';

/// Pruebas de humo contra la base de datos real de Supabase.
///
/// No se ejecutan por defecto porque dependen de la red. Para lanzarlas:
///
/// ```powershell
/// $env:SUPABASE_LIVE = "1"
/// $env:SUPABASE_URL = "https://<tu-proyecto>.supabase.co"
/// $env:SUPABASE_ANON_KEY = "<anon key>"
/// flutter test test/supabase_live_test.dart
/// ```
///
/// Comprueban que los nombres de tabla, los joins embebidos y el orden usado
/// por los servicios funcionan contra el esquema real, y que el CRUD completo
/// (alta, lectura con joins, actualización y baja) fluye sin errores.
void main() {
  final url = Platform.environment['SUPABASE_URL'] ?? '';
  final anonKey = Platform.environment['SUPABASE_ANON_KEY'] ?? '';
  final habilitado = Platform.environment['SUPABASE_LIVE'] == '1';

  final motivo = !habilitado
      ? 'Define SUPABASE_LIVE=1 para ejecutar la prueba contra Supabase'
      : (url.isEmpty || anonKey.isEmpty
          ? 'Faltan SUPABASE_URL o SUPABASE_ANON_KEY'
          : null);

  group('Servicios contra Supabase real', () {
    late SupabaseClient client;

    setUp(() {
      client = SupabaseClient(url, anonKey);
    });

    test('la tabla "Cliente" responde a un SELECT', () async {
      final clientes = await ClienteService(client: client).obtenerClientes();

      expect(clientes, isA<List<Cliente>>());
      for (final cliente in clientes) {
        expect(cliente.id, isNotNull);
      }
    });

    test('la tabla "vehiculos" responde con el join a "Cliente"', () async {
      final vehiculos =
          await VehiculoService(client: client).obtenerVehiculos();

      expect(vehiculos, isA<List<Vehiculo>>());
      for (final vehiculo in vehiculos) {
        expect(vehiculo.id, isNotNull);
        expect(vehiculo.clienteId, isNotNull);
      }
    });

    test('la tabla "orden_de_trabajo" responde con el join anidado', () async {
      final ordenes =
          await OrdenDeTrabajoService(client: client).obtenerOrdenes();

      expect(ordenes, isA<List<OrdenDeTrabajo>>());
      for (final orden in ordenes) {
        expect(orden.id, isNotNull);
        expect(orden.estado, isNotNull);
      }
    });
  }, skip: motivo);

  group('Flujo completo contra Supabase real', () {
    late SupabaseClient client;
    late ClienteService clientes;
    late VehiculoService vehiculos;
    late OrdenDeTrabajoService ordenes;

    // Ids creados por la prueba, para poder limpiar aunque algo falle.
    int? clienteId;
    int? vehiculoId;
    int? ordenId;

    // Marca única para identificar (y limpiar) las filas de esta prueba.
    final marca = 'E2E-${DateTime.now().millisecondsSinceEpoch}';

    setUp(() {
      client = SupabaseClient(url, anonKey);
      clientes = ClienteService(client: client);
      vehiculos = VehiculoService(client: client);
      ordenes = OrdenDeTrabajoService(client: client);
    });

    tearDown(() async {
      // Limpieza: en orden inverso por las claves foráneas.
      try {
        if (ordenId != null) await ordenes.eliminarOrden(ordenId!);
      } catch (_) {/* la orden puede no existir */}

      try {
        if (vehiculoId != null) await vehiculos.eliminarVehiculo(vehiculoId!);
      } catch (_) {/* el vehículo puede no existir */}

      try {
        if (clienteId != null) await clientes.eliminarCliente(clienteId!);
      } catch (_) {/* el cliente puede no existir */}
    });

    test('alta, lectura con joins, actualización y baja', () async {
      // ── 1. ALTA del cliente ──────────────────────────────────────────────
      final cliente = await clientes.guardarCliente(
        Cliente(
          nombre: 'Ana',
          apellido: 'Prueba $marca',
          telefono: '3001234567',
          correo: 'ana.$marca@correo.com',
          direccion: 'Calle 1 #2-3',
          nit: '9001234567',
        ),
      );

      expect(cliente.id, isNotNull, reason: 'La secuencia debe asignar el id');
      clienteId = cliente.id;
      expect(cliente.nombre, 'Ana');
      expect(cliente.apellido, contains(marca));

      // El NIT solo llega a la base de datos si ya se aplicó el bloque 5 del
      // esquema. Mientras no se aplique, el servicio lo omite y el cliente se
      // guarda igual.
      if (clientes.hayColumnaNit) {
        expect(cliente.nit, '9001234567');
      } else {
        expect(cliente.nit, 'C/F');
      }

      // Los ids se copian a variables locales: `id` es un campo público y no
      // se promociona a no-null en un `final int?`.
      final idCliente = cliente.id!;

      // ── 2. ALTA del vehículo (join con cliente) ─────────────────────────
      final vehiculo = await vehiculos.guardarVehiculo(
        Vehiculo(
          clienteId: idCliente,
          modelo: 'Corolla',
          marca: 'Toyota',
          anio: 2019,
          placa: 'TEST-$marca',
        ),
      );

      expect(vehiculo.id, isNotNull);
      vehiculoId = vehiculo.id;
      expect(vehiculo.clienteId, idCliente);
      expect(vehiculo.anio, 2019, reason: 'La columna "año" debe ida y vuelta');

      final idVehiculo = vehiculo.id!;

      // ── 3. ALTA de la orden (enum + numeric + fechas) ───────────────────
      final orden = await ordenes.guardarOrden(
        OrdenDeTrabajo(
          vehiculoId: idVehiculo,
          fechaDeIngreso: DateTime(2026, 3, 14),
          estado: EstadoOrden.enProceso,
          costo: 450000.567,
          anticipo: 100000,
          kilometraje: 45000,
          fechaDeEntrega: DateTime(2026, 3, 20),
          descripcionDelCaso: 'Cambio de frenos $marca',
        ),
      );

      expect(orden.id, isNotNull);
      ordenId = orden.id;
      expect(orden.estado, EstadoOrden.enProceso);
      expect(
        orden.costo,
        closeTo(450000.567, 0.001),
        reason: 'La columna numeric no debe perder decimales',
      );
      expect(orden.fechaDeIngreso, DateTime(2026, 3, 14));
      expect(orden.fechaDeEntrega, DateTime(2026, 3, 20));

      // El kilometraje y el anticipo solo llegan a la base de datos si ya se
      // aplicó el bloque 4 del esquema. Mientras no se aplique, el servicio
      // los omite y la orden se guarda igual.
      if (ordenes.hayColumnasNuevas) {
        expect(orden.anticipo, closeTo(100000, 0.001));
        expect(orden.kilometraje, 45000);
        expect(orden.saldoPendiente, closeTo(350000.567, 0.001));
      }

      final idOrden = orden.id!;

      // ── 4. LECTURA con joins embebidos ─────────────────────────────────
      final clientesLeidos = await clientes.obtenerClientes();
      final clienteLeido =
          clientesLeidos.firstWhere((c) => c.id == idCliente);
      expect(clienteLeido.correo, 'ana.$marca@correo.com');

      if (clientes.hayColumnaNit) {
        expect(clienteLeido.nit, '9001234567');
      } else {
        expect(
          clienteLeido.nit,
          'C/F',
          reason: 'Sin la columna `nit` el cliente se lee como C/F',
        );
      }

      final vehiculosLeidos = await vehiculos.obtenerVehiculos();
      final vehiculoLeido =
          vehiculosLeidos.firstWhere((v) => v.id == idVehiculo);
      expect(vehiculoLeido.anio, 2019);
      expect(
        vehiculoLeido.cliente,
        isNotNull,
        reason: 'El join "Cliente" debe venir embebido en el vehículo',
      );
      expect(vehiculoLeido.cliente!.id, idCliente);
      expect(vehiculoLeido.cliente!.nombre, 'Ana');

      final ordenesLeidas = await ordenes.obtenerOrdenes();
      final ordenLeida = ordenesLeidas.firstWhere((o) => o.id == idOrden);
      expect(ordenLeida.estado, EstadoOrden.enProceso);
      expect(
        ordenLeida.vehiculo,
        isNotNull,
        reason: 'El join "vehiculos" debe venir embebido en la orden',
      );
      expect(ordenLeida.vehiculo!.placa, 'TEST-$marca');
      expect(
        ordenLeida.vehiculo!.cliente,
        isNotNull,
        reason: 'El join anidado "vehiculos->Cliente" debe venir embebido',
      );
      expect(ordenLeida.vehiculo!.cliente!.id, idCliente);

      // El NIT llega por el join anidado solo si la columna existe en
      // `Cliente`; si no, el servicio repite la consulta sin ella.
      expect(
        ordenLeida.vehiculo!.cliente!.nit,
        ordenes.clienteSinNit ? 'C/F' : '9001234567',
      );

      if (ordenes.hayColumnasNuevas) {
        expect(ordenLeida.anticipo, closeTo(100000, 0.001));
        expect(ordenLeida.kilometraje, 45000);
      }

      // Filtros por clave foránea.
      final porCliente = await vehiculos.obtenerVehiculosPorCliente(idCliente);
      expect(porCliente.map((v) => v.id), contains(idVehiculo));

      final porVehiculo = await ordenes.obtenerOrdenesPorVehiculo(idVehiculo);
      expect(porVehiculo.map((o) => o.id), contains(idOrden));

      // ── 5. ACTUALIZACIÓN ───────────────────────────────────────────────
      final clienteActualizado = await clientes.actualizarCliente(
        cliente.copyWith(nombre: 'Ana María', telefono: '3009999999'),
      );
      expect(clienteActualizado.nombre, 'Ana María');
      expect(clienteActualizado.telefono, '3009999999');

      final vehiculoActualizado = await vehiculos.actualizarVehiculo(
        vehiculo.copyWith(modelo: 'Camry', anio: 2021),
      );
      expect(vehiculoActualizado.modelo, 'Camry');
      expect(vehiculoActualizado.anio, 2021);

      final ordenActualizada = await ordenes.actualizarOrden(
        orden.copyWith(estado: EstadoOrden.entregado, costo: 480000),
      );
      expect(ordenActualizada.estado, EstadoOrden.entregado);
      expect(ordenActualizada.costo, closeTo(480000, 0.001));

      // ── 6. BAJA en orden inverso ───────────────────────────────────────
      await ordenes.eliminarOrden(idOrden);
      ordenId = null;
      expect(await ordenes.obtenerOrdenPorId(idOrden), isNull);

      await vehiculos.eliminarVehiculo(idVehiculo);
      vehiculoId = null;
      expect(await vehiculos.obtenerVehiculoPorId(idVehiculo), isNull);

      await clientes.eliminarCliente(idCliente);
      clienteId = null;
      expect(await clientes.obtenerClientePorId(idCliente), isNull);
    });

    test('eliminar un registro inexistente avisa en vez de fingir que borró',
        () async {
      await expectLater(
        clientes.eliminarCliente(999999999),
        throwsA(
          isA<AppException>().having(
            (e) => e.mensaje,
            'mensaje',
            contains('no existe'),
          ),
        ),
      );
    });
  }, skip: motivo);
}
