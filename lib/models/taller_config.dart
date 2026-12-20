/// Datos del taller que aparecen en el encabezado de los recibos en PDF.
///
/// No hay una configuración estática en el código: el usuario los escribe en
/// el diálogo de datos del taller cada vez que genera un recibo (puediendo
/// dejar que se guarden para no repetirlos). Esta clase es solo el contenedor
/// de esos valores.
class TallerConfig {
  /// Texto de ejemplo neutro para las condiciones de garantía.
  ///
  /// Se usa como valor inicial sugerido; el taller puede editarlo y guardarlo
  /// como predeterminado.
  static const String condicionesGarantiaEjemplo =
      'La garantía cubre únicamente defectos de mano de obra y repuestos '
      'instalados en esta orden, dentro del plazo o kilometraje indicado '
      '(lo que ocurra primero). No cubre daños por mal uso, accidentes, '
      'desgaste normal ni intervenciones de terceros.';

  const TallerConfig({
    required this.nombre,
    this.nit = '',
    this.direccion = '',
    this.telefono = '',
    this.correo = '',
    this.garantiaCondicionesDefault = '',
  });

  /// Datos vacíos: se usan la primera vez, antes de guardar nada.
  const TallerConfig.vacio() : this(nombre: '');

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

  /// Condiciones de garantía por defecto para nuevas órdenes/comprobantes.
  ///
  /// Se guarda junto con la configuración del taller cuando el usuario marca
  /// "Recordar estos datos".
  final String garantiaCondicionesDefault;

  /// Líneas de contacto del encabezado, ya formateadas.
  ///
  /// Las líneas vacías se omiten para que el recibo no muestre huecos.
  List<String> get lineasContacto => [
        if (direccion.trim().isNotEmpty) direccion.trim(),
        if (telefono.trim().isNotEmpty) 'Tel: ${telefono.trim()}',
        if (correo.trim().isNotEmpty) correo.trim(),
        if (nit.trim().isNotEmpty) 'NIT: ${nit.trim()}',
      ];

  /// Copia los datos con los campos indicados reemplazados.
  TallerConfig copyWith({
    String? nombre,
    String? nit,
    String? direccion,
    String? telefono,
    String? correo,
    String? garantiaCondicionesDefault,
  }) {
    return TallerConfig(
      nombre: nombre ?? this.nombre,
      nit: nit ?? this.nit,
      direccion: direccion ?? this.direccion,
      telefono: telefono ?? this.telefono,
      correo: correo ?? this.correo,
      garantiaCondicionesDefault:
          garantiaCondicionesDefault ?? this.garantiaCondicionesDefault,
    );
  }

  @override
  String toString() => 'TallerConfig(nombre: $nombre, nit: $nit)';
}
