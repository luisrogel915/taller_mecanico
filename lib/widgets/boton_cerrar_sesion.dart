import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import 'app_snack.dart';
import 'confirm_dialog.dart';

/// Botón del AppBar para cerrar la sesión del taller.
///
/// Pide confirmación antes de salir y muestra el error en español si Supabase
/// no puede cerrar la sesión.
class BotonCerrarSesion extends StatelessWidget {
  const BotonCerrarSesion({super.key, required this.autenticacion});

  /// Autenticación de la que se cierra la sesión.
  final AuthService autenticacion;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: () => _cerrarSesion(context),
      icon: const Icon(Icons.logout_rounded),
      tooltip: 'Cerrar sesión',
    );
  }

  Future<void> _cerrarSesion(BuildContext context) async {
    final correo = autenticacion.correo;

    final confirmado = await confirmarAccion(
      context,
      titulo: 'Cerrar sesión',
      mensaje: (correo == null || correo.isEmpty)
          ? '¿Seguro que quieres cerrar la sesión?'
          : '¿Seguro que quieres cerrar la sesión de $correo?',
      textoConfirmar: 'Cerrar sesión',
    );
    if (!confirmado) return;

    try {
      await autenticacion.cerrarSesion();
    } catch (e) {
      if (!context.mounted) return;
      AppSnack.error(context, e);
    }
  }
}
