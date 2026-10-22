import 'package:flutter/material.dart';

import '../core/app_exception.dart';

/// Utilidades para mostrar mensajes al usuario de forma consistente.
class AppSnack {
  const AppSnack._();

  /// Muestra un mensaje de error a partir de una excepción.
  ///
  /// Con [accion] y [onAccion] se añade un botón al SnackBar (por ejemplo,
  /// "Reintentar" cuando falla una recarga).
  static void error(
    BuildContext context,
    Object error, {
    String? accion,
    VoidCallback? onAccion,
  }) {
    final mensaje = switch (error) {
      AppException e => e.mensaje,
      _ => 'Ocurrió un error inesperado. Inténtalo de nuevo.',
    };
    _mostrar(
      context,
      mensaje,
      icono: Icons.error_outline_rounded,
      esError: true,
      accion: accion,
      onAccion: onAccion,
    );
  }

  /// Muestra un mensaje de éxito.
  static void exito(BuildContext context, String mensaje) {
    _mostrar(
      context,
      mensaje,
      icono: Icons.check_circle_outline_rounded,
      esError: false,
    );
  }

  /// Muestra un mensaje informativo.
  static void info(BuildContext context, String mensaje) {
    _mostrar(
      context,
      mensaje,
      icono: Icons.info_outline_rounded,
      esError: false,
    );
  }

  static void _mostrar(
    BuildContext context,
    String mensaje, {
    required IconData icono,
    required bool esError,
    String? accion,
    VoidCallback? onAccion,
  }) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;

    final esquema = Theme.of(context).colorScheme;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Icon(
                icono,
                color: esError ? esquema.onErrorContainer : esquema.onInverseSurface,
                size: 20,
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(mensaje)),
            ],
          ),
          action: (accion != null && onAccion != null)
              ? SnackBarAction(label: accion, onPressed: onAccion)
              : null,
          backgroundColor: esError ? esquema.errorContainer : esquema.inverseSurface,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 4),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
  }
}
