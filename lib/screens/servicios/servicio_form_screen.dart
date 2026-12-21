import 'package:flutter/material.dart';

import '../../models/servicio.dart';
import '../../models/tipo_linea.dart';
import '../../services/servicio_service.dart';
import '../../widgets/app_snack.dart';

/// Formulario para crear o editar un servicio.
///
/// Devuelve el servicio guardado mediante [Navigator.pop].
class ServicioFormScreen extends StatefulWidget {
  const ServicioFormScreen({super.key, this.servicio, this.servicioService});

  /// Servicio a editar. `null` para crear uno nuevo.
  final Servicio? servicio;

  /// Servicio de datos. Se crea uno por defecto si no se inyecta.
  final ServicioService? servicioService;

  @override
  State<ServicioFormScreen> createState() => _ServicioFormScreenState();
}

class _ServicioFormScreenState extends State<ServicioFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final ServicioService _servicio =
      widget.servicioService ?? ServicioService();

  late final TextEditingController _nombre =
      TextEditingController(text: widget.servicio?.nombre ?? '');
  late final TextEditingController _descripcion =
      TextEditingController(text: widget.servicio?.descripcion ?? '');
  late final TextEditingController _precioBase = TextEditingController(
    text: widget.servicio == null
        ? ''
        : _formatearPrecio(widget.servicio!.precioBase),
  );

  late TipoLinea _tipo = widget.servicio?.tipo ?? TipoLinea.servicio;
  bool _guardando = false;

  @override
  void dispose() {
    _nombre.dispose();
    _descripcion.dispose();
    _precioBase.dispose();
    super.dispose();
  }

  bool get _esEdicion => widget.servicio != null;

  /// Formatea el precio para edición sin forzar decimales innecesarios.
  static String _formatearPrecio(double valor) {
    if (valor == valor.roundToDouble()) {
      return valor.toStringAsFixed(0);
    }
    return valor.toStringAsFixed(2);
  }

  Future<void> _guardar() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _guardando = true);

    final descripcion = _descripcion.text.trim();
    final precio = double.parse(_precioBase.text.trim().replaceAll(',', '.'));

    final servicio = Servicio(
      id: widget.servicio?.id,
      nombre: _nombre.text.trim(),
      descripcion: descripcion.isEmpty ? null : descripcion,
      precioBase: precio,
      activo: widget.servicio?.activo ?? true,
      tipo: _tipo,
    );

    try {
      final guardado = _esEdicion
          ? await _servicio.actualizarServicio(servicio)
          : await _servicio.guardarServicio(servicio);

      if (!mounted) return;

      // El mensaje de éxito lo muestra el listado, que es quien recarga los
      // datos al volver de este formulario.
      Navigator.of(context).pop(guardado);
    } catch (e) {
      if (!mounted) return;
      setState(() => _guardando = false);
      AppSnack.error(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_esEdicion ? 'Editar servicio' : 'Nuevo servicio'),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [
              Text(
                'Tipo',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 8),
              SegmentedButton<TipoLinea>(
                key: const Key('campo-tipo-servicio'),
                segments: const [
                  ButtonSegment<TipoLinea>(
                    value: TipoLinea.servicio,
                    label: Text('Servicio'),
                    icon: Icon(Icons.home_repair_service_outlined),
                  ),
                  ButtonSegment<TipoLinea>(
                    value: TipoLinea.repuesto,
                    label: Text('Repuesto'),
                    icon: Icon(Icons.settings_suggest_outlined),
                  ),
                ],
                selected: {_tipo},
                onSelectionChanged: (seleccion) {
                  setState(() => _tipo = seleccion.first);
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const Key('campo-nombre'),
                controller: _nombre,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Nombre *',
                  prefixIcon: Icon(Icons.home_repair_service_outlined),
                ),
                validator: (valor) {
                  if (valor == null || valor.trim().isEmpty) {
                    return 'El nombre es obligatorio';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const Key('campo-descripcion'),
                controller: _descripcion,
                textCapitalization: TextCapitalization.sentences,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Descripción',
                  prefixIcon: Icon(Icons.notes_outlined),
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const Key('campo-precio-base'),
                controller: _precioBase,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Precio base *',
                  prefixIcon: Icon(Icons.attach_money_rounded),
                  hintText: '0.00',
                ),
                validator: (valor) {
                  final texto = (valor ?? '').trim().replaceAll(',', '.');
                  if (texto.isEmpty) {
                    return 'El precio es obligatorio';
                  }
                  final precio = double.tryParse(texto);
                  if (precio == null) {
                    return 'Ingresa un precio válido';
                  }
                  if (precio < 0) {
                    return 'El precio debe ser mayor o igual a cero';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 28),
              FilledButton(
                onPressed: _guardando ? null : _guardar,
                child: _guardando
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white,
                        ),
                      )
                    : Text(_esEdicion ? 'Guardar cambios' : 'Registrar servicio'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
