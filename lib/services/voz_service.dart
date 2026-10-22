import 'package:speech_to_text/speech_to_text.dart';

/// Abstracción del dictado por voz.
///
/// La interfaz existe para que los formularios se puedan probar sin depender
/// del micrófono ni del motor de reconocimiento de voz del sistema.
abstract class VozService {
  /// Prepara el motor de voz.
  ///
  /// Devuelve `false` si el servicio no está disponible en el dispositivo
  /// (por ejemplo, si falta el permiso o no hay motor de reconocimiento).
  Future<bool> inicializar();

  /// `true` si el motor de voz está listo para escuchar.
  bool get disponible;

  /// `true` mientras se está escuchando.
  bool get escuchando;

  /// Empieza a escuchar y entrega el texto reconocido en [onTexto].
  ///
  /// [onTexto] se llama con los resultados parciales y con el final.
  Future<void> escuchar({required void Function(String texto) onTexto});

  /// Detiene la escucha manteniendo lo reconocido hasta el momento.
  Future<void> detener();

  /// Cancela la escucha y libera los recursos.
  void dispose();
}

/// Implementación real con el paquete `speech_to_text`.
class SpeechToTextVozService implements VozService {
  SpeechToTextVozService({SpeechToText? motor}) : _motor = motor ?? SpeechToText();

  final SpeechToText _motor;
  bool _disponible = false;

  @override
  bool get disponible => _disponible;

  @override
  bool get escuchando => _motor.isListening;

  @override
  Future<bool> inicializar() async {
    if (_disponible) return true;
    try {
      _disponible = await _motor.initialize(
        onError: (_) => _disponible = false,
        onStatus: (_) {},
      );
    } catch (_) {
      // Sin permiso, sin motor de voz o error de la plataforma.
      _disponible = false;
    }
    return _disponible;
  }

  @override
  Future<void> escuchar({required void Function(String texto) onTexto}) async {
    if (!_disponible) return;
    try {
      await _motor.listen(
        onResult: (resultado) {
          final texto = resultado.recognizedWords;
          if (texto.trim().isNotEmpty) onTexto(texto);
        },
        listenOptions: SpeechListenOptions(
          partialResults: true,
          listenMode: ListenMode.dictation,
        ),
      );
    } catch (_) {
      _disponible = false;
    }
  }

  @override
  Future<void> detener() async {
    try {
      await _motor.stop();
    } catch (_) {
      // Nada que hacer: ya estaba parado.
    }
  }

  @override
  void dispose() {
    // `cancel` es asíncrono y en `dispose` no se puede esperar: se dispara
    // y se ignoran sus errores.
    _motor.cancel().ignore();
    _disponible = false;
  }
}

/// Doble de prueba: no usa el micrófono y devuelve el texto que se le asigne.
class VozServiceSimulado implements VozService {
  VozServiceSimulado({this.hayVoz = true});

  /// Si el servicio se considera disponible.
  final bool hayVoz;

  /// Texto que se entrega la próxima vez que se escuche.
  String? textoSimulado;

  /// `true` si se pidió escuchar.
  bool escucho = false;

  /// `true` si se pidió parar.
  bool detuve = false;

  bool _escuchando = false;

  @override
  bool get disponible => hayVoz;

  @override
  bool get escuchando => _escuchando;

  @override
  Future<bool> inicializar() async => hayVoz;

  @override
  Future<void> escuchar({required void Function(String texto) onTexto}) async {
    escucho = true;
    if (!hayVoz) return;
    _escuchando = true;
    final texto = textoSimulado;
    if (texto != null && texto.isNotEmpty) onTexto(texto);
  }

  @override
  Future<void> detener() async {
    detuve = true;
    _escuchando = false;
  }

  @override
  void dispose() {
    _escuchando = false;
  }
}
