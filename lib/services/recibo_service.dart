import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../core/formato.dart';
import '../models/orden_de_trabajo.dart';
import '../models/orden_servicio.dart';
import '../models/taller_config.dart';

/// Genera el recibo en PDF de una orden de trabajo.
///
/// El recibo reúne los datos del taller, los del cliente, los del vehículo,
/// los trabajos realizados y el costo. La fuente por defecto del paquete
/// `pdf` (Helvetica) cubre las tildes y la eñe del español.
class ReciboService {
  const ReciboService();

  /// Construye el PDF de la [orden] y devuelve sus bytes.
  ///
  /// Los datos del taller se reciben en cada llamada porque los escribe el
  /// usuario en el diálogo de datos del taller, y pueden cambiar de un
  /// recibo a otro.
  ///
  /// Si la foto del vehículo no se puede descargar, el recibo se genera
  /// igualmente sin ella: la foto es un extra, no un requisito.
  ///
  /// Con [incluirContactoCliente] en `false` el recibo omite el teléfono, el
  /// correo y la dirección del cliente. Cuando está en `true`, los datos de
  /// contacto que falten tampoco se imprimen.
  /// [servicios] son las líneas de servicio de la orden. Cuando hay líneas se
  /// muestra una tabla de detalle; cuando está vacío el recibo queda igual que
  /// antes.
  Future<Uint8List> generarRecibo(
    OrdenDeTrabajo orden, {
    required TallerConfig datos,
    bool incluirContactoCliente = true,
    List<OrdenServicio> servicios = const [],
  }) async {
    final foto = await _descargarFoto(orden.vehiculo?.fotoUrl);
    final base = pw.Font.ttf(
      await rootBundle.load('assets/fonts/NotoSans-Regular.ttf'),
    );
    final bold = pw.Font.ttf(
      await rootBundle.load('assets/fonts/NotoSans-Bold.ttf'),
    );
    return _construir(
      orden,
      foto: foto,
      datos: datos,
      incluirContactoCliente: incluirContactoCliente,
      servicios: servicios,
      base: base,
      bold: bold,
    );
  }

  /// Nombre sugerido del archivo al guardar o imprimir el recibo.
  static String nombreArchivo(OrdenDeTrabajo orden) {
    final numero = orden.id ?? 'nueva';
    return 'recibo-orden-$numero.pdf';
  }

  /// Descarga la foto del vehículo. Devuelve `null` si no hay o si falla.
  Future<Uint8List?> _descargarFoto(String? url) async {
    if (url == null || url.trim().isEmpty) return null;
    try {
      final respuesta = await http.get(Uri.parse(url));
      if (respuesta.statusCode != 200) return null;
      if (respuesta.bodyBytes.isEmpty) return null;
      return respuesta.bodyBytes;
    } catch (_) {
      return null;
    }
  }

  Future<Uint8List> _construir(
    OrdenDeTrabajo orden, {
    Uint8List? foto,
    required TallerConfig datos,
    required bool incluirContactoCliente,
    required List<OrdenServicio> servicios,
    required pw.Font base,
    required pw.Font bold,
  }) async {
    final documento = pw.Document(
      title: 'Recibo de orden de trabajo',
      author: datos.nombre,
      theme: pw.ThemeData.withFont(
        base: base,
        bold: bold,
        italic: base,
        boldItalic: bold,
      ),
    );

    final vehiculo = orden.vehiculo;
    final cliente = vehiculo?.cliente;

    final filasCliente = <List<String>>[
      ['Nombre completo', _noVacio(cliente?.nombreCompleto)],
      ['NIT / C/F', _noVacio(cliente?.nit)],
    ];
    if (incluirContactoCliente) {
      _agregarSiHay(filasCliente, 'Teléfono', cliente?.telefono);
      _agregarSiHay(filasCliente, 'Correo electrónico', cliente?.correo);
      _agregarSiHay(filasCliente, 'Dirección', cliente?.direccion);
    }

    documento.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        footer: (contexto) => pw.Container(
          alignment: pw.Alignment.centerRight,
          margin: const pw.EdgeInsets.only(top: 8),
          child: pw.Text(
            'Página ${contexto.pageNumber} de ${contexto.pagesCount}',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
          ),
        ),
        build: (contexto) => [
          _encabezado(orden, datos: datos),
          _bloque('Datos de la orden', [
            ['Fecha de ingreso', _fecha(orden.fechaDeIngreso)],
            ['Fecha de entrega', _fecha(orden.fechaDeEntrega)],
            ['Estado', orden.estado.etiqueta],
            ['Kilometraje de ingreso', _kilometraje(orden.kilometraje)],
          ]),
          _bloque('Datos del cliente', filasCliente),
          _bloque('Vehículo', [
            ['Marca y modelo', _vehiculo(vehiculo?.marca, vehiculo?.modelo)],
            ['Placa', _noVacio(vehiculo?.placa)],
            ['Año', vehiculo == null ? 'No disponible' : '${vehiculo.anio}'],
          ]),
          _bloqueText(
            'Trabajos realizados',
            (orden.descripcionDelCaso ?? '').trim().isEmpty
                ? 'Sin descripción registrada.'
                : orden.descripcionDelCaso!.trim(),
          ),
          if (servicios.isNotEmpty) _seccionServicios(servicios, orden),
          _resumenCobro(orden),
          pw.SizedBox(height: 24),
          _firmas(),
          pw.SizedBox(height: 16),
          pw.Text(
            'Gracias por su confianza.',
            style: pw.TextStyle(
              fontSize: 9,
              color: PdfColors.grey700,
              fontStyle: pw.FontStyle.italic,
            ),
          ),
          if (foto != null) ...[pw.SizedBox(height: 16), _fotoVehiculo(foto)],
        ],
      ),
    );

    return documento.save();
  }

  /// Encabezado con los datos del taller y el número de orden.
  pw.Widget _encabezado(OrdenDeTrabajo orden, {required TallerConfig datos}) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    datos.nombre,
                    style: pw.TextStyle(
                      fontSize: 18,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 4),
                  for (final linea in datos.lineasContacto)
                    pw.Text(
                      linea,
                      style: const pw.TextStyle(
                        fontSize: 9,
                        color: PdfColors.grey700,
                      ),
                    ),
                ],
              ),
            ),
            pw.SizedBox(width: 12),
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 8,
              ),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.grey400),
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Column(
                children: [
                  pw.Text(
                    'RECIBO',
                    style: pw.TextStyle(
                      fontSize: 13,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.Text(
                    'Orden Nº ${orden.id ?? "-"}',
                    style: const pw.TextStyle(fontSize: 9),
                  ),
                ],
              ),
            ),
          ],
        ),
        pw.SizedBox(height: 10),
        pw.Divider(color: PdfColors.grey400, height: 1),
        pw.SizedBox(height: 12),
      ],
    );
  }

  /// Bloque con título y tabla de etiqueta / valor.
  pw.Widget _bloque(String titulo, List<List<String>> filas) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        _titulo(titulo),
        pw.Table(
          columnWidths: const {
            0: pw.FlexColumnWidth(2),
            1: pw.FlexColumnWidth(3),
          },
          children: [
            for (final fila in filas)
              pw.TableRow(
                children: [
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(
                      vertical: 3,
                      horizontal: 4,
                    ),
                    child: pw.Text(
                      fila[0],
                      style: const pw.TextStyle(
                        fontSize: 9,
                        color: PdfColors.grey700,
                      ),
                    ),
                  ),
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(
                      vertical: 3,
                      horizontal: 4,
                    ),
                    child: pw.Text(
                      fila[1],
                      style: const pw.TextStyle(fontSize: 10),
                    ),
                  ),
                ],
              ),
          ],
        ),
        pw.SizedBox(height: 14),
      ],
    );
  }

  /// Bloque con título y un párrafo largo.
  pw.Widget _bloqueText(String titulo, String texto) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        _titulo(titulo),
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 4),
          child: pw.Text(texto, style: const pw.TextStyle(fontSize: 10)),
        ),
        pw.SizedBox(height: 14),
      ],
    );
  }

  pw.Widget _titulo(String texto) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 4, left: 4),
      child: pw.Text(
        texto.toUpperCase(),
        style: pw.TextStyle(
          fontSize: 10,
          fontWeight: pw.FontWeight.bold,
          color: PdfColors.grey700,
        ),
      ),
    );
  }

  /// Tabla con el detalle de servicios de la orden.
  pw.Widget _seccionServicios(
    List<OrdenServicio> servicios,
    OrdenDeTrabajo orden,
  ) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.SizedBox(height: 10),
        pw.Text(
          'Servicios realizados',
          style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 6),
        pw.TableHelper.fromTextArray(
          border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
          headerStyle: pw.TextStyle(
            fontSize: 9,
            fontWeight: pw.FontWeight.bold,
            color: PdfColors.grey800,
          ),
          headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
          cellStyle: const pw.TextStyle(fontSize: 9),
          cellPadding: const pw.EdgeInsets.symmetric(
            horizontal: 6,
            vertical: 4,
          ),
          columnWidths: const {
            0: pw.FlexColumnWidth(3),
            1: pw.FlexColumnWidth(1),
            2: pw.FlexColumnWidth(1.4),
            3: pw.FlexColumnWidth(1.4),
          },
          cellAlignments: const {
            0: pw.Alignment.centerLeft,
            1: pw.Alignment.centerRight,
            2: pw.Alignment.centerRight,
            3: pw.Alignment.centerRight,
          },
          headers: const ['Servicio', 'Cantidad', 'Precio', 'Subtotal'],
          data: [
            for (final s in servicios)
              [
                s.nombre,
                _cantidad(s.cantidad),
                formatearDinero(s.precio),
                formatearDinero(s.precio * s.cantidad),
              ],
          ],
        ),
        pw.SizedBox(height: 4),
        pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: pw.BoxDecoration(
              color: PdfColors.grey100,
              border: pw.Border.all(color: PdfColors.grey300, width: 0.5),
            ),
            child: pw.Text(
              'Total servicios: ${formatearDinero(orden.costo)}',
              style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
            ),
          ),
        ),
      ],
    );
  }

  static String _cantidad(double valor) {
    if (valor == valor.roundToDouble()) return valor.toStringAsFixed(0);
    return valor
        .toStringAsFixed(2)
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }

  /// Recuadro con el resumen del cobro.
  ///
  /// Muestra el costo total del trabajo, el anticipo que dejó el cliente y el
  /// saldo pendiente que debe pagar al retirar el vehículo.
  pw.Widget _resumenCobro(OrdenDeTrabajo orden) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey400),
        borderRadius: pw.BorderRadius.circular(6),
      ),
      child: pw.Column(
        children: [
          _filaCobro('Costo total del trabajo', orden.costo),
          pw.SizedBox(height: 4),
          _filaCobro('Anticipo / abono recibido', orden.anticipo),
          pw.SizedBox(height: 8),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: pw.BoxDecoration(
              color: PdfColors.grey200,
              borderRadius: pw.BorderRadius.circular(4),
            ),
            child: _filaCobro(
              'SALDO PENDIENTE',
              orden.saldoPendiente,
              destacado: true,
            ),
          ),
        ],
      ),
    );
  }

  /// Fila del resumen de cobro: concepto a la izquierda, importe a la derecha.
  pw.Widget _filaCobro(
    String concepto,
    double valor, {
    bool destacado = false,
  }) {
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(
          concepto,
          style: pw.TextStyle(
            fontSize: destacado ? 11 : 10,
            fontWeight: destacado ? pw.FontWeight.bold : pw.FontWeight.normal,
          ),
        ),
        pw.Text(
          formatearDinero(valor),
          style: pw.TextStyle(
            fontSize: destacado ? 13 : 11,
            fontWeight: destacado ? pw.FontWeight.bold : pw.FontWeight.normal,
          ),
        ),
      ],
    );
  }

  /// Espacios para las firmas del cliente y del taller.
  pw.Widget _firmas() {
    return pw.Row(
      children: [
        pw.Expanded(child: _firma('Firma del cliente')),
        pw.SizedBox(width: 28),
        pw.Expanded(child: _firma('Firma del taller')),
      ],
    );
  }

  pw.Widget _firma(String etiqueta) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        pw.Container(height: 1, color: PdfColors.grey600),
        pw.SizedBox(height: 4),
        pw.Text(
          etiqueta,
          style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
        ),
      ],
    );
  }

  /// Foto del vehículo, si se pudo descargar.
  pw.Widget _fotoVehiculo(Uint8List bytes) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        _titulo('Fotografía del vehículo'),
        pw.Container(
          height: 110,
          alignment: pw.Alignment.centerLeft,
          child: pw.Image(
            pw.MemoryImage(bytes),
            height: 110,
            fit: pw.BoxFit.contain,
          ),
        ),
      ],
    );
  }

  /// Formatea una fecha como `dd/mm/yyyy`.
  static String _fecha(DateTime? fecha) {
    if (fecha == null) return 'Sin fecha';
    final dia = fecha.day.toString().padLeft(2, '0');
    final mes = fecha.month.toString().padLeft(2, '0');
    return '$dia/$mes/${fecha.year}';
  }

  /// Formatea el kilometraje de ingreso.
  static String _kilometraje(int? kilometraje) {
    if (kilometraje == null) return 'No disponible';
    return '$kilometraje km';
  }

  /// Evita que el PDF muestre "null" en los campos sin dato.
  static String _noVacio(String? valor) {
    final texto = (valor ?? '').trim();
    return texto.isEmpty ? 'No disponible' : texto;
  }

  /// Agrega una fila solo si el valor tiene contenido.
  ///
  /// Los datos de contacto del cliente son opcionales: si faltan, no se
  /// imprime la etiqueta ni una línea vacía.
  static void _agregarSiHay(
    List<List<String>> filas,
    String etiqueta,
    String? valor,
  ) {
    final texto = (valor ?? '').trim();
    if (texto.isNotEmpty) filas.add([etiqueta, texto]);
  }

  /// Une marca y modelo del vehículo.
  static String _vehiculo(String? marca, String? modelo) {
    final partes = [marca, modelo]
        .map((parte) => (parte ?? '').trim())
        .where((parte) => parte.isNotEmpty)
        .toList();
    return partes.isEmpty ? 'No disponible' : partes.join(' ');
  }
}
