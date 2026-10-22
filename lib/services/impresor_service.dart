import 'dart:typed_data';

import 'package:printing/printing.dart';

/// Abstracción de la vista previa de impresión.
///
/// Permite probar la generación de recibos sin abrir el diálogo del sistema.
abstract class ImpresorService {
  /// Abre la vista previa de [bytes] para imprimir o guardar.
  Future<void> mostrar(Uint8List bytes, {required String nombre});
}

/// Implementación real con el paquete `printing`.
class PrintingImpresorService implements ImpresorService {
  const PrintingImpresorService();

  @override
  Future<void> mostrar(Uint8List bytes, {required String nombre}) async {
    await Printing.layoutPdf(
      onLayout: (_) async => bytes,
      name: nombre,
    );
  }
}
