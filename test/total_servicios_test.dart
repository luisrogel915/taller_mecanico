import 'package:flutter_test/flutter_test.dart';
import 'package:taller_mecanico/core/total_servicios.dart';
import 'package:taller_mecanico/models/orden_servicio.dart';
import 'package:taller_mecanico/models/tipo_linea.dart';

void main() {
  group('calcularTotalServicios / calcularSubtotalPorTipo', () {
    test('solo servicios: subtotal de servicios suma y repuestos queda en 0', () {
      const lineas = [
        OrdenServicio(
          ordenId: 1,
          nombre: 'Cambio de aceite',
          precio: 100.00,
          cantidad: 1,
          tipo: TipoLinea.servicio,
        ),
        OrdenServicio(
          ordenId: 1,
          nombre: 'Alineación',
          precio: 50.50,
          cantidad: 2,
          tipo: TipoLinea.servicio,
        ),
      ];

      expect(calcularTotalServicios(lineas), 201.00);
      expect(calcularSubtotalPorTipo(lineas, TipoLinea.servicio), 201.00);
      expect(calcularSubtotalPorTipo(lineas, TipoLinea.repuesto), 0.00);
    });

    test('solo repuestos: subtotal de repuestos suma y servicios queda en 0', () {
      const lineas = [
        OrdenServicio(
          ordenId: 1,
          nombre: 'Filtro de aceite',
          precio: 35.00,
          cantidad: 2,
          tipo: TipoLinea.repuesto,
        ),
        OrdenServicio(
          ordenId: 1,
          nombre: 'Bujía',
          precio: 12.25,
          cantidad: 4,
          tipo: TipoLinea.repuesto,
        ),
      ];

      expect(calcularTotalServicios(lineas), 119.00);
      expect(calcularSubtotalPorTipo(lineas, TipoLinea.servicio), 0.00);
      expect(calcularSubtotalPorTipo(lineas, TipoLinea.repuesto), 119.00);
    });

    test('mezcla: total suma todo y subtotales separan por tipo', () {
      const lineas = [
        OrdenServicio(
          ordenId: 1,
          nombre: 'Mano de obra',
          precio: 150.00,
          cantidad: 1,
          tipo: TipoLinea.servicio,
        ),
        OrdenServicio(
          ordenId: 1,
          nombre: 'Filtro',
          precio: 30.00,
          cantidad: 2,
          tipo: TipoLinea.repuesto,
        ),
        OrdenServicio(
          ordenId: 1,
          nombre: 'Diagnóstico',
          precio: 20.00,
          cantidad: 1,
          tipo: TipoLinea.servicio,
        ),
      ];

      expect(calcularTotalServicios(lineas), 230.00);
      expect(calcularSubtotalPorTipo(lineas, TipoLinea.servicio), 170.00);
      expect(calcularSubtotalPorTipo(lineas, TipoLinea.repuesto), 60.00);
      expect(
        calcularSubtotalPorTipo(lineas, TipoLinea.servicio) +
            calcularSubtotalPorTipo(lineas, TipoLinea.repuesto),
        calcularTotalServicios(lineas),
      );
    });

    test('decimales: usa centavos enteros sin errores de punto flotante', () {
      const lineas = [
        OrdenServicio(
          ordenId: 1,
          nombre: 'Servicio A',
          precio: 0.10,
          cantidad: 3,
          tipo: TipoLinea.servicio,
        ),
        OrdenServicio(
          ordenId: 1,
          nombre: 'Repuesto B',
          precio: 19.99,
          cantidad: 3,
          tipo: TipoLinea.repuesto,
        ),
      ];

      expect(calcularTotalServicios(lineas), 60.27);
      expect(calcularSubtotalPorTipo(lineas, TipoLinea.servicio), 0.30);
      expect(calcularSubtotalPorTipo(lineas, TipoLinea.repuesto), 59.97);
    });
  });
}
