import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taller_mecanico/core/formato.dart';
import 'package:taller_mecanico/models/estado_orden.dart';
import 'package:taller_mecanico/models/orden_de_trabajo.dart';
import 'package:taller_mecanico/models/orden_servicio.dart';
import 'package:taller_mecanico/models/vehiculo.dart';
import 'package:taller_mecanico/models/taller_config.dart';
import 'package:taller_mecanico/screens/ordenes/orden_form_screen.dart';
import 'package:taller_mecanico/services/comprobante_garantia_service.dart';
import 'package:taller_mecanico/services/orden_de_trabajo_service.dart';
import 'package:taller_mecanico/services/orden_servicio_service.dart';
import 'package:taller_mecanico/services/servicio_service.dart';
import 'package:taller_mecanico/services/taller_service.dart';
import 'package:taller_mecanico/services/vehiculo_service.dart';
import 'package:taller_mecanico/services/voz_service.dart';
import 'package:taller_mecanico/models/servicio.dart';

OrdenDeTrabajo _ordenBase({
  int? id = 10,
  DateTime? garantiaHasta,
  int? garantiaKm,
  String? garantiaCondiciones,
  int? kmEntrega,
  DateTime? fechaEntrega,
  int? kilometraje,
  String? descripcion,
}) {
  return OrdenDeTrabajo(
    id: id,
    vehiculoId: 3,
    fechaDeIngreso: DateTime(2026, 5, 10),
    fechaDeEntrega: fechaEntrega ?? DateTime(2026, 5, 12),
    estado: EstadoOrden.entregado,
    costo: 250000,
    anticipo: 50000,
    kilometraje: kilometraje ?? 45200,
    descripcionDelCaso: descripcion ?? 'Cambio de embrague y ajuste general',
    garantiaHasta: garantiaHasta,
    garantiaKm: garantiaKm,
    garantiaCondiciones: garantiaCondiciones,
    kmEntrega: kmEntrega,
    vehiculo: Vehiculo(
      id: 3,
      clienteId: 1,
      marca: 'Renault',
      modelo: 'Logan',
      anio: 2018,
      placa: 'ABC123',
      cliente: null,
    ),
  );
}

const _datosTaller = TallerConfig(
  nombre: 'Taller Don José',
  nit: '900123',
  direccion: 'Calle 10 #1-20',
  telefono: '3001234567',
);

class _FakeOrdenService implements OrdenDeTrabajoService {
  OrdenDeTrabajo? guardada;
  OrdenDeTrabajo? actualizada;

  @override
  bool get hayColumnasNuevas => true;

  @override
  Future<OrdenDeTrabajo> guardarOrden(OrdenDeTrabajo orden) async {
    guardada = orden;
    return orden.copyWith(id: 99);
  }

  @override
  Future<OrdenDeTrabajo> actualizarOrden(OrdenDeTrabajo orden) async {
    actualizada = orden;
    return orden;
  }

  @override
  Future<void> actualizarCosto(int id, double costo) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeVehiculoService implements VehiculoService {
  _FakeVehiculoService(this._vehiculos);
  final List<Vehiculo> _vehiculos;

  @override
  Future<List<Vehiculo>> obtenerVehiculos() async => _vehiculos;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeOrdenServicioService implements OrdenServicioService {
  @override
  Future<List<OrdenServicio>> obtenerPorOrden(int ordenId) async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeServicioService implements ServicioService {
  @override
  Future<List<Servicio>> obtenerServiciosActivos() async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('Garantía Parte 5 - modelo', () {
    test('toMap/fromMap conserva campos de garantía', () {
      final orden = _ordenBase(
        id: null,
        garantiaHasta: DateTime(2026, 8, 12),
        garantiaKm: 5000,
        garantiaCondiciones: 'Cubre mano de obra.',
        kmEntrega: 45300,
      );
      final map = orden.toMap();
      expect(map['garantia_hasta'], '2026-08-12');
      expect(map['garantia_km'], 5000);
      expect(map['garantia_condiciones'], 'Cubre mano de obra.');
      expect(map['km_entrega'], 45300);
      expect(map.containsKey('id'), isFalse);

      final reconstruida = OrdenDeTrabajo.fromMap({
        ...map,
        'id': 10,
        'vehiculo_id': 3,
        'fecha_de_ingreso': '2026-05-10',
        'estado': 'entregado',
        'costo': 250000,
        'anticipo': 50000,
      });
      expect(reconstruida.garantiaHasta, DateTime(2026, 8, 12));
      expect(reconstruida.garantiaKm, 5000);
      expect(reconstruida.garantiaCondiciones, 'Cubre mano de obra.');
      expect(reconstruida.kmEntrega, 45300);
    });

    test('orden vieja sin garantía se reconstruye con nulls', () {
      final orden = OrdenDeTrabajo.fromMap({
        'id': 1,
        'vehiculo_id': 2,
        'fecha_de_ingreso': '2024-01-01',
        'estado': 'pendiente',
        'costo': 100,
        'anticipo': 0,
      });
      expect(orden.garantiaHasta, isNull);
      expect(orden.garantiaKm, isNull);
      expect(orden.garantiaCondiciones, isNull);
      expect(orden.kmEntrega, isNull);
    });
  });

  group('ComprobanteGarantiaService', () {
    testWidgets('genera comprobante con garantía y kilometraje', (
      tester,
    ) async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final service = ComprobanteGarantiaService();
      final orden = _ordenBase(
        garantiaHasta: DateTime(2026, 8, 12),
        garantiaKm: 5000,
        garantiaCondiciones: 'Cubre mano de obra y repuestos instalados.',
        kmEntrega: 45300,
      );
      final bytes = await service.generarComprobante(
        orden,
        datos: _datosTaller,
        servicios: const [
          OrdenServicio(
            ordenId: 10,
            nombre: 'Cambio de embrague',
            precio: 200000,
            cantidad: 1,
          ),
          OrdenServicio(
            ordenId: 10,
            nombre: 'Ajuste general',
            precio: 50000,
            cantidad: 1,
          ),
        ],
      );
      final texto = _textoDelPdf(bytes);

      expect(texto, contains('Comprobante de trabajo y garantía'));
      expect(texto, contains('Taller Don José'));
      expect(texto, contains('ABC123'));
      expect(texto, contains('Cambio de embrague'));
      expect(texto, contains(formatearDinero(250000)));
      expect(texto, contains('Desde'));
      expect(texto, contains('12/05/2026')); // entrega
      expect(texto, contains('12/08/2026')); // garantia hasta
      expect(texto, contains('5000 km'));
      expect(texto, contains('45300 km'));
      expect(texto, contains('Cubre mano de obra y repuestos instalados.'));
      expect(texto, isNot(contains('Este trabajo no incluye garantía')));
    });

    testWidgets('sin garantía muestra mensaje de no garantía', (tester) async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final service = ComprobanteGarantiaService();
      final orden = _ordenBase(garantiaHasta: null, garantiaCondiciones: null);

      final bytes = await service.generarComprobante(
        orden,
        datos: _datosTaller,
        servicios: const [],
      );
      final texto = _textoDelPdf(bytes);

      expect(texto, contains('Comprobante de trabajo y garantía'));
      expect(texto, contains('Este trabajo no incluye garantía'));
      expect(texto, isNot(contains('Vigencia')));
    });

    testWidgets(
      'incluye los títulos Garantía y Descripción del trabajo realizado',
      (tester) async {
        TestWidgetsFlutterBinding.ensureInitialized();
        final service = ComprobanteGarantiaService();
        final orden = _ordenBase(
          garantiaHasta: DateTime(2026, 8, 12),
          garantiaCondiciones: 'Condición de prueba',
        );

        final bytes = await service.generarComprobante(
          orden,
          datos: _datosTaller,
          servicios: const [],
        );
        final texto = _textoDelPdf(bytes);

        expect(texto, contains('Garantía'));
        expect(texto, contains('Descripción del trabajo realizado'));
      },
    );

    testWidgets('soporta tildes y ñ en condiciones/nombres', (tester) async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final service = ComprobanteGarantiaService();
      final orden = _ordenBase(
        garantiaHasta: DateTime(2026, 9, 1),
        garantiaCondiciones:
            'Garantía sólo por reparación eléctrica/mañana. Ñandú.',
        kmEntrega: 1000,
        descripcion: 'Revisión eléctrica',
      );
      final bytes = await service.generarComprobante(
        orden,
        datos: const TallerConfig(
          nombre: 'Taller Ñandú',
          direccion: 'Calle Güemes',
        ),
        servicios: const [
          OrdenServicio(
            ordenId: 10,
            nombre: 'Revisión eléctrica',
            precio: 1000,
            cantidad: 1,
          ),
        ],
      );
      final texto = _textoDelPdf(bytes);
      expect(texto, contains('Taller Ñandú'));
      expect(texto, contains('Revisión eléctrica'));
      expect(
        texto,
        contains('Garantía sólo por reparación eléctrica/mañana. Ñandú.'),
      );
    });
  });

  group('OrdenFormScreen garantía', () {
    testWidgets('carga campos de garantía existentes', (tester) async {
      final vehiculo = Vehiculo(
        id: 3,
        clienteId: 1,
        marca: 'Renault',
        modelo: 'Logan',
        anio: 2018,
        placa: 'ABC123',
      );
      final orden = _ordenBase(
        garantiaHasta: DateTime(2026, 8, 12),
        garantiaKm: 5000,
        garantiaCondiciones: 'Condición guardada',
        kmEntrega: 45300,
      );

      await tester.binding.setSurfaceSize(const Size(800, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          home: OrdenFormScreen(
            orden: orden,
            ordenService: _FakeOrdenService(),
            vehiculoService: _FakeVehiculoService([vehiculo]),
            vozService: VozServiceSimulado(hayVoz: false),
            tallerService: TallerServiceEnMemoria(
              const TallerConfig(nombre: 'Taller'),
            ),
            ordenServicioService: _FakeOrdenServicioService(),
            servicioService: _FakeServicioService(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('campo-km-entrega')), findsOneWidget);
      expect(find.text('45300'), findsWidgets);
      expect(find.text('5000'), findsWidgets);
      expect(find.text('Condición guardada'), findsOneWidget);
      expect(find.textContaining('12/08/2026'), findsOneWidget);
    });

    testWidgets('guarda campos de garantía nuevos', (tester) async {
      final vehiculo = Vehiculo(
        id: 3,
        clienteId: 1,
        marca: 'Renault',
        modelo: 'Logan',
        anio: 2018,
        placa: 'ABC123',
      );
      final fake = _FakeOrdenService();
      final orden = _ordenBase(
        garantiaHasta: null,
        garantiaKm: null,
        garantiaCondiciones: null,
        kmEntrega: null,
      );

      await tester.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          home: OrdenFormScreen(
            orden: orden,
            ordenService: fake,
            vehiculoService: _FakeVehiculoService([vehiculo]),
            vozService: VozServiceSimulado(hayVoz: false),
            tallerService: TallerServiceEnMemoria(
              const TallerConfig(nombre: 'Taller'),
            ),
            ordenServicioService: _FakeOrdenServicioService(),
            servicioService: _FakeServicioService(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('campo-km-entrega')),
        '46000',
      );
      await tester.enterText(
        find.byKey(const Key('campo-garantia-km')),
        '3000',
      );
      await tester.enterText(
        find.byKey(const Key('campo-garantia-condiciones')),
        'Garantía de 90 días.',
      );
      await tester.tap(find.byKey(const Key('garantia-90-dias')));
      await tester.pumpAndSettle();

      final guardar = find.text('Guardar cambios');
      await tester.scrollUntilVisible(
        guardar,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(guardar);
      await tester.pumpAndSettle();

      expect(fake.actualizada, isNotNull);
      expect(fake.actualizada!.kmEntrega, 46000);
      expect(fake.actualizada!.garantiaKm, 3000);
      expect(fake.actualizada!.garantiaCondiciones, 'Garantía de 90 días.');
      expect(fake.actualizada!.garantiaHasta, isNotNull);
      final esperado = DateTime(
        DateTime.now().year,
        DateTime.now().month,
        DateTime.now().day,
      ).add(const Duration(days: 90));
      expect(fake.actualizada!.garantiaHasta!.year, esperado.year);
      expect(fake.actualizada!.garantiaHasta!.month, esperado.month);
      expect(fake.actualizada!.garantiaHasta!.day, esperado.day);
    });

    testWidgets('permite guardar fecha de garantía pasada si no se modificó', (
      tester,
    ) async {
      final vehiculo = Vehiculo(
        id: 3,
        clienteId: 1,
        marca: 'Renault',
        modelo: 'Logan',
        anio: 2018,
        placa: 'ABC123',
      );
      final fake = _FakeOrdenService();
      final orden = _ordenBase(
        garantiaHasta: DateTime(2020, 1, 1), // pasada, pero ya venía guardada
        garantiaKm: 1000,
        garantiaCondiciones: 'Condición vieja',
        kmEntrega: 10000,
      );

      await tester.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          home: OrdenFormScreen(
            orden: orden,
            ordenService: fake,
            vehiculoService: _FakeVehiculoService([vehiculo]),
            vozService: VozServiceSimulado(hayVoz: false),
            tallerService: TallerServiceEnMemoria(
              const TallerConfig(nombre: 'Taller'),
            ),
            ordenServicioService: _FakeOrdenServicioService(),
            servicioService: _FakeServicioService(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final guardar = find.text('Guardar cambios');
      await tester.scrollUntilVisible(
        guardar,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(guardar);
      await tester.pumpAndSettle();

      expect(fake.actualizada, isNotNull);
      expect(fake.actualizada!.garantiaHasta, DateTime(2020, 1, 1));
    });
  });
}

String _textoDelPdf(Uint8List datos) {
  final texto = StringBuffer();
  final flujos = <String>[];
  final stream = latin1.encode('stream');
  final endStream = latin1.encode('endstream');

  var pos = 0;
  while (true) {
    final inicio = _indexOfBytes(datos, stream, pos);
    if (inicio < 0) break;
    final fin = _indexOfBytes(datos, endStream, inicio);
    if (fin < 0) break;

    var contenido = inicio + stream.length;
    while (contenido < fin &&
        (datos[contenido] == 0x0d || datos[contenido] == 0x0a)) {
      contenido++;
    }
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
    } catch (_) {}
    pos = fin + endStream.length;
  }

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
      if (runes.isNotEmpty) mapa[src] = String.fromCharCodes(runes);
    }
    if (mapa.isNotEmpty) mapas.add(mapa);
  }

  if (mapas.isNotEmpty) {
    final hex = RegExp(r'<([0-9A-Fa-f]+)>');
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

int _indexOfBytes(Uint8List data, List<int> pattern, int start) {
  for (var i = start; i + pattern.length <= data.length; i++) {
    var ok = true;
    for (var j = 0; j < pattern.length; j++) {
      if (data[i + j] != pattern[j]) {
        ok = false;
        break;
      }
    }
    if (ok) return i;
  }
  return -1;
}
