import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _l =
    'A-Za-z\u00E1\u00E9\u00ED\u00F3\u00FA\u00F1\u00C1\u00C9\u00CD\u00D3\u00DA\u00D1';

void main() {
  test('lib y test no tienen tildes ni e\u00F1es da\u00F1adas', () {
    final reglas = <String, RegExp>{
      '? entre letras': RegExp('[$_l]\\?[$_l]'),
      '? al inicio de palabra': RegExp('[\\s\'"(]\\?[$_l]'),
      '? al final de palabra': RegExp('[$_l]\\?[\'"]'),
      'caracter de reemplazo': RegExp('\uFFFD'),
      'mojibake': RegExp('\u00C3[\u0080-\u00BF]|\u00C2[\u00A0-\u00BF]'),
    };

    final problemas = <String>[];

    for (final carpeta in ['lib', 'test']) {
      final dir = Directory(carpeta);
      if (!dir.existsSync()) continue;
      for (final entidad in dir.listSync(recursive: true)) {
        if (entidad is! File || !entidad.path.endsWith('.dart')) continue;
        if (entidad.path.endsWith('codificacion_test.dart')) continue;

        // readAsStringSync falla si el archivo no es UTF-8 valido.
        final lineas = entidad.readAsStringSync().split('\n');
        for (var i = 0; i < lineas.length; i++) {
          final linea = lineas[i];
          if (linea.contains('tildes-ok')) continue;
          for (final regla in reglas.entries) {
            final esAlFinal = regla.key == '? al final de palabra';
            if (esAlFinal && linea.contains('\u00BF')) continue;
            if (regla.value.hasMatch(linea)) {
              problemas.add(
                '${entidad.path}:${i + 1} [${regla.key}] ${linea.trim()}',
              );
              break;
            }
          }
        }
      }
    }

    expect(problemas, isEmpty, reason: problemas.join('\n'));
  });
}
