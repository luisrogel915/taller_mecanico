/// Utilidades para el filtrado instantáneo de los listados.
///
/// El filtrado es local: se aplica sobre los datos que ya están cargados, sin
/// volver a preguntar al servidor. Por eso el texto se normaliza (minúsculas
/// y sin acentos) para que "perez" encuentre a "Pérez".
library;

/// Equivalencias de las letras acentuadas y la eñe.
const Map<String, String> _sinAcento = {
  'á': 'a',
  'à': 'a',
  'ä': 'a',
  'â': 'a',
  'ã': 'a',
  'å': 'a',
  'é': 'e',
  'è': 'e',
  'ë': 'e',
  'ê': 'e',
  'í': 'i',
  'ì': 'i',
  'ï': 'i',
  'î': 'i',
  'ó': 'o',
  'ò': 'o',
  'ö': 'o',
  'ô': 'o',
  'õ': 'o',
  'ú': 'u',
  'ù': 'u',
  'ü': 'u',
  'û': 'u',
  'ñ': 'n',
  'ç': 'c',
};

/// Quita mayúsculas y acentos de [texto] para poder compararlo.
///
/// No se usa la normalización Unicode porque el SDK de Dart no la trae de
/// serie: se aplica una tabla de equivalencias que cubre el español.
String normalizarTexto(String texto) {
  final minusculas = texto.toLowerCase();
  return minusculas.replaceAllMapped(
    RegExp('[áàäâãåéèëêíìïîóòöôõúùüûñç]'),
    (coincidencia) {
      final letra = coincidencia.group(0) ?? '';
      return _sinAcento[letra] ?? letra;
    },
  );
}

/// Indica si algún campo de un registro contiene el texto buscado.
///
/// Una búsqueda vacía coincide con todo. La comparación ignora mayúsculas y
/// acentos, así que "perez" encuentra a "Pérez" y "PEREZ" también.
bool coincideConBusqueda(String consulta, Iterable<String?> campos) {
  final objetivo = normalizarTexto(consulta.trim());
  if (objetivo.isEmpty) return true;

  for (final campo in campos) {
    if (campo == null) continue;
    if (normalizarTexto(campo).contains(objetivo)) return true;
  }
  return false;
}
