import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

/// Selector de la foto del vehículo.
///
/// Muestra la foto actual (la recién elegida en el dispositivo o la que ya
/// está guardada en el servidor) y ofrece las opciones de tomar una foto,
/// elegirla de la galería o quitarla.
class SelectorFoto extends StatelessWidget {
  const SelectorFoto({
    super.key,
    required this.fotoUrl,
    required this.archivoLocal,
    required this.onCamara,
    required this.onGaleria,
    required this.onQuitar,
    this.cargando = false,
  });

  /// URL pública de la foto ya guardada en el servidor.
  final String? fotoUrl;

  /// Archivo elegido en el dispositivo y todavía no subido.
  final XFile? archivoLocal;

  /// Pide abrir la cámara.
  final VoidCallback onCamara;

  /// Pide abrir la galería.
  final VoidCallback onGaleria;

  /// Pide quitar la foto.
  final VoidCallback onQuitar;

  /// `true` mientras se está subiendo la foto.
  final bool cargando;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _miniatura(tema),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Foto del vehículo',
                    style: tema.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _descripcion(),
                    style: tema.textTheme.bodySmall?.copyWith(
                      color: tema.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: cargando ? null : onCamara,
                        icon: const Icon(Icons.photo_camera_outlined, size: 18),
                        label: const Text('Cámara'),
                      ),
                      OutlinedButton.icon(
                        onPressed: cargando ? null : onGaleria,
                        icon: const Icon(Icons.photo_library_outlined, size: 18),
                        label: const Text('Galería'),
                      ),
                      if (_tieneFoto)
                        OutlinedButton.icon(
                          onPressed: cargando ? null : onQuitar,
                          icon: const Icon(Icons.delete_outline_rounded, size: 18),
                          label: const Text('Quitar'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        if (cargando) ...[
          const SizedBox(height: 12),
          const LinearProgressIndicator(),
        ],
      ],
    );
  }

  bool get _tieneFoto =>
      archivoLocal != null || (fotoUrl != null && fotoUrl!.isNotEmpty);

  /// Texto que explica el estado actual de la foto.
  String _descripcion() {
    if (archivoLocal != null) {
      return 'Se subirá al guardar el vehículo.';
    }
    if (_tieneFoto) return 'Foto guardada en el servidor.';
    return 'Opcional. Sirve para identificar el vehículo.';
  }

  /// Miniatura con la foto actual o un icono de coche.
  Widget _miniatura(ThemeData tema) {
    final esquema = tema.colorScheme;

    final Widget contenido;
    if (archivoLocal != null) {
      contenido = _ImagenLocal(archivo: archivoLocal!);
    } else if (fotoUrl != null && fotoUrl!.isNotEmpty) {
      contenido = Image.network(
        fotoUrl!,
        width: 96,
        height: 96,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _icono(esquema),
        loadingBuilder: (context, child, progreso) => progreso == null
            ? child
            : const Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
      );
    } else {
      contenido = _icono(esquema);
    }

    return Container(
      width: 96,
      height: 96,
      decoration: BoxDecoration(
        color: esquema.secondaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      clipBehavior: Clip.antiAlias,
      child: contenido,
    );
  }

  Widget _icono(ColorScheme esquema) {
    return Center(
      child: Icon(
        Icons.directions_car_filled_outlined,
        color: esquema.onSecondaryContainer,
        size: 36,
      ),
    );
  }
}

/// Muestra la imagen elegida en el dispositivo.
///
/// Los bytes se leen una sola vez y se guardan en memoria: así la miniatura
/// no vuelve a leer el archivo en cada reconstrucción de la pantalla.
class _ImagenLocal extends StatefulWidget {
  const _ImagenLocal({required this.archivo});

  final XFile archivo;

  @override
  State<_ImagenLocal> createState() => _ImagenLocalState();
}

class _ImagenLocalState extends State<_ImagenLocal> {
  late final Future<Uint8List> _bytes = widget.archivo.readAsBytes();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List>(
      future: _bytes,
      builder: (context, snapshot) {
        final bytes = snapshot.data;
        if (bytes == null) {
          return const Center(
            child: SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          );
        }
        return Image.memory(
          bytes,
          width: 96,
          height: 96,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stack) => const Center(
            child: Icon(Icons.broken_image_outlined),
          ),
        );
      },
    );
  }
}
