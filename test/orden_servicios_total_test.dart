import 'package:flutter_test/flutter_test.dart';
import 'package:taller_mecanico/core/total_servicios.dart';
import 'package:taller_mecanico/models/estado_orden.dart';
import 'package:taller_mecanico/models/orden_de_trabajo.dart';
import 'package:taller_mecanico/models/orden_servicio.dart';

void main() {
  group('calcularTotalServicios', () {
    test('sin líneas devuelve 0', () {
      expect(calcularTotalServicios(const []), 0);
    });

    test('con una línea calcula precio por cantidad', () {
      const lineas = [
        OrdenServicio(
          ordenId: 1,
          nombre: 'Cambio de aceite',
          precio: 150,
          cantidad: 2,
        ),
      ];

      expect(calcularTotalServicios(lineas), 300);
    });

    test('con varias líneas y cantidades decimales redondea a 2 decimales', () {
      const lineas = [
        OrdenServicio(
          ordenId: 1,
          nombre: 'Diagnóstico',
          precio: 10.10,
          cantidad: 1,
        ),
        OrdenServicio(
          ordenId: 1,
          nombre: 'Mano de obra',
          precio: 20.20,
          cantidad: 1.5,
        ),
        OrdenServicio(
          ordenId: 1,
          nombre: 'Repuesto',
          precio: 0.30,
          cantidad: 3,
        ),
      ];

      // 10.10 + (20.20 * 1.5 = 30.30) + (0.30 * 3 = 0.90) = 41.30
      expect(calcularTotalServicios(lineas), 41.30);
    });

    test('anticipo mayor que el costo deja saldo negativo', () {
      const lineas = [
        OrdenServicio(
          ordenId: 1,
          nombre: 'Ajuste',
          precio: 100,
          cantidad: 1,
        ),
      ];

      final costo = calcularTotalServicios(lineas);
      final orden = OrdenDeTrabajo(
        id: 1,
        vehiculoId: 1,
        fechaDeIngreso: null,
        estado: EstadoOrden.pendiente,
        costo: costo,
        anticipo: 150,
      );

      expect(costo, 100);
      expect(orden.saldoPendiente, -50);
    });
  });

  group('redondearDinero', () {
    test('redondea a 2 decimales', () {
      expect(redondearDinero(10.999), 11.0);
      expect(redondearDinero(10.104), 10.1);
      expect(redondearDinero(0.1 + 0.2), 0.3);
    });
  });
}
