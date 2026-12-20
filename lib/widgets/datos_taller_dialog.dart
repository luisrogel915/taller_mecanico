import 'package:flutter/material.dart';

import '../models/taller_config.dart';
import '../services/taller_service.dart';

/// Resultado del formulario de datos del taller.
class DatosTallerResultado {
  const DatosTallerResultado({
    required this.config,
    required this.recordar,
    required this.incluirContactoCliente,
  });

  /// Datos que se usaron en el recibo/comprobante.
  final TallerConfig config;

  /// `true` si el usuario pidió que los datos se guarden para la próxima vez.
  final bool recordar;

  /// `true` si el recibo debe incluir el teléfono, el correo y la dirección
  /// del cliente.
  ///
  /// No se guarda entre recibos: la casilla vuelve marcada cada vez para no
  /// omitir el contacto por error.
  final bool incluirContactoCliente;
}

/// Pide los datos del taller y devuelve los confirmados.
///
/// Antes de abrir el diálogo se cargan los datos guardados, para que el
/// usuario solo tenga que editarlos si cambian. Si el usuario pide
/// recordarlos, se guardan; si no, lo que había guardado antes se conserva
/// intacto.
///
/// Devuelve `null` si el usuario cancela el diálogo.
Future<DatosTallerResultado?> pedirDatosTaller(
  BuildContext context, {
  required TallerService tallerService,
  String titulo = 'Datos del taller',
  String textoConfirmar = 'Generar recibo',
}) async {
  final inicial = await tallerService.cargar();
  if (!context.mounted) return null;

  return showDialog<DatosTallerResultado>(
    context: context,
    builder: (dialogContext) => _DatosTallerDialog(
      inicial: inicial,
      titulo: titulo,
      textoConfirmar: textoConfirmar,
      onConfirmar: (resultado) async {
        if (resultado.recordar) {
          try {
            await tallerService.guardar(resultado.config);
          } catch (_) {
            // Guardar los datos es un extra: si falla, el recibo se genera
            // igualmente con lo que el usuario escribió.
          }
        }
        if (dialogContext.mounted) {
          Navigator.of(dialogContext).pop(resultado);
        }
      },
    ),
  );
}

/// Diálogo con el formulario rápido de los datos del taller.
class _DatosTallerDialog extends StatefulWidget {
  const _DatosTallerDialog({
    required this.inicial,
    required this.onConfirmar,
    required this.titulo,
    required this.textoConfirmar,
  });

  /// Datos con los que se precarga el formulario.
  final TallerConfig inicial;

  /// Callback con los datos confirmados por el usuario.
  final Future<void> Function(DatosTallerResultado resultado) onConfirmar;

  final String titulo;
  final String textoConfirmar;

  @override
  State<_DatosTallerDialog> createState() => _DatosTallerDialogState();
}

class _DatosTallerDialogState extends State<_DatosTallerDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  late final TextEditingController _nombre =
      TextEditingController(text: widget.inicial.nombre);
  late final TextEditingController _nit =
      TextEditingController(text: widget.inicial.nit);
  late final TextEditingController _direccion =
      TextEditingController(text: widget.inicial.direccion);
  late final TextEditingController _telefono =
      TextEditingController(text: widget.inicial.telefono);
  late final TextEditingController _correo =
      TextEditingController(text: widget.inicial.correo);
  late final TextEditingController _garantiaCondiciones =
      TextEditingController(text: widget.inicial.garantiaCondicionesDefault);

  /// Si los datos se guardan para la próxima vez.
  bool _recordar = true;

  /// Si el recibo incluye el contacto del cliente.
  ///
  /// Es una decisión de cada recibo, no una preferencia guardada.
  bool _incluirContactoCliente = true;

  @override
  void dispose() {
    _nombre.dispose();
    _nit.dispose();
    _direccion.dispose();
    _telefono.dispose();
    _correo.dispose();
    _garantiaCondiciones.dispose();
    super.dispose();
  }

  /// Valida el formulario y avisa al padre con los datos escritos.
  Future<void> _confirmar() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final config = TallerConfig(
      nombre: _nombre.text.trim(),
      nit: _nit.text.trim(),
      direccion: _direccion.text.trim(),
      telefono: _telefono.text.trim(),
      correo: _correo.text.trim(),
      garantiaCondicionesDefault: _garantiaCondiciones.text.trim(),
    );

    await widget.onConfirmar(
      DatosTallerResultado(
        config: config,
        recordar: _recordar,
        incluirContactoCliente: _incluirContactoCliente,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: Text(widget.titulo),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                key: const Key('datos-taller-nombre'),
                controller: _nombre,
                autofocus: true,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Nombre del taller',
                  border: OutlineInputBorder(),
                ),
                validator: (valor) =>
                    (valor ?? '').trim().isEmpty
                        ? 'El nombre del taller es obligatorio'
                        : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('datos-taller-nit'),
                controller: _nit,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'NIT',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('datos-taller-direccion'),
                controller: _direccion,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Dirección',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('datos-taller-telefono'),
                controller: _telefono,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Teléfono',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('datos-taller-correo'),
                controller: _correo,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Correo (opcional)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Checkbox(
                    key: const Key('datos-taller-contacto-cliente'),
                    value: _incluirContactoCliente,
                    onChanged: (valor) =>
                        setState(() => _incluirContactoCliente = valor ?? true),
                  ),
                  const SizedBox(width: 4),
                  const Expanded(
                    child: Text(
                      'Incluir datos de contacto del cliente '
                      '(teléfono, correo, dirección)',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Checkbox(
                    key: const Key('datos-taller-recordar'),
                    value: _recordar,
                    onChanged: (valor) =>
                        setState(() => _recordar = valor ?? false),
                  ),
                  const SizedBox(width: 4),
                  const Expanded(
                    child: Text('Recordar estos datos'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('datos-taller-garantia-condiciones'),
                controller: _garantiaCondiciones,
                minLines: 2,
                maxLines: 4,
                textInputAction: TextInputAction.newline,
                decoration: const InputDecoration(
                  labelText: 'Condiciones de garantía por defecto',
                  helperText:
                      'Se precargan en órdenes nuevas. Puedes editarlas.',
                  border: OutlineInputBorder(),
                  alignLabelWithHint: true,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _confirmar,
          child: Text(widget.textoConfirmar),
        ),
      ],
    );
  }
}
