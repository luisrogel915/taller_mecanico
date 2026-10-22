/// Utilidades de formato de importes.
///
/// Se usa el mismo formato en la app y en el recibo en PDF para que el
/// cliente vea siempre las cantidades igual.
library;

/// Formatea un importe con el símbolo de moneda.
///
/// El signo va delante del símbolo: un saldo negativo se muestra como
/// `-$50.00` y no como `$-50.00`.
///
/// No se usan separadores de miles: los importes se guardan tal cual en la
/// base de datos y el formato coincide con el que ya usaba la app.
String formatearDinero(double valor) {
  final signo = valor < 0 ? '-' : '';
  return '$signo\$${valor.abs().toStringAsFixed(2)}';
}
