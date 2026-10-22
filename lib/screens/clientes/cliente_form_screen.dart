import 'package:flutter/material.dart';

import '../../models/cliente.dart';
import '../../services/cliente_service.dart';
import '../../widgets/app_snack.dart';

/// Formulario para crear o editar un cliente.
///
/// Devuelve el cliente guardado mediante [Navigator.pop].
class ClienteFormScreen extends StatefulWidget {
  const ClienteFormScreen({super.key, this.cliente, this.servicio});

  /// Cliente a editar. `null` para crear uno nuevo.
  final Cliente? cliente;

  /// Servicio de datos. Se crea uno por defecto si no se inyecta.
  final ClienteService? servicio;

  @override
  State<ClienteFormScreen> createState() => _ClienteFormScreenState();
}

class _ClienteFormScreenState extends State<ClienteFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final ClienteService _servicio = widget.servicio ?? ClienteService();

  late final TextEditingController _nombre =
      TextEditingController(text: widget.cliente?.nombre ?? '');
  late final TextEditingController _apellido =
      TextEditingController(text: widget.cliente?.apellido ?? '');
  late final TextEditingController _nit =
      TextEditingController(text: widget.cliente?.nit ?? '');
  late final TextEditingController _telefono =
      TextEditingController(text: widget.cliente?.telefono ?? '');
  late final TextEditingController _correo =
      TextEditingController(text: widget.cliente?.correo ?? '');
  late final TextEditingController _direccion =
      TextEditingController(text: widget.cliente?.direccion ?? '');

  bool _guardando = false;

  @override
  void dispose() {
    _nombre.dispose();
    _apellido.dispose();
    _nit.dispose();
    _telefono.dispose();
    _correo.dispose();
    _direccion.dispose();
    super.dispose();
  }

  bool get _esEdicion => widget.cliente != null;

  Future<void> _guardar() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _guardando = true);

    final nit = _nit.text.trim();

    final cliente = Cliente(
      id: widget.cliente?.id,
      nombre: _nombre.text.trim(),
      apellido: _apellido.text.trim(),
      // Si el cliente no declara NIT se guarda "C/F" (Consumidor Final).
      nit: nit.isEmpty ? Cliente.nitPorDefecto : nit,
      telefono: _telefono.text.trim(),
      correo: _correo.text.trim().isEmpty ? null : _correo.text.trim(),
      direccion: _direccion.text.trim().isEmpty ? null : _direccion.text.trim(),
    );

    try {
      final guardado = _esEdicion
          ? await _servicio.actualizarCliente(cliente)
          : await _servicio.guardarCliente(cliente);

      if (!mounted) return;

      // Si la base de datos todavía no tiene la columna `nit`, el cliente se
      // guardó igual pero sin NIT. Se avisa para que el usuario aplique el
      // bloque 5 del esquema.
      if (!_servicio.hayColumnaNit) {
        AppSnack.info(
          context,
          'El cliente se guardó sin NIT: falta aplicar el bloque 5 de '
          'supabase/schema.sql en Supabase.',
        );
      }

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
        title: Text(_esEdicion ? 'Editar cliente' : 'Nuevo cliente'),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [
              TextFormField(
                key: const Key('campo-nombre'),
                controller: _nombre,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Nombre *',
                  prefixIcon: Icon(Icons.person_outline_rounded),
                ),
                validator: (valor) {
                  if (valor == null || valor.trim().isEmpty) {
                    return 'El nombre es obligatorio';
                  }
                  if (valor.trim().length < 2) {
                    return 'Debe tener al menos 2 caracteres';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const Key('campo-apellido'),
                controller: _apellido,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Apellido *',
                  prefixIcon: Icon(Icons.person_outline_rounded),
                ),
                validator: (valor) {
                  if (valor == null || valor.trim().isEmpty) {
                    return 'El apellido es obligatorio';
                  }
                  if (valor.trim().length < 2) {
                    return 'Debe tener al menos 2 caracteres';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              // El NIT es opcional: no lleva validator porque si se deja
              // vacío se guarda "C/F" (Consumidor Final).
              TextFormField(
                key: const Key('campo-nit'),
                controller: _nit,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'NIT / C/F',
                  prefixIcon: Icon(Icons.badge_outlined),
                  helperText: 'Si lo dejas vacío se guarda como C/F '
                      '(Consumidor Final)',
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const Key('campo-telefono'),
                controller: _telefono,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Teléfono *',
                  prefixIcon: Icon(Icons.phone_outlined),
                ),
                validator: (valor) {
                  if (valor == null || valor.trim().isEmpty) {
                    return 'El teléfono es obligatorio';
                  }
                  if (valor.trim().length < 7) {
                    return 'Debe tener al menos 7 dígitos';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const Key('campo-correo'),
                controller: _correo,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Correo electrónico',
                  prefixIcon: Icon(Icons.mail_outline_rounded),
                ),
                validator: (valor) {
                  final texto = valor?.trim() ?? '';
                  if (texto.isEmpty) return null;
                  final esValido = RegExp(
                    r'^[\w.+-]+@[\w-]+\.[\w.-]+$',
                  ).hasMatch(texto);
                  if (!esValido) {
                    return 'Ingresa un correo válido';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const Key('campo-direccion'),
                controller: _direccion,
                textCapitalization: TextCapitalization.sentences,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Dirección',
                  prefixIcon: Icon(Icons.location_on_outlined),
                ),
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
                    : Text(_esEdicion ? 'Guardar cambios' : 'Registrar cliente'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
