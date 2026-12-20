import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../core/formato.dart';
import '../models/orden_de_trabajo.dart';
import '../models/orden_servicio.dart';
import '../models/taller_config.dart';

/// Genera un comprobante de trabajo y garantía en PDF.
///
/// Es independiente del recibo: no modifica ni reutiliza código interno de
/// [ReciboService] para evitar cambios en el recibo actual.
class ComprobanteGarantiaService {
  const ComprobanteGarantiaService();

  Future<Uint8List> generarComprobante(
    OrdenDeTrabajo orden, {
    required TallerConfig datos,
    List<OrdenServicio> servicios = const [],
  }) async {
    final (regular, bold) = await _cargarFuentes();
    final fotoBytes = await _descargarFoto(orden.vehiculo?.fotoUrl);

    final doc = pw.Document(
      theme: pw.ThemeData.withFont(base: regular, bold: bold),
    );

    final cliente = orden.vehiculo?.cliente;
    final vehiculo = orden.vehiculo;

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (context) => [
          _encabezado(datos),
          pw.SizedBox(height: 18),
          _bloque('Comprobante de trabajo y garantía', [
            _fila('No. de orden', orden.id?.toString() ?? 'Sin asignar'),
            _fila('Fecha de ingreso', _fecha(orden.fechaDeIngreso)),
            _fila('Fecha de entrega', _fecha(orden.fechaDeEntrega)),
            _fila('Estado', orden.estado.etiqueta),
          ]),
          pw.SizedBox(height: 12),
          _bloque('Datos del cliente', [
            _fila('Cliente', _noVacio(cliente?.nombre, 'No registrado')),
            _fila('NIT', _noVacio(cliente?.nit, 'No registrado')),
            _fila('Teléfono', _noVacio(cliente?.telefono)),
            _fila('Correo', _noVacio(cliente?.correo)),
            _fila('Dirección', _noVacio(cliente?.direccion)),
          ]),
          pw.SizedBox(height: 12),
          _bloqueConFoto(
            'Datos del vehículo',
            [
              _fila('Placa', _noVacio(vehiculo?.placa, 'No registrada')),
              _fila('Marca', _noVacio(vehiculo?.marca, 'No registrada')),
              _fila('Modelo', _noVacio(vehiculo?.modelo, 'No registrado')),
              _fila(
                'Año',
                vehiculo?.anio == null ? 'No registrado' : vehiculo!.anio.toString(),
              ),
              _fila('Kilometraje de ingreso', _km(orden.kilometraje)),
              _fila('Kilometraje de entrega', _km(orden.kmEntrega)),
            ],
            fotoBytes: fotoBytes,
          ),
          pw.SizedBox(height: 12),
          _bloqueTexto(
            'Descripción del trabajo realizado',
            _noVacio(orden.descripcionDelCaso, 'Sin descripción registrada.'),
          ),
          if (servicios.isNotEmpty) ...[
            pw.SizedBox(height: 12),
            _bloqueServicios(servicios, total: orden.costo),
          ],
          pw.SizedBox(height: 12),
          _bloqueGarantia(orden),
          pw.SizedBox(height: 28),
          _firmas(),
        ],
      ),
    );

    return doc.save();
  }

  String nombreArchivo(OrdenDeTrabajo orden) {
    final id = orden.id?.toString() ?? 'sin-id';
    return 'comprobante-garantia-orden-$id.pdf';
  }

  Future<(pw.Font, pw.Font)> _cargarFuentes() async {
    final regular = pw.Font.ttf(
      await rootBundle.load('assets/fonts/NotoSans-Regular.ttf'),
    );
    final bold = pw.Font.ttf(
      await rootBundle.load('assets/fonts/NotoSans-Bold.ttf'),
    );
    return (regular, bold);
  }

  Future<Uint8List?> _descargarFoto(String? url) async {
    if (url == null || url.trim().isEmpty) return null;
    try {
      final respuesta = await http.get(Uri.parse(url));
      if (respuesta.statusCode != 200) return null;
      return respuesta.bodyBytes;
    } catch (_) {
      return null;
    }
  }

  static String _fecha(DateTime? fecha) {
    if (fecha == null) return 'No registrada';
    final d = fecha.day.toString().padLeft(2, '0');
    final m = fecha.month.toString().padLeft(2, '0');
    final a = fecha.year.toString().padLeft(4, '0');
    return '$d/$m/$a';
  }

  static String _km(int? valor) {
    if (valor == null) return 'No registrado';
    return '$valor km';
  }

  static String _noVacio(String? valor, [String vacio = 'No registrado']) {
    if (valor == null || valor.trim().isEmpty) return vacio;
    return valor.trim();
  }

  static String _cantidad(double valor) {
    if (valor == valor.roundToDouble()) return valor.toStringAsFixed(0);
    return valor
        .toStringAsFixed(2)
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }

  pw.Widget _encabezado(TallerConfig datos) {
    final nombre = datos.nombre.trim().isEmpty
        ? 'Taller mecánico'
        : datos.nombre.trim();
    final lineas = <String>[
      if (datos.direccion.trim().isNotEmpty) datos.direccion.trim(),
      if (datos.telefono.trim().isNotEmpty) 'Tel: ${datos.telefono.trim()}',
      if (datos.correo.trim().isNotEmpty) datos.correo.trim(),
      if (datos.nit.trim().isNotEmpty) 'NIT: ${datos.nit.trim()}',
    ];
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          nombre,
          style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
        ),
        if (lineas.isNotEmpty) ...[
          pw.SizedBox(height: 4),
          for (final linea in lineas)
            pw.Text(linea, style: const pw.TextStyle(fontSize: 10)),
        ],
        pw.SizedBox(height: 10),
        pw.Divider(),
      ],
    );
  }

  pw.Widget _bloque(String titulo, List<pw.Widget> filas) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        _titulo(titulo),
        pw.SizedBox(height: 6),
        ...filas,
      ],
    );
  }

  pw.Widget _bloqueConFoto(
    String titulo,
    List<pw.Widget> filas, {
    Uint8List? fotoBytes,
  }) {
    final detalles = pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [_titulo(titulo), pw.SizedBox(height: 6), ...filas],
    );

    if (fotoBytes == null) return detalles;

    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(child: detalles),
        pw.SizedBox(width: 12),
        pw.Container(
          width: 110,
          height: 85,
          decoration: pw.BoxDecoration(border: pw.Border.all(width: 0.5)),
          child: pw.Image(pw.MemoryImage(fotoBytes), fit: pw.BoxFit.cover),
        ),
      ],
    );
  }

  pw.Widget _bloqueTexto(String titulo, String texto) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        _titulo(titulo),
        pw.SizedBox(height: 6),
        pw.Text(texto, style: const pw.TextStyle(fontSize: 11)),
      ],
    );
  }

  pw.Widget _bloqueServicios(List<OrdenServicio> servicios, {required double total}) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        _titulo('Servicios realizados'),
        pw.SizedBox(height: 6),
        pw.Table(
          border: pw.TableBorder.all(width: 0.5, color: PdfColors.grey500),
          columnWidths: const {
            0: pw.FlexColumnWidth(4),
            1: pw.FlexColumnWidth(1.2),
            2: pw.FlexColumnWidth(1.8),
            3: pw.FlexColumnWidth(1.8),
          },
          children: [
            pw.TableRow(
              decoration: const pw.BoxDecoration(color: PdfColors.grey200),
              children: [
                _celda('Servicio', negrita: true),
                _celda('Cantidad', negrita: true),
                _celda('Precio', negrita: true),
                _celda('Subtotal', negrita: true),
              ],
            ),
            for (final s in servicios)
              pw.TableRow(
                children: [
                  _celda(s.nombre),
                  _celda(_cantidad(s.cantidad)),
                  _celda(formatearDinero(s.precio)),
                  _celda(formatearDinero(s.subtotal)),
                ],
              ),
          ],
        ),
        pw.SizedBox(height: 6),
        pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text(
            'Total: ${formatearDinero(total)}',
            style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
          ),
        ),
      ],
    );
  }

  pw.Widget _bloqueGarantia(OrdenDeTrabajo orden) {
    final tieneGarantia = orden.garantiaHasta != null;
    if (!tieneGarantia) {
      return _bloqueTexto('Garantía', 'Este trabajo no incluye garantía.');
    }

    final desde = orden.fechaDeEntrega == null
        ? 'fecha de entrega no registrada'
        : _fecha(orden.fechaDeEntrega);
    final hasta = _fecha(orden.garantiaHasta);
    final filas = <pw.Widget>[
      _fila('Vigencia', 'Desde $desde hasta $hasta'),
      if (orden.garantiaKm != null)
        _fila('Kilometraje límite', _km(orden.garantiaKm)),
      if (orden.kmEntrega != null)
        _fila('Kilometraje de entrega', _km(orden.kmEntrega)),
    ];

    final condiciones = (orden.garantiaCondiciones ?? '').trim();
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        _titulo('Garantía'),
        pw.SizedBox(height: 6),
        ...filas,
        pw.SizedBox(height: 6),
        pw.Text(
          'Condiciones:',
          style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 2),
        pw.Text(
          condiciones.isEmpty ? 'Sin condiciones especificadas.' : condiciones,
          style: const pw.TextStyle(fontSize: 10),
        ),
      ],
    );
  }

  pw.Widget _titulo(String texto) {
    return pw.Text(
      texto,
      style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
    );
  }

  pw.Widget _fila(String etiqueta, String valor) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(
            width: 150,
            child: pw.Text(
              '$etiqueta:',
              style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
            ),
          ),
          pw.Expanded(
            child: pw.Text(valor, style: const pw.TextStyle(fontSize: 10)),
          ),
        ],
      ),
    );
  }

  pw.Widget _celda(String texto, {bool negrita = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.all(4),
      child: pw.Text(
        texto,
        style: pw.TextStyle(
          fontSize: 9,
          fontWeight: negrita ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
      ),
    );
  }

  pw.Widget _firmas() {
    pw.Widget linea(String etiqueta) {
      return pw.Expanded(
        child: pw.Column(
          children: [
            pw.Container(
              margin: const pw.EdgeInsets.symmetric(horizontal: 12),
              height: 1,
              color: PdfColors.black,
            ),
            pw.SizedBox(height: 4),
            pw.Text(etiqueta, style: const pw.TextStyle(fontSize: 10)),
          ],
        ),
      );
    }

    return pw.Row(
      children: [
        linea('Firma del cliente'),
        pw.SizedBox(width: 24),
        linea('Firma del taller'),
      ],
    );
  }
}
