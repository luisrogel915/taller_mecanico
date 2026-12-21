import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taller_mecanico/core/app_exception.dart';
import 'package:taller_mecanico/core/busqueda.dart';
import 'package:taller_mecanico/core/lista_controller.dart';
import 'package:taller_mecanico/models/cliente.dart';
import 'package:taller_mecanico/models/estado_orden.dart';
import 'package:taller_mecanico/models/orden_de_trabajo.dart';
import 'package:taller_mecanico/models/orden_servicio.dart';
import 'package:taller_mecanico/models/taller_config.dart';
import 'package:taller_mecanico/models/vehiculo.dart';
import 'package:taller_mecanico/screens/clientes/cliente_form_screen.dart';
import 'package:taller_mecanico/screens/clientes/clientes_list_screen.dart';
import 'package:taller_mecanico/screens/ordenes/orden_form_screen.dart';
import 'package:taller_mecanico/screens/ordenes/ordenes_list_screen.dart';
import 'package:taller_mecanico/screens/vehiculos/vehiculo_form_screen.dart';
import 'package:taller_mecanico/screens/vehiculos/vehiculos_list_screen.dart';
import 'package:taller_mecanico/services/cliente_service.dart';
import 'package:taller_mecanico/services/impresor_service.dart';
import 'package:taller_mecanico/services/orden_de_trabajo_service.dart';
import 'package:taller_mecanico/services/orden_servicio_service.dart';
import 'package:taller_mecanico/services/recibo_service.dart';
import 'package:taller_mecanico/services/taller_service.dart';
import 'package:taller_mecanico/services/vehiculo_service.dart';
import 'package:taller_mecanico/services/voz_service.dart';
import 'package:taller_mecanico/widgets/async_view.dart';

void main() {
  group('ListaController', () {
    test('conserva los datos mientras recarga', () async {
      var llamadas = 0;
      final controller = ListaController<String>(
        cargar: () async {
          llamadas++;
          return ['dato'];
        },
      );
      addTearDown(controller.dispose);

      await controller.recargar();
      expect(controller.hayDatos, isTrue);
      expect(controller.datos, ['dato']);

      await controller.recargar();
      expect(llamadas, 2);
      expect(controller.datos, ['dato']);
      expect(controller.refrescando, isFalse);
    });

    test('guarda el error de una recarga fallida', () async {
      final controller = ListaController<String>(
        cargar: () async => throw const AppException('falló'),
      );
      addTearDown(controller.dispose);

      await controller.recargar();

      expect(controller.error, isNotNull);
      expect(controller.cargando, isFalse);
      expect(controller.hayDatos, isFalse);
    });

    test(
      'ignora una segunda carga mientras la primera está en curso',
      () async {
        var llamadas = 0;
        final completer = Completer<List<String>>();
        final controller = ListaController<String>(
          cargar: () {
            llamadas++;
            return completer.future;
          },
        );
        addTearDown(controller.dispose);

        final primera = controller.recargar();
        final segunda = controller.recargar();

        expect(llamadas, 1);

        completer.complete(['dato']);
        await primera;
        await segunda;

        expect(controller.datos, ['dato']);
      },
    );
  });

  group('AsyncView', () {
    testWidgets('muestra CircularProgressIndicator mientras carga', (
      tester,
    ) async {
      final completer = Completer<List<Cliente>>();
      final controller = ListaController<Cliente>(
        cargar: () => completer.future,
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AsyncView<Cliente>(
              controller: controller,
              builder: (context, datos) => const Text('Datos cargados'),
            ),
          ),
        ),
      );

      controller.recargar();
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      completer.complete([_cliente(id: 1, nombre: 'Ana', apellido: 'Ruiz')]);
      await tester.pumpAndSettle();

      expect(find.text('Datos cargados'), findsOneWidget);
    });

    testWidgets('muestra el mensaje de error cuando la carga falla', (
      tester,
    ) async {
      final completer = Completer<List<Cliente>>();
      final controller = ListaController<Cliente>(
        cargar: () => completer.future,
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AsyncView<Cliente>(
              controller: controller,
              builder: (context, datos) => const Text('Datos cargados'),
            ),
          ),
        ),
      );

      controller.recargar();
      completer.completeError(const AppException('No se pudo leer la tabla'));
      await tester.pumpAndSettle();

      expect(find.text('No se pudo cargar la información'), findsOneWidget);
      expect(find.text('No se pudo leer la tabla'), findsOneWidget);
    });

    testWidgets('muestra el estado vacío cuando no hay resultados', (
      tester,
    ) async {
      final controller = ListaController<Cliente>(
        cargar: () async => const <Cliente>[],
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AsyncView<Cliente>(
              controller: controller,
              emptyBuilder: (_) => const Text('Sin clientes'),
              builder: (context, datos) => const Text('Datos cargados'),
            ),
          ),
        ),
      );
      controller.recargar();
      await tester.pumpAndSettle();

      expect(find.text('Sin clientes'), findsOneWidget);
      expect(find.text('Datos cargados'), findsNothing);
    });

    testWidgets('ofrece reintentar cuando la carga falla', (tester) async {
      var intentos = 0;
      final controller = ListaController<Cliente>(
        cargar: () async => throw const AppException('fallo'),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AsyncView<Cliente>(
              controller: controller,
              onRetry: () => intentos++,
              builder: (context, datos) => const Text('Datos cargados'),
            ),
          ),
        ),
      );

      controller.recargar();
      await tester.pumpAndSettle();

      await tester.tap(find.text('Reintentar'));
      await tester.pump();

      expect(intentos, 1);
    });
  });

  group('Búsqueda', () {
    test('normaliza mayúsculas y acentos', () {
      expect(normalizarTexto('Pérez'), 'perez');
      expect(normalizarTexto('ÁNGEL'), 'angel');
      expect(normalizarTexto('Añejo'), 'anejo');
    });

    test('encuentra ignorando acentos y mayúsculas', () {
      expect(coincideConBusqueda('perez', ['Luis Pérez']), isTrue);
      expect(coincideConBusqueda('PEREZ', ['Luis Pérez']), isTrue);
      expect(coincideConBusqueda('ruiz', ['Luis Pérez']), isFalse);
      expect(
        coincideConBusqueda('', ['Luis Pérez']),
        isTrue,
        reason: 'Una búsqueda vacía debe mostrar todo',
      );
    });
  });

  group('ClientesListScreen', () {
    testWidgets('lista los clientes cargados', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ClientesListScreen(
            servicio: _FakeClienteService(
              clientes: [
                _cliente(id: 1, nombre: 'Ana', apellido: 'Ruiz'),
                _cliente(id: 2, nombre: 'Luis', apellido: 'Pérez'),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Ana Ruiz'), findsOneWidget);
      expect(find.text('Luis Pérez'), findsOneWidget);
    });

    testWidgets('muestra el mensaje de lista vacía', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ClientesListScreen(
            servicio: _FakeClienteService(clientes: const []),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Aún no hay clientes'), findsOneWidget);
    });

    testWidgets('muestra el error cuando la consulta falla', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ClientesListScreen(
            servicio: _FakeClienteService(fallido: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('No se pudo cargar la información'), findsOneWidget);
      expect(find.text('No se pudo leer los clientes'), findsOneWidget);
    });

    testWidgets('pide confirmación antes de eliminar un cliente', (
      tester,
    ) async {
      final servicio = _FakeClienteService(
        clientes: [_cliente(id: 1, nombre: 'Ana', apellido: 'Ruiz')],
      );

      await tester.pumpWidget(
        MaterialApp(home: ClientesListScreen(servicio: servicio)),
      );
      await tester.pumpAndSettle();

      // Cancelar no debe borrar nada.
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();

      expect(find.text('Eliminar cliente'), findsOneWidget);

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(servicio.eliminados, isEmpty);

      // Confirmar sí borra.
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, 'Eliminar'));
      await tester.pumpAndSettle();

      expect(servicio.eliminados, [1]);
    });

    testWidgets('filtra en tiempo real sin distinguir acentos', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ClientesListScreen(
            servicio: _FakeClienteService(
              clientes: [
                _cliente(id: 1, nombre: 'Ana', apellido: 'Ruiz'),
                _cliente(id: 2, nombre: 'Luis', apellido: 'Pérez'),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'perez');
      await tester.pumpAndSettle();

      expect(find.text('Luis Pérez'), findsOneWidget);
      expect(find.text('Ana Ruiz'), findsNothing);

      // El botón de limpiar deja la lista completa otra vez.
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();

      expect(find.text('Ana Ruiz'), findsOneWidget);
      expect(find.text('Luis Pérez'), findsOneWidget);
    });

    testWidgets('el cliente nuevo aparece en la lista tras guardarlo', (
      tester,
    ) async {
      _superficieAmplia(tester);

      final servicio = _FakeClienteService();

      await tester.pumpWidget(
        MaterialApp(home: ClientesListScreen(servicio: servicio)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Aún no hay clientes'), findsOneWidget);

      // Abrir el formulario con el botón de la pantalla.
      await tester.tap(find.text('Nuevo'));
      await tester.pumpAndSettle();

      expect(find.text('Nuevo cliente'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('campo-nombre')), 'Carlos');
      await tester.enterText(find.byKey(const Key('campo-apellido')), 'Gómez');
      await tester.enterText(
        find.byKey(const Key('campo-telefono')),
        '3009998888',
      );

      await tester.tap(find.text('Registrar cliente'));
      await tester.pumpAndSettle();

      // La lista se recarga sola: el registro nuevo ya está visible.
      expect(find.text('Carlos Gómez'), findsOneWidget);
      expect(find.text('Aún no hay clientes'), findsNothing);
    });
  });

  group('VehiculosListScreen', () {
    testWidgets('el vehículo nuevo aparece en la lista tras guardarlo', (
      tester,
    ) async {
      _superficieAmplia(tester);

      final vehiculoService = _FakeVehiculoService();
      final clienteService = _FakeClienteService(
        clientes: [_cliente(id: 9, nombre: 'Ana', apellido: 'Ruiz')],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: VehiculosListScreen(
            servicio: vehiculoService,
            clienteService: clienteService,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Aún no hay vehículos'), findsOneWidget);

      await tester.tap(find.text('Nuevo'));
      await tester.pumpAndSettle();

      expect(find.text('Nuevo vehículo'), findsOneWidget);

      // Seleccionar el propietario del vehículo.
      await tester.tap(find.byType(DropdownButtonFormField<int>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ana Ruiz').last);
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).at(0), 'Toyota');
      await tester.enterText(find.byType(TextFormField).at(1), 'Corolla');
      await tester.enterText(find.byType(TextFormField).at(2), '2019');
      await tester.enterText(find.byType(TextFormField).at(3), 'ABC123');

      await tester.tap(find.text('Registrar vehículo'));
      await tester.pumpAndSettle();

      expect(find.text('Toyota Corolla'), findsOneWidget);
      expect(find.text('Aún no hay vehículos'), findsNothing);
    });

    testWidgets('filtra por placa en tiempo real', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: VehiculosListScreen(
            servicio: _FakeVehiculoService([
              _vehiculo(marca: 'Toyota', modelo: 'Corolla', placa: 'ABC123'),
              _vehiculo(marca: 'Mazda', modelo: '3', placa: 'XYZ789'),
            ]),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'xyz');
      await tester.pumpAndSettle();

      expect(find.text('Mazda 3'), findsOneWidget);
      expect(find.text('Toyota Corolla'), findsNothing);
    });
  });

  group('OrdenesListScreen', () {
    testWidgets('muestra las órdenes con su vehículo', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: OrdenesListScreen(
            servicio: _FakeOrdenService(
              ordenes: [
                _orden(
                  id: 1,
                  estado: EstadoOrden.pendiente,
                  marca: 'Toyota',
                  modelo: 'Corolla',
                ),
                _orden(
                  id: 2,
                  estado: EstadoOrden.entregado,
                  marca: 'Mazda',
                  modelo: '3',
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Toyota Corolla'), findsOneWidget);
      expect(find.text('Mazda 3'), findsOneWidget);
    });

    testWidgets('filtra las órdenes por estado', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: OrdenesListScreen(
            servicio: _FakeOrdenService(
              ordenes: [
                _orden(
                  id: 1,
                  estado: EstadoOrden.pendiente,
                  marca: 'Toyota',
                  modelo: 'Corolla',
                ),
                _orden(
                  id: 2,
                  estado: EstadoOrden.entregado,
                  marca: 'Mazda',
                  modelo: '3',
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilterChip, 'Pendiente'));
      await tester.pumpAndSettle();

      expect(find.text('Toyota Corolla'), findsOneWidget);
      expect(find.text('Mazda 3'), findsNothing);
    });

    testWidgets('muestra el saldo pendiente cuando la orden tiene anticipo', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: OrdenesListScreen(
            servicio: _FakeOrdenService(
              ordenes: [
                _orden(
                  id: 1,
                  estado: EstadoOrden.pendiente,
                  marca: 'Toyota',
                  modelo: 'Corolla',
                  anticipo: 100000,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(r'$450000.00'), findsOneWidget);
      expect(find.text(r'Saldo $350000.00'), findsOneWidget);
    });

    testWidgets('no muestra el saldo si la orden no tiene anticipo', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: OrdenesListScreen(
            servicio: _FakeOrdenService(
              ordenes: [
                _orden(
                  id: 1,
                  estado: EstadoOrden.pendiente,
                  marca: 'Toyota',
                  modelo: 'Corolla',
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(r'$450000.00'), findsOneWidget);
      expect(
        find.textContaining('Saldo'),
        findsNothing,
        reason: 'Sin anticipo el saldo es el costo: no aporta información',
      );
    });

    testWidgets('combina la búsqueda con el filtro de estado', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: OrdenesListScreen(
            servicio: _FakeOrdenService(
              ordenes: [
                _orden(
                  id: 1,
                  estado: EstadoOrden.pendiente,
                  marca: 'Toyota',
                  modelo: 'Corolla',
                ),
                _orden(
                  id: 2,
                  estado: EstadoOrden.entregado,
                  marca: 'Mazda',
                  modelo: '3',
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilterChip, 'Pendiente'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'mazda');
      await tester.pumpAndSettle();

      expect(find.text('Mazda 3'), findsNothing);
      expect(find.text('Toyota Corolla'), findsNothing);
      expect(find.text('No hay órdenes en este estado'), findsOneWidget);
    });

    testWidgets('la orden nueva aparece en la lista tras guardarla', (
      tester,
    ) async {
      _superficieAmplia(tester);

      final ordenService = _FakeOrdenService(vehiculos: [_vehiculo()]);

      await tester.pumpWidget(
        MaterialApp(
          home: OrdenesListScreen(
            servicio: ordenService,
            vehiculoService: _FakeVehiculoService([_vehiculo()]),
            vozService: VozServiceSimulado(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Aún no hay órdenes de trabajo'), findsOneWidget);

      await tester.tap(find.text('Nueva'));
      await tester.pumpAndSettle();

      expect(find.text('Nueva orden'), findsOneWidget);

      // Seleccionar el vehículo de la orden.
      await tester.tap(find.byType(DropdownButtonFormField<int>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Toyota Corolla · ABC123').last);
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('campo-costo')), '150000');
      await tester.tap(find.text('Registrar orden'));
      await tester.pumpAndSettle();

      expect(find.text('Toyota Corolla'), findsOneWidget);
      expect(find.text('Aún no hay órdenes de trabajo'), findsNothing);
    });

    testWidgets('genera el recibo en PDF de la orden', (tester) async {
      final impresor = _FakeImpresor();

      await tester.pumpWidget(
        MaterialApp(
          home: OrdenesListScreen(
            servicio: _FakeOrdenService(
              ordenes: [
                _orden(
                  id: 7,
                  estado: EstadoOrden.pendiente,
                  marca: 'Toyota',
                  modelo: 'Corolla',
                ),
              ],
            ),
            impresor: impresor,
            tallerService: TallerServiceEnMemoria(),
            ordenServicioService: _FakeOrdenServicioService(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Generar recibo'));
      await tester.pumpAndSettle();

      // Primero aparece el diálogo con los datos del taller.
      expect(find.text('Datos del taller'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('datos-taller-nombre')),
        'Taller Uno',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Generar recibo'));
      await tester.pumpAndSettle();

      expect(impresor.bytes, isNotNull);
      expect(
        utf8.decode(impresor.bytes!.sublist(0, 4)),
        '%PDF',
        reason: 'El recibo debe ser un PDF válido',
      );
      expect(impresor.nombre, 'recibo-orden-7.pdf');
    });

    testWidgets('la casilla de contacto viene marcada e incluye los datos', (
      tester,
    ) async {
      final impresor = _FakeImpresor();

      await tester.pumpWidget(
        MaterialApp(
          home: OrdenesListScreen(
            servicio: _FakeOrdenService(
              ordenes: [
                _orden(
                  id: 7,
                  estado: EstadoOrden.pendiente,
                  marca: 'Toyota',
                  modelo: 'Corolla',
                  telefono: '3001234567',
                  correo: 'ana@correo.com',
                  direccion: 'Calle 1 #2-3',
                ),
              ],
            ),
            impresor: impresor,
            tallerService: TallerServiceEnMemoria(),
            ordenServicioService: _FakeOrdenServicioService(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Generar recibo'));
      await tester.pumpAndSettle();

      final casilla = tester.widget<Checkbox>(
        find.byKey(const Key('datos-taller-contacto-cliente')),
      );
      expect(casilla.value, isTrue, reason: 'La casilla viene marcada');

      await tester.enterText(
        find.byKey(const Key('datos-taller-nombre')),
        'Taller Uno',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Generar recibo'));
      await tester.pumpAndSettle();

      final texto = _textoDelPdf(impresor.bytes!);
      expect(texto, contains('3001234567'));
      expect(texto, contains('ana@correo.com'));
      expect(texto, contains('Calle'));
      expect(texto, contains('#2-3'));
    });

    testWidgets('desmarcar la casilla de contacto la quita del recibo', (
      tester,
    ) async {
      final impresor = _FakeImpresor();

      await tester.pumpWidget(
        MaterialApp(
          home: OrdenesListScreen(
            servicio: _FakeOrdenService(
              ordenes: [
                _orden(
                  id: 7,
                  estado: EstadoOrden.pendiente,
                  marca: 'Toyota',
                  modelo: 'Corolla',
                  telefono: '3001234567',
                  correo: 'ana@correo.com',
                  direccion: 'Calle 1 #2-3',
                ),
              ],
            ),
            impresor: impresor,
            tallerService: TallerServiceEnMemoria(),
            ordenServicioService: _FakeOrdenServicioService(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Generar recibo'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('datos-taller-nombre')),
        'Taller Uno',
      );
      await tester.tap(find.byKey(const Key('datos-taller-contacto-cliente')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Generar recibo'));
      await tester.pumpAndSettle();

      final texto = _textoDelPdf(impresor.bytes!);
      expect(texto, isNot(contains('3001234567')));
      expect(texto, isNot(contains('ana@correo.com')));
      expect(texto, isNot(contains('Calle')));
      expect(texto, isNot(contains('#2-3')));
      expect(texto, contains('Ana'), reason: 'El nombre siempre aparece');
      expect(texto, contains('Ruiz'), reason: 'El apellido siempre aparece');
      expect(texto, contains('C/F'), reason: 'El NIT / C/F siempre aparece');
    });

    testWidgets('el diálogo precarga los datos del taller guardados', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: OrdenesListScreen(
            servicio: _FakeOrdenService(
              ordenes: [
                _orden(
                  id: 7,
                  estado: EstadoOrden.pendiente,
                  marca: 'Toyota',
                  modelo: 'Corolla',
                ),
              ],
            ),
            impresor: _FakeImpresor(),
            tallerService: TallerServiceEnMemoria(
              const TallerConfig(
                nombre: 'Taller Guardado',
                nit: 'NIT-123',
                direccion: 'Calle 5',
                telefono: '5555-5555',
                correo: 'taller@taller.com',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Generar recibo'));
      await tester.pumpAndSettle();

      expect(find.text('Taller Guardado'), findsOneWidget);
      expect(find.text('NIT-123'), findsOneWidget);
      expect(find.text('Calle 5'), findsOneWidget);
      expect(find.text('5555-5555'), findsOneWidget);
    });

    testWidgets('cancelar el diálogo no genera el recibo', (tester) async {
      final impresor = _FakeImpresor();

      await tester.pumpWidget(
        MaterialApp(
          home: OrdenesListScreen(
            servicio: _FakeOrdenService(
              ordenes: [
                _orden(
                  id: 7,
                  estado: EstadoOrden.pendiente,
                  marca: 'Toyota',
                  modelo: 'Corolla',
                ),
              ],
            ),
            impresor: impresor,
            tallerService: TallerServiceEnMemoria(),
            ordenServicioService: _FakeOrdenServicioService(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Generar recibo'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(find.text('Datos del taller'), findsNothing);
      expect(impresor.bytes, isNull);
    });

    testWidgets('recordar guarda los datos del taller', (tester) async {
      final impresor = _FakeImpresor();
      final taller = TallerServiceEnMemoria();

      await tester.pumpWidget(
        MaterialApp(
          home: OrdenesListScreen(
            servicio: _FakeOrdenService(
              ordenes: [
                _orden(
                  id: 7,
                  estado: EstadoOrden.pendiente,
                  marca: 'Toyota',
                  modelo: 'Corolla',
                ),
              ],
            ),
            impresor: impresor,
            tallerService: taller,
            ordenServicioService: _FakeOrdenServicioService(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Generar recibo'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('datos-taller-nombre')),
        'Taller Uno',
      );
      await tester.enterText(
        find.byKey(const Key('datos-taller-nit')),
        'NIT-999',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Generar recibo'));
      await tester.pumpAndSettle();

      expect(taller.vecesGuardadas, 1);
      expect(taller.config.nombre, 'Taller Uno');
      expect(taller.config.nit, 'NIT-999');
      expect(impresor.bytes, isNotNull);
    });

    testWidgets('desmarcar "Recordar" no guarda los datos del taller', (
      tester,
    ) async {
      final impresor = _FakeImpresor();
      final taller = TallerServiceEnMemoria();

      await tester.pumpWidget(
        MaterialApp(
          home: OrdenesListScreen(
            servicio: _FakeOrdenService(
              ordenes: [
                _orden(
                  id: 7,
                  estado: EstadoOrden.pendiente,
                  marca: 'Toyota',
                  modelo: 'Corolla',
                ),
              ],
            ),
            impresor: impresor,
            tallerService: taller,
            ordenServicioService: _FakeOrdenServicioService(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Generar recibo'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('datos-taller-nombre')),
        'Taller Uno',
      );
      await tester.ensureVisible(
        find.byKey(const Key('datos-taller-recordar')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('datos-taller-recordar')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Generar recibo'));
      await tester.pumpAndSettle();

      expect(taller.vecesGuardadas, 0);
      expect(impresor.bytes, isNotNull);
    });

    testWidgets('exige el nombre del taller para generar el recibo', (
      tester,
    ) async {
      final impresor = _FakeImpresor();

      await tester.pumpWidget(
        MaterialApp(
          home: OrdenesListScreen(
            servicio: _FakeOrdenService(
              ordenes: [
                _orden(
                  id: 7,
                  estado: EstadoOrden.pendiente,
                  marca: 'Toyota',
                  modelo: 'Corolla',
                ),
              ],
            ),
            impresor: impresor,
            tallerService: TallerServiceEnMemoria(),
            ordenServicioService: _FakeOrdenServicioService(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Generar recibo'));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, 'Generar recibo'));
      await tester.pumpAndSettle();

      expect(find.text('El nombre del taller es obligatorio'), findsOneWidget);
      expect(find.text('Datos del taller'), findsOneWidget);
      expect(impresor.bytes, isNull);
    });
  });

  group('ReciboService', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    test('genera un PDF con los datos de la orden', () async {
      final servicio = const ReciboService();

      final bytes = await servicio.generarRecibo(
        _orden(
          id: 3,
          estado: EstadoOrden.enProceso,
          marca: 'Toyota',
          modelo: 'Corolla',
        ),
        datos: const TallerConfig(
          nombre: 'Taller Uno',
          nit: 'NIT-1',
          telefono: '5555-5555',
        ),
      );

      expect(bytes.length, greaterThan(500));
      expect(utf8.decode(bytes.sublist(0, 4)), '%PDF');
      expect(
        ReciboService.nombreArchivo(
          _orden(
            id: 3,
            estado: EstadoOrden.enProceso,
            marca: 'Toyota',
            modelo: 'Corolla',
          ),
        ),
        'recibo-orden-3.pdf',
      );
    });

    test(
      'el recibo muestra el kilometraje, el costo, el anticipo y el saldo',
      () async {
        final servicio = const ReciboService();

        final bytes = await servicio.generarRecibo(
          _orden(
            id: 3,
            estado: EstadoOrden.enProceso,
            marca: 'Toyota',
            modelo: 'Corolla',
            anticipo: 111111.11,
            kilometraje: 12345,
          ),
          datos: const TallerConfig(
            nombre: 'Taller Uno',
            nit: 'NIT-1',
            telefono: '5555-5555',
          ),
        );

        final texto = _textoDelPdf(bytes);

        expect(
          texto,
          contains('12345'),
          reason: 'Falta el kilometraje de ingreso',
        );
        expect(texto, contains('450000.00'), reason: 'Falta el costo total');
        expect(texto, contains('111111.11'), reason: 'Falta el anticipo');
        expect(
          texto,
          contains('338888.89'),
          reason: 'Falta el saldo pendiente (450000 - 111111.11)',
        );
        expect(texto, contains('SALDO'), reason: 'Falta el rótulo del saldo');
      },
    );

    test('el recibo muestra el NIT del cliente', () async {
      final servicio = const ReciboService();

      final bytes = await servicio.generarRecibo(
        _orden(
          id: 3,
          estado: EstadoOrden.enProceso,
          marca: 'Toyota',
          modelo: 'Corolla',
          nit: '9001234567',
        ),
        datos: const TallerConfig(
          nombre: 'Taller Uno',
          nit: 'NIT-1',
          telefono: '5555-5555',
        ),
      );

      final texto = _textoDelPdf(bytes);

      expect(texto, contains('9001234567'), reason: 'Falta el NIT del cliente');
      expect(
        texto,
        contains('C/F'),
        reason: 'Falta la etiqueta "NIT / C/F" de los datos del cliente',
      );
    });

    test('el recibo muestra C/F cuando el cliente no declara NIT', () async {
      final servicio = const ReciboService();

      final bytes = await servicio.generarRecibo(
        _orden(
          id: 3,
          estado: EstadoOrden.enProceso,
          marca: 'Toyota',
          modelo: 'Corolla',
        ),
        datos: const TallerConfig(
          nombre: 'Taller Uno',
          nit: 'NIT-1',
          telefono: '5555-5555',
        ),
      );

      final texto = _textoDelPdf(bytes);

      // Una vez por la etiqueta "NIT / C/F" y otra por el valor.
      expect(
        _apariciones(texto, 'C/F'),
        greaterThanOrEqualTo(2),
        reason: 'El NIT del cliente debería aparecer como "C/F"',
      );
    });

    test(
      'el recibo muestra teléfono, correo y dirección del cliente',
      () async {
        final servicio = const ReciboService();

        final bytes = await servicio.generarRecibo(
          _orden(
            id: 3,
            estado: EstadoOrden.enProceso,
            marca: 'Toyota',
            modelo: 'Corolla',
            telefono: '3001234567',
            correo: 'ana@correo.com',
            direccion: 'Calle 1 #2-3',
          ),
          datos: const TallerConfig(nombre: 'Taller Uno'),
        );

        final texto = _textoDelPdf(bytes);

        expect(texto, contains('3001234567'), reason: 'Falta el teléfono');
        expect(texto, contains('ana@correo.com'), reason: 'Falta el correo');
        expect(texto, contains('Calle'), reason: 'Falta la dirección');
        expect(texto, contains('#2-3'), reason: 'Falta la dirección');
        expect(texto, contains('Ana'), reason: 'Falta el nombre del cliente');
        expect(
          texto,
          contains('Ruiz'),
          reason: 'Falta el apellido del cliente',
        );
      },
    );

    test(
      'sin la casilla de contacto no imprime el contacto del cliente',
      () async {
        final servicio = const ReciboService();

        final bytes = await servicio.generarRecibo(
          _orden(
            id: 3,
            estado: EstadoOrden.enProceso,
            marca: 'Toyota',
            modelo: 'Corolla',
            telefono: '3001234567',
            correo: 'ana@correo.com',
            direccion: 'Calle 1 #2-3',
          ),
          datos: const TallerConfig(nombre: 'Taller Uno'),
          incluirContactoCliente: false,
        );

        final texto = _textoDelPdf(bytes);

        expect(texto, isNot(contains('3001234567')));
        expect(texto, isNot(contains('ana@correo.com')));
        expect(texto, isNot(contains('Calle')));
        expect(texto, isNot(contains('#2-3')));
        expect(texto, contains('Ana'), reason: 'El nombre siempre aparece');
        expect(texto, contains('Ruiz'), reason: 'El apellido siempre aparece');
        expect(texto, contains('C/F'), reason: 'El NIT / C/F siempre aparece');
      },
    );

    test('sin datos de contacto no imprime etiquetas vacías', () async {
      final servicio = const ReciboService();

      final bytes = await servicio.generarRecibo(
        _orden(
          id: 3,
          estado: EstadoOrden.enProceso,
          marca: 'Toyota',
          modelo: 'Corolla',
          telefono: '',
          correo: null,
          direccion: null,
        ),
        datos: const TallerConfig(nombre: 'Taller Uno'),
      );

      final texto = _textoDelPdf(bytes);

      expect(texto, isNot(contains('Teléfono')));
      expect(texto, isNot(contains('Correo')));
      expect(texto, isNot(contains('Dirección')));
      expect(texto, contains('Ana'), reason: 'El nombre siempre aparece');
      expect(texto, contains('Ruiz'), reason: 'El apellido siempre aparece');
      expect(texto, contains('C/F'), reason: 'El NIT / C/F siempre aparece');
    });
    test(
      'muestra el detalle de servicios cuando la orden tiene líneas',
      () async {
        final servicio = const ReciboService();

        final bytes = await servicio.generarRecibo(
          _orden(
            id: 7,
            estado: EstadoOrden.enProceso,
            marca: 'Toyota',
            modelo: 'Corolla',
          ),
          datos: const TallerConfig(nombre: 'Taller Uno'),
          servicios: const [
            OrdenServicio(
              ordenId: 7,
              nombre: 'Cambio de aceite',
              precio: 150,
              cantidad: 2,
            ),
            OrdenServicio(
              ordenId: 7,
              nombre: 'Alineación',
              precio: 75.5,
              cantidad: 1,
            ),
          ],
        );

        final texto = _textoDelPdf(bytes);

        expect(texto, contains('Cambio de aceite'));
        expect(texto, contains('Alineación'));
        expect(texto, contains('2'), reason: 'Falta la cantidad');
        expect(texto, contains('150.00'), reason: 'Falta el precio');
        expect(texto, contains('300.00'), reason: 'Falta el subtotal');
        expect(texto, contains('75.50'));
        expect(
          texto,
          contains('450000.00'),
          reason: 'Falta el total de la orden',
        );
        expect(
          texto,
          contains('Servicios'),
          reason: 'Falta la sección de servicios',
        );
      },
    );

    test('sin servicios el recibo queda como antes', () async {
      final servicio = const ReciboService();

      final bytes = await servicio.generarRecibo(
        _orden(
          id: 8,
          estado: EstadoOrden.pendiente,
          marca: 'Nissan',
          modelo: 'Sentra',
        ),
        datos: const TallerConfig(nombre: 'Taller Uno'),
        servicios: const [],
      );

      final texto = _textoDelPdf(bytes);

      expect(texto, contains('Taller Uno'));
      expect(texto, contains('Nissan Sentra'));
      expect(texto, contains('TRABAJOS REALIZADOS'));
      expect(texto, contains('450000.00'));
      expect(texto, isNot(contains('Servicios realizados')));
      expect(texto, isNot(contains('Total servicios:')));
    });

    test('muestra nombres de servicio con tildes y ?', () async {
      final servicio = const ReciboService();

      final bytes = await servicio.generarRecibo(
        _orden(
          id: 9,
          estado: EstadoOrden.enProceso,
          marca: 'Toyota',
          modelo: 'Corolla',
        ),
        datos: const TallerConfig(nombre: 'Taller ñandú'),
        servicios: const [
          OrdenServicio(
            ordenId: 9,
            nombre: 'Diagnóstico eléctrico y baño de ñandú',
            precio: 100,
            cantidad: 1,
          ),
        ],
      );

      final texto = _textoDelPdf(bytes);

      expect(texto, contains('Diagnóstico eléctrico y baño de ñandú'));
      expect(texto, contains('Taller ñandú'));
    });
  });

  group('TallerService', () {
    test('guarda y recupera los datos del taller', () async {
      SharedPreferences.setMockInitialValues({});
      final servicio = SharedPreferencesTallerService();

      final vacio = await servicio.cargar();
      expect(vacio.nombre, '');
      expect(vacio.nit, '');

      await servicio.guardar(
        const TallerConfig(
          nombre: 'Taller Uno',
          nit: 'NIT-1',
          direccion: 'Calle 5',
          telefono: '5555-5555',
          correo: 'taller@taller.com',
        ),
      );

      final guardado = await servicio.cargar();
      expect(guardado.nombre, 'Taller Uno');
      expect(guardado.nit, 'NIT-1');
      expect(guardado.direccion, 'Calle 5');
      expect(guardado.telefono, '5555-5555');
      expect(guardado.correo, 'taller@taller.com');
    });

    test('el servicio en memoria conserva los datos', () async {
      final servicio = TallerServiceEnMemoria();

      expect((await servicio.cargar()).nombre, '');

      await servicio.guardar(const TallerConfig(nombre: 'Taller Dos'));

      expect((await servicio.cargar()).nombre, 'Taller Dos');
      expect(servicio.vecesGuardadas, 1);
    });
  });

  group('ClienteFormScreen', () {
    testWidgets('valida los campos obligatorios', (tester) async {
      await _abrirFormulario(
        tester,
        ClienteFormScreen(servicio: _FakeClienteService()),
      );

      await tester.tap(find.text('Registrar cliente'));
      await tester.pumpAndSettle();

      expect(find.text('El nombre es obligatorio'), findsOneWidget);
      expect(find.text('El apellido es obligatorio'), findsOneWidget);
      expect(find.text('El teléfono es obligatorio'), findsOneWidget);
    });

    testWidgets('rechaza un correo con formato inválido', (tester) async {
      await _abrirFormulario(
        tester,
        ClienteFormScreen(servicio: _FakeClienteService()),
      );

      await tester.enterText(find.byKey(const Key('campo-nombre')), 'Ana');
      await tester.enterText(find.byKey(const Key('campo-apellido')), 'Ruiz');
      await tester.enterText(
        find.byKey(const Key('campo-telefono')),
        '3001234567',
      );
      await tester.enterText(
        find.byKey(const Key('campo-correo')),
        'correo-malo',
      );

      await tester.tap(find.text('Registrar cliente'));
      await tester.pumpAndSettle();

      expect(find.text('Ingresa un correo válido'), findsOneWidget);
    });

    testWidgets('guarda el cliente con los datos del formulario', (
      tester,
    ) async {
      final servicio = _FakeClienteService();

      await _abrirFormulario(tester, ClienteFormScreen(servicio: servicio));

      await tester.enterText(find.byKey(const Key('campo-nombre')), 'Ana');
      await tester.enterText(find.byKey(const Key('campo-apellido')), 'Ruiz');
      await tester.enterText(
        find.byKey(const Key('campo-telefono')),
        '3001234567',
      );
      await tester.enterText(
        find.byKey(const Key('campo-correo')),
        'ana@correo.com',
      );

      await tester.tap(find.text('Registrar cliente'));
      await tester.pumpAndSettle();

      expect(servicio.guardados, hasLength(1));
      expect(servicio.guardados.single.nombre, 'Ana');
      expect(servicio.guardados.single.apellido, 'Ruiz');
      expect(servicio.guardados.single.telefono, '3001234567');
      expect(servicio.guardados.single.correo, 'ana@correo.com');
    });

    testWidgets('prellena los campos al editar', (tester) async {
      await _abrirFormulario(
        tester,
        ClienteFormScreen(
          servicio: _FakeClienteService(),
          cliente: _cliente(
            id: 9,
            nombre: 'Ana',
            apellido: 'Ruiz',
            telefono: '3001234567',
            correo: 'ana@correo.com',
          ),
        ),
      );

      expect(find.text('Editar cliente'), findsOneWidget);
      expect(find.text('Ana'), findsOneWidget);
      expect(find.text('Ruiz'), findsOneWidget);
    });

    testWidgets('muestra el campo de NIT', (tester) async {
      await _abrirFormulario(
        tester,
        ClienteFormScreen(servicio: _FakeClienteService()),
      );

      expect(find.byKey(const Key('campo-nit')), findsOneWidget);
      expect(find.text('NIT / C/F'), findsOneWidget);
    });

    testWidgets('guarda C/F cuando el NIT se deja vacío', (tester) async {
      final servicio = _FakeClienteService();

      await _abrirFormulario(tester, ClienteFormScreen(servicio: servicio));

      await tester.enterText(find.byKey(const Key('campo-nombre')), 'Ana');
      await tester.enterText(find.byKey(const Key('campo-apellido')), 'Ruiz');
      await tester.enterText(
        find.byKey(const Key('campo-telefono')),
        '3001234567',
      );

      await tester.tap(find.text('Registrar cliente'));
      await tester.pumpAndSettle();

      // El NIT es opcional: si no se escribe, se guarda "C/F".
      expect(servicio.guardados, hasLength(1));
      expect(servicio.guardados.single.nit, 'C/F');
    });

    testWidgets('guarda el NIT que escribe el usuario', (tester) async {
      final servicio = _FakeClienteService();

      await _abrirFormulario(tester, ClienteFormScreen(servicio: servicio));

      await tester.enterText(find.byKey(const Key('campo-nombre')), 'Ana');
      await tester.enterText(find.byKey(const Key('campo-apellido')), 'Ruiz');
      await tester.enterText(
        find.byKey(const Key('campo-telefono')),
        '3001234567',
      );
      await tester.enterText(find.byKey(const Key('campo-nit')), '9001234567');

      await tester.tap(find.text('Registrar cliente'));
      await tester.pumpAndSettle();

      expect(servicio.guardados, hasLength(1));
      expect(servicio.guardados.single.nit, '9001234567');
    });

    testWidgets('prellena el NIT al editar', (tester) async {
      await _abrirFormulario(
        tester,
        ClienteFormScreen(
          servicio: _FakeClienteService(),
          cliente: _cliente(
            id: 9,
            nombre: 'Ana',
            apellido: 'Ruiz',
            nit: '9001234567',
          ),
        ),
      );

      expect(find.text('9001234567'), findsOneWidget);
    });
  });

  group('OrdenFormScreen', () {
    testWidgets('no trunca el costo al editar', (tester) async {
      final vehiculo = _vehiculo();

      await _abrirFormulario(
        tester,
        OrdenFormScreen(
          orden: OrdenDeTrabajo(
            id: 1,
            vehiculoId: 3,
            fechaDeIngreso: DateTime(2026, 3, 14),
            estado: EstadoOrden.pendiente,
            costo: 1234.567,
            vehiculo: vehiculo,
          ),
          ordenService: _FakeOrdenService(),
          vehiculoService: _FakeVehiculoService([vehiculo]),
          vozService: VozServiceSimulado(),
        ),
      );

      expect(
        find.text('1234.567'),
        findsOneWidget,
        reason:
            'La columna costo es numeric: redondear a 2 decimales '
            'modificaría el dato real al guardar',
      );
    });

    testWidgets('exige un vehículo válido antes de guardar', (tester) async {
      // Superficie amplia: con la de por defecto (800x600) el botón de
      // guardar queda fuera del viewport y el ListView no lo monta.
      _superficieAmplia(tester);

      await _abrirFormulario(
        tester,
        OrdenFormScreen(
          ordenService: _FakeOrdenService(),
          vehiculoService: _FakeVehiculoService([]),
          vozService: VozServiceSimulado(),
        ),
      );

      expect(
        find.text('Primero registra un vehículo en la pestaña Vehículos'),
        findsOneWidget,
      );

      // Con el costo rellenado la validación del formulario pasa y el
      // guardián de "selecciona el vehículo" es el que avisa.
      await tester.enterText(find.byKey(const Key('campo-costo')), '150000');
      await tester.tap(find.text('Registrar orden'));
      await tester.pumpAndSettle();

      expect(find.text('Selecciona el vehículo de la orden'), findsOneWidget);
    });

    testWidgets('añade el texto dictado al motivo de ingreso y observaciones', (
      tester,
    ) async {
      _superficieAmplia(tester);

      final voz = VozServiceSimulado()
        ..textoSimulado = 'el motor hace ruido strange';

      await _abrirFormulario(
        tester,
        OrdenFormScreen(
          ordenService: _FakeOrdenService(),
          vehiculoService: _FakeVehiculoService([_vehiculo()]),
          vozService: voz,
        ),
      );

      // Escribir a mano primero: el dictado no debe borrarlo.
      await tester.enterText(
        find.byType(TextFormField).last,
        'Se entrega hoy.',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.mic_rounded));
      await tester.pumpAndSettle();

      expect(voz.escucho, isTrue);
      expect(
        find.text('Se entrega hoy. el motor hace ruido strange'),
        findsOneWidget,
      );
    });

    testWidgets(
      'oculta el micrófono si el servicio de voz no está disponible',
      (tester) async {
        _superficieAmplia(tester);

        await _abrirFormulario(
          tester,
          OrdenFormScreen(
            ordenService: _FakeOrdenService(),
            vehiculoService: _FakeVehiculoService([_vehiculo()]),
            vozService: VozServiceSimulado(hayVoz: false),
          ),
        );

        await tester.pumpAndSettle();

        expect(find.byIcon(Icons.mic_rounded), findsNothing);
      },
    );

    testWidgets('muestra los campos de kilometraje y de anticipo', (
      tester,
    ) async {
      _superficieAmplia(tester);

      await _abrirFormulario(
        tester,
        OrdenFormScreen(
          ordenService: _FakeOrdenService(),
          vehiculoService: _FakeVehiculoService([_vehiculo()]),
          vozService: VozServiceSimulado(),
        ),
      );

      expect(find.byKey(const Key('campo-kilometraje')), findsOneWidget);
      expect(find.byKey(const Key('campo-anticipo')), findsOneWidget);
    });

    testWidgets('calcula el saldo pendiente mientras se escribe', (
      tester,
    ) async {
      _superficieAmplia(tester);

      await _abrirFormulario(
        tester,
        OrdenFormScreen(
          ordenService: _FakeOrdenService(),
          vehiculoService: _FakeVehiculoService([_vehiculo()]),
          vozService: VozServiceSimulado(),
        ),
      );

      await tester.enterText(find.byKey(const Key('campo-costo')), '450000');
      await tester.enterText(find.byKey(const Key('campo-anticipo')), '100000');
      await tester.pumpAndSettle();

      expect(find.text('Costo estimado'), findsOneWidget);
      expect(find.text('Saldo pendiente'), findsOneWidget);
      expect(find.text(r'$450000.00'), findsOneWidget);
      expect(find.text(r'$100000.00'), findsOneWidget);
      expect(find.text(r'$350000.00'), findsOneWidget);
    });

    testWidgets('avisa cuando el anticipo supera el costo estimado', (
      tester,
    ) async {
      _superficieAmplia(tester);

      await _abrirFormulario(
        tester,
        OrdenFormScreen(
          ordenService: _FakeOrdenService(),
          vehiculoService: _FakeVehiculoService([_vehiculo()]),
          vozService: VozServiceSimulado(),
        ),
      );

      await tester.enterText(find.byKey(const Key('campo-costo')), '1000');
      await tester.enterText(find.byKey(const Key('campo-anticipo')), '1500');
      await tester.pumpAndSettle();

      expect(find.text('El anticipo supera el costo estimado'), findsOneWidget);
      expect(find.text(r'-$500.00'), findsOneWidget);
    });

    testWidgets('rechaza un kilometraje que no es un número entero', (
      tester,
    ) async {
      _superficieAmplia(tester);

      await _abrirFormulario(
        tester,
        OrdenFormScreen(
          ordenService: _FakeOrdenService(),
          vehiculoService: _FakeVehiculoService([_vehiculo()]),
          vozService: VozServiceSimulado(),
        ),
      );

      await tester.enterText(
        find.byKey(const Key('campo-kilometraje')),
        '45.5',
      );
      await tester.tap(find.text('Registrar orden'));
      await tester.pumpAndSettle();

      expect(
        find.text('El kilometraje debe ser un número entero'),
        findsOneWidget,
      );
    });

    testWidgets('rechaza un anticipo negativo', (tester) async {
      _superficieAmplia(tester);

      await _abrirFormulario(
        tester,
        OrdenFormScreen(
          ordenService: _FakeOrdenService(),
          vehiculoService: _FakeVehiculoService([_vehiculo()]),
          vozService: VozServiceSimulado(),
        ),
      );

      await tester.enterText(find.byKey(const Key('campo-anticipo')), '-5000');
      await tester.tap(find.text('Registrar orden'));
      await tester.pumpAndSettle();

      expect(find.text('El anticipo no puede ser negativo'), findsOneWidget);
    });

    testWidgets('guarda el kilometraje y el anticipo de la orden', (
      tester,
    ) async {
      _superficieAmplia(tester);

      final servicio = _FakeOrdenService(vehiculos: [_vehiculo()]);

      await _abrirFormulario(
        tester,
        OrdenFormScreen(
          ordenService: servicio,
          vehiculoService: _FakeVehiculoService([_vehiculo()]),
          vozService: VozServiceSimulado(),
        ),
      );

      await tester.tap(find.byType(DropdownButtonFormField<int>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Toyota Corolla · ABC123').last);
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('campo-costo')), '450000');
      await tester.enterText(find.byKey(const Key('campo-anticipo')), '100000');
      await tester.enterText(
        find.byKey(const Key('campo-kilometraje')),
        '45000',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Registrar orden'));
      await tester.pumpAndSettle();

      expect(servicio.guardadas, hasLength(1));
      final guardada = servicio.guardadas.single;
      expect(guardada.kilometraje, 45000);
      expect(guardada.anticipo, 100000.0);
      expect(guardada.saldoPendiente, 350000.0);
    });

    testWidgets('deja el kilometraje vacío si el usuario no lo escribe', (
      tester,
    ) async {
      _superficieAmplia(tester);

      final servicio = _FakeOrdenService(vehiculos: [_vehiculo()]);

      await _abrirFormulario(
        tester,
        OrdenFormScreen(
          ordenService: servicio,
          vehiculoService: _FakeVehiculoService([_vehiculo()]),
          vozService: VozServiceSimulado(),
        ),
      );

      await tester.tap(find.byType(DropdownButtonFormField<int>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Toyota Corolla · ABC123').last);
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('campo-costo')), '450000');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Registrar orden'));
      await tester.pumpAndSettle();

      expect(servicio.guardadas, hasLength(1));
      expect(servicio.guardadas.single.kilometraje, isNull);
      expect(servicio.guardadas.single.anticipo, 0);
    });
  });

  group('VehiculoFormScreen', () {
    testWidgets('valida los campos obligatorios', (tester) async {
      _superficieAmplia(tester);

      await _abrirFormulario(
        tester,
        VehiculoFormScreen(
          vehiculoService: _FakeVehiculoService(),
          clienteService: _FakeClienteService(
            clientes: [_cliente(id: 9, nombre: 'Ana', apellido: 'Ruiz')],
          ),
        ),
      );

      await tester.tap(find.text('Registrar vehículo'));
      await tester.pumpAndSettle();

      expect(find.text('La marca es obligatoria'), findsOneWidget);
      expect(find.text('El modelo es obligatorio'), findsOneWidget);
      expect(find.text('El año es obligatorio'), findsOneWidget);
      expect(find.text('La placa es obligatoria'), findsOneWidget);
    });
  });
}

/// Superficie de prueba amplia: con la de por defecto (800x600) los botones
/// de abajo quedan fuera del viewport y el [ListView] no los monta.
void _superficieAmplia(WidgetTester tester) {
  tester.view.physicalSize = const Size(1000, 2000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

/// Abre [formulario] sobre una ruta, como en el flujo real de la app.
Future<void> _abrirFormulario(WidgetTester tester, Widget formulario) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => Navigator.of(
                context,
              ).push(MaterialPageRoute<void>(builder: (_) => formulario)),
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    ),
  );

  await tester.tap(find.text('Abrir'));
  await tester.pumpAndSettle();
}

Cliente _cliente({
  required int id,
  required String nombre,
  required String apellido,
  String telefono = '3001234567',
  String? correo,
  String nit = Cliente.nitPorDefecto,
}) {
  return Cliente(
    id: id,
    nombre: nombre,
    apellido: apellido,
    telefono: telefono,
    correo: correo,
    nit: nit,
  );
}

OrdenDeTrabajo _orden({
  required int id,
  required EstadoOrden estado,
  required String marca,
  required String modelo,
  double anticipo = 0,
  int? kilometraje,
  String nit = Cliente.nitPorDefecto,
  String telefono = '3001234567',
  String? correo,
  String? direccion,
}) {
  return OrdenDeTrabajo(
    id: id,
    vehiculoId: 3,
    fechaDeIngreso: DateTime(2026, 3, 14),
    estado: estado,
    costo: 450000,
    anticipo: anticipo,
    kilometraje: kilometraje,
    vehiculo: _vehiculo(
      marca: marca,
      modelo: modelo,
      nit: nit,
      telefono: telefono,
      correo: correo,
      direccion: direccion,
    ),
  );
}

Vehiculo _vehiculo({
  String marca = 'Toyota',
  String modelo = 'Corolla',
  String placa = 'ABC123',
  String nit = Cliente.nitPorDefecto,
  String telefono = '3001234567',
  String? correo,
  String? direccion,
}) {
  return Vehiculo(
    id: 3,
    clienteId: 9,
    modelo: modelo,
    marca: marca,
    anio: 2019,
    placa: placa,
    cliente: Cliente(
      id: 9,
      nombre: 'Ana',
      apellido: 'Ruiz',
      telefono: telefono,
      correo: correo,
      direccion: direccion,
      nit: nit,
    ),
  );
}

/// ClienteService falso: no toca la red y devuelve datos en memoria.
class _FakeClienteService extends ClienteService {
  _FakeClienteService({List<Cliente> clientes = const [], this.fallido = false})
    : clientes = List<Cliente>.of(clientes);

  final List<Cliente> clientes;
  final bool fallido;

  /// Registros que se intentaron guardar.
  final List<Cliente> guardados = [];

  /// Ids de los clientes que se intentaron eliminar.
  final List<int> eliminados = [];

  int _siguienteId = 1000;

  @override
  Future<List<Cliente>> obtenerClientes() async {
    if (fallido) {
      throw const AppException('No se pudo leer los clientes');
    }
    return List<Cliente>.of(clientes);
  }

  @override
  Future<Cliente> guardarCliente(Cliente cliente) async {
    final guardado = cliente.copyWith(id: _siguienteId++);
    clientes.insert(0, guardado);
    guardados.add(guardado);
    return guardado;
  }

  @override
  Future<void> eliminarCliente(int id) async {
    eliminados.add(id);
  }
}

/// VehiculoService falso: no toca la red y devuelve datos en memoria.
class _FakeVehiculoService extends VehiculoService {
  _FakeVehiculoService([List<Vehiculo>? vehiculos])
    : vehiculos = List<Vehiculo>.of(vehiculos ?? const []);

  final List<Vehiculo> vehiculos;

  /// Vehículos que se intentaron guardar.
  final List<Vehiculo> guardados = [];

  int _siguienteId = 2000;

  @override
  Future<List<Vehiculo>> obtenerVehiculos() async =>
      List<Vehiculo>.of(vehiculos);

  @override
  Future<Vehiculo> guardarVehiculo(Vehiculo vehiculo) async {
    final guardado = vehiculo.copyWith(id: _siguienteId++);
    vehiculos.insert(0, guardado);
    guardados.add(guardado);
    return guardado;
  }

  @override
  Future<Vehiculo> actualizarVehiculo(
    Vehiculo vehiculo, {
    bool quitarFoto = false,
  }) async {
    guardados.add(vehiculo);
    return vehiculo;
  }
}

/// OrdenDeTrabajoService falso: no toca la red y devuelve datos en memoria.
class _FakeOrdenService extends OrdenDeTrabajoService {
  _FakeOrdenService({
    List<OrdenDeTrabajo> ordenes = const [],
    this.vehiculos = const [],
  }) : ordenes = List<OrdenDeTrabajo>.of(ordenes);

  final List<OrdenDeTrabajo> ordenes;

  /// Vehículos disponibles, para resolver el join como hace el servicio real.
  final List<Vehiculo> vehiculos;

  /// Órdenes que se intentaron guardar o actualizar.
  final List<OrdenDeTrabajo> guardadas = [];

  int _siguienteId = 3000;

  @override
  Future<List<OrdenDeTrabajo>> obtenerOrdenes() async =>
      ordenes.map(_conVehiculo).toList();

  /// Adjunta el vehículo de la orden, igual que el join del servicio real.
  OrdenDeTrabajo _conVehiculo(OrdenDeTrabajo orden) {
    if (orden.vehiculo != null) return orden;

    for (final vehiculo in vehiculos) {
      if (vehiculo.id == orden.vehiculoId) {
        return orden.copyWith(vehiculo: vehiculo);
      }
    }
    return orden;
  }

  @override
  Future<OrdenDeTrabajo> guardarOrden(OrdenDeTrabajo orden) async {
    final guardada = orden.copyWith(id: _siguienteId++);
    ordenes.insert(0, guardada);
    guardadas.add(orden);
    return guardada;
  }

  @override
  Future<OrdenDeTrabajo> actualizarOrden(OrdenDeTrabajo orden) async {
    guardadas.add(orden);
    return orden;
  }
}

/// Impresor falso: guarda los bytes en vez de abrir el diálogo del sistema.
class _FakeOrdenServicioService extends OrdenServicioService {
  @override
  Future<List<OrdenServicio>> obtenerPorOrden(int ordenId) async => const [];

  @override
  Future<List<OrdenServicio>> obtenerLineasRecientes({int limite = 200}) async =>
      const [];
}

class _FakeImpresor implements ImpresorService {
  Uint8List? bytes;
  String? nombre;

  @override
  Future<void> mostrar(Uint8List bytes, {required String nombre}) async {
    this.bytes = bytes;
    this.nombre = nombre;
  }
}

/// Extrae el texto legible de un PDF generado por el paquete `pdf`.
///
/// Los flujos de contenido van comprimidos con Flate: se inflan y se lee el
/// texto que el paquete escribe (`[(...)]TJ`).
///
/// Usa `dart:io` para descomprimir, así que esta prueba solo corre en la VM.
String _textoDelPdf(Uint8List bytes) {
  final texto = StringBuffer();
  final datos = bytes;
  final flujos = <String>[];

  var pos = 0;
  while (true) {
    final inicio = _indiceDe(datos, 'stream', pos);
    if (inicio < 0) break;

    final fin = _indiceDe(datos, 'endstream', inicio);
    if (fin < 0) break;

    // El contenido empieza tras "stream" y su salto de línea.
    var contenido = inicio + 'stream'.length;
    while (contenido < fin &&
        (datos[contenido] == 0x0d || datos[contenido] == 0x0a)) {
      contenido++;
    }

    // Y termina antes del salto de línea que precede a "endstream".
    var finContenido = fin;
    while (finContenido > contenido &&
        (datos[finContenido - 1] == 0x0d || datos[finContenido - 1] == 0x0a)) {
      finContenido--;
    }

    try {
      final inflado = ZLibCodec().decode(
        datos.sublist(contenido, finContenido),
      );
      final decodificado = latin1.decode(inflado, allowInvalid: true);
      flujos.add(decodificado);
      texto.write(decodificado);
    } catch (_) {
      // Los flujos que no son de contenido (las fotos) no se pueden inflar.
    }

    pos = fin + 'endstream'.length;
  }

  // Las fuentes TrueType con codificación Identity-H guardan el texto como
  // CIDs hex (<0001...>) mapeados por un ToUnicode CMap. Decodificamos esos
  // hex para que las aserciones puedan leer el contenido real.
  final mapas = <Map<String, String>>[];
  final bfchar = RegExp(r'<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]+)>');
  for (final flujo in flujos) {
    if (!flujo.contains('beginbfchar')) continue;
    final mapa = <String, String>{};
    for (final m in bfchar.allMatches(flujo)) {
      final src = m.group(1)!.toUpperCase();
      final dst = m.group(2)!;
      final runes = <int>[];
      for (var i = 0; i + 4 <= dst.length; i += 4) {
        runes.add(int.parse(dst.substring(i, i + 4), radix: 16));
      }
      if (runes.isNotEmpty) {
        mapa[src] = String.fromCharCodes(runes);
      }
    }
    if (mapa.isNotEmpty) mapas.add(mapa);
  }

  if (mapas.isNotEmpty) {
    final hex = RegExp(r'<([0-9A-Fa-f]+)>');
    // Decodifica todo el documento con CADA CMap por separado y concatena.
    // Cada fuente (regular/bold) tiene su propio ToUnicode; concatenar evita
    // mezclar por string y conserva el texto de ambas fuentes para los asserts.
    for (final mapa in mapas) {
      final sb = StringBuffer();
      var mapeado = false;
      for (final flujo in flujos) {
        for (final m in hex.allMatches(flujo)) {
          final h = m.group(1)!.toUpperCase();
          if (h.length % 4 != 0) continue;
          var fragmento = StringBuffer();
          var fragmentoMapeado = false;
          for (var i = 0; i + 4 <= h.length; i += 4) {
            final clave = h.substring(i, i + 4);
            final valor = mapa[clave];
            if (valor != null) {
              fragmento.write(valor);
              fragmentoMapeado = true;
            } else {
              // Algunos CIDs (p. ej. espacio) no aparecen en el ToUnicode.
              fragmento.write(' ');
            }
          }
          if (fragmentoMapeado) {
            if (sb.isNotEmpty) sb.write(' ');
            sb.write(fragmento.toString());
            mapeado = true;
          }
        }
      }
      if (mapeado) texto.write(sb.toString());
    }
  }

  return texto.toString();
}

/// Devuelve la posición de [texto] dentro de [datos], o -1 si no aparece.
int _indiceDe(Uint8List datos, String texto, int desde) {
  final patrono = latin1.encode(texto);

  for (var i = desde; i + patrono.length <= datos.length; i++) {
    var coincide = true;
    for (var j = 0; j < patrono.length; j++) {
      if (datos[i + j] != patrono[j]) {
        coincide = false;
        break;
      }
    }
    if (coincide) return i;
  }

  return -1;
}

/// Cuenta cuántas veces aparece [aguja] dentro de [texto].
int _apariciones(String texto, String aguja) {
  if (aguja.isEmpty) return 0;

  var total = 0;
  var pos = 0;
  while (true) {
    final found = texto.indexOf(aguja, pos);
    if (found < 0) return total;
    total++;
    pos = found + aguja.length;
  }
}
