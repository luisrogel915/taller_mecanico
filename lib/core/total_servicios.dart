import '../models/orden_servicio.dart';
import '../models/tipo_linea.dart';

/// Calcula el costo total de una orden a partir de sus líneas de servicio.
///
/// Suma `precio * cantidad` de cada línea y redondea a 2 decimales usando
/// aritmética en centavos para evitar errores de punto flotante.
double calcularTotalServicios(List<OrdenServicio> lineas) {
  if (lineas.isEmpty) return 0;
  final totalCentavos = lineas.fold<int>(0, (acumulado, linea) {
    final subtotalCentavos = (linea.precio * linea.cantidad * 100).round();
    return acumulado + subtotalCentavos;
  });
  return totalCentavos / 100.0;
}

/// Calcula el subtotal de las líneas de un [tipo] (servicio o repuesto).
///
/// Usa la misma aritmética en centavos enteros que [calcularTotalServicios].
double calcularSubtotalPorTipo(List<OrdenServicio> lineas, TipoLinea tipo) {
  final totalCentavos = lineas.fold<int>(0, (acumulado, linea) {
    if (linea.tipo != tipo) return acumulado;
    final subtotalCentavos = (linea.precio * linea.cantidad * 100).round();
    return acumulado + subtotalCentavos;
  });
  return totalCentavos / 100.0;
}

/// Redondea un valor monetario a 2 decimales.
double redondearDinero(double valor) {
  return (valor * 100).round() / 100.0;
}
