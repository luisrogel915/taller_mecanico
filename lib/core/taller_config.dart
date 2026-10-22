/// Datos del taller que aparecen en el encabezado de los recibos en PDF.
///
/// Son los únicos datos de la empresa que la app necesita: edita
/// [TallerConfig.porDefecto] una sola vez y todos los recibos saldrán con la
/// información real del taller.
class TallerConfig {
  const TallerConfig({
    required this.nombre,
    required this.nit,
    required this.direccion,
    required this.telefono,
    required this.correo,
  });

  /// Configuración que se usa mientras no se inyecte otra.
  ///
  /// **Edita estos valores** con los datos reales del taller.
  static const TallerConfig porDefecto = TallerConfig(
    nombre: 'Taller Mecánico',
    nit: 'NIT por configurar',
    direccion: 'Dirección por configurar',
    telefono: 'Teléfono por configurar',
    correo: 'correo@taller.com',
  );

  /// Nombre comercial del taller.
  final String nombre;

  /// NIT (o identificación tributaria equivalente).
  final String nit;

  /// Dirección del taller.
  final String direccion;

  /// Teléfono de contacto.
  final String telefono;

  /// Correo de contacto.
  final String correo;

  /// Líneas de contacto del encabezado, ya formateadas.
  ///
  /// Las líneas vacías se omiten para que el recibo no muestre huecos.
  List<String> get lineasContacto => [
        if (direccion.trim().isNotEmpty) direccion.trim(),
        if (telefono.trim().isNotEmpty) 'Tel: ${telefono.trim()}',
        if (correo.trim().isNotEmpty) correo.trim(),
        if (nit.trim().isNotEmpty) 'NIT: ${nit.trim()}',
      ];
}
