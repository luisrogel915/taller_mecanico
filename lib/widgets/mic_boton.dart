import 'package:flutter/material.dart';

import '../services/voz_service.dart';

/// Botón de dictado por voz.
///
/// Si el motor de voz no está disponible en el dispositivo (falta el permiso,
/// no hay servicio de reconocimiento o la inicialización falla) el botón se
/// oculta en lugar de mostrar un error: el campo de texto sigue siendo
/// escribible a mano.
class MicBoton extends StatefulWidget {
  const MicBoton({
    super.key,
    required this.onTexto,
    this.servicio,
    this.onEstadoCambiado,
  });

  /// Se llama con el texto reconocido por el micrófono.
  final void Function(String texto) onTexto;

  /// Servicio de voz. Si es `null` se crea uno real.
  final VozService? servicio;

  /// Se llama con `true` al empezar a escuchar y con `false` al parar.
  ///
  /// Sirve para que quien usa el botón sepa cuándo empieza una nueva
  /// transcripción.
  final ValueChanged<bool>? onEstadoCambiado;

  @override
  State<MicBoton> createState() => _MicBotonState();
}

class _MicBotonState extends State<MicBoton> {
  late final VozService _servicio =
      widget.servicio ?? SpeechToTextVozService();

  /// `true` cuando el servicio se creó aquí y hay que liberarlo.
  late final bool _servicioPropio = widget.servicio == null;

  bool _preparando = true;
  bool _disponible = false;
  bool _escuchando = false;

  @override
  void initState() {
    super.initState();
    _preparar();
  }

  @override
  void dispose() {
    if (_servicioPropio) _servicio.dispose();
    super.dispose();
  }

  Future<void> _preparar() async {
    final disponible = await _servicio.inicializar();
    if (!mounted) return;
    setState(() {
      _disponible = disponible;
      _preparando = false;
    });
  }

  Future<void> _alternar() async {
    if (_escuchando) {
      await _servicio.detener();
      if (mounted) setState(() => _escuchando = false);
      widget.onEstadoCambiado?.call(false);
      return;
    }

    setState(() => _escuchando = true);
    widget.onEstadoCambiado?.call(true);
    await _servicio.escuchar(
      onTexto: (texto) {
        if (!mounted) return;
        widget.onTexto(texto);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_preparando) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }

    if (!_disponible) return const SizedBox.shrink();

    final esquema = Theme.of(context).colorScheme;

    return IconButton(
      onPressed: _alternar,
      tooltip: _escuchando ? 'Detener dictado' : 'Dictar con la voz',
      icon: Icon(
        _escuchando ? Icons.stop_rounded : Icons.mic_rounded,
        color: _escuchando ? esquema.error : null,
      ),
    );
  }
}
