import 'package:flutter/material.dart';

/// Muestra un diálogo de confirmación antes de una acción irreversible.
///
/// Devuelve `true` solo si el usuario confirma de forma explícita.
Future<bool> confirmarAccion(
  BuildContext context, {
  required String titulo,
  required String mensaje,
  String textoConfirmar = 'Eliminar',
  String textoCancelar = 'Cancelar',
}) async {
  final resultado = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(titulo),
      content: Text(mensaje),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(textoCancelar),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(textoConfirmar),
        ),
      ],
    ),
  );

  return resultado ?? false;
}
