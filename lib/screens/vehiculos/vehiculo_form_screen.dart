import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../models/cliente.dart';
import '../../models/vehiculo.dart';
import '../../services/almacenamiento_service.dart';
import '../../services/cliente_service.dart';
import '../../services/imagen_service.dart';
import '../../services/vehiculo_service.dart';
import '../../widgets/app_snack.dart';
import '../../widgets/selector_foto.dart';

/// Formulario para crear o editar un vehículo.
///
/// Devuelve el vehículo guardado mediante [Navigator.pop].
class VehiculoFormScreen extends StatefulWidget {
  const VehiculoFormScreen({
    super.key,
    this.vehiculo,
    this.vehiculoService,
    this.clienteService,
    this.imagenService,
    this.almacenamientoService,
  });

  /// Vehículo a editar. `null` para crear uno nuevo.
  final Vehiculo? vehiculo;

  /// Servicio de datos de vehículos.
  final VehiculoService? vehiculoService;

  /// Servicio de datos de clientes, usado para el selector de propietario.
  final ClienteService? clienteService;

  /// Servicio para elegir la foto. Si es `null` se crea uno real.
  final ImagenService? imagenService;

  /// Servicio para subir la foto al almacenamiento.
  final AlmacenamientoService? almacenamientoService;

  @override
  State<VehiculoFormScreen> createState() => _VehiculoFormScreenState();
}

class _VehiculoFormScreenState extends State<VehiculoFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final VehiculoService _vehiculoService =
      widget.vehiculoService ?? VehiculoService();
  late final ClienteService _clienteService =
      widget.clienteService ?? ClienteService();
  late final ImagenService _imagenService =
      widget.imagenService ?? ImagePickerImagenService();
  late final AlmacenamientoService _almacenamientoService =
      widget.almacenamientoService ?? AlmacenamientoService();

  late final TextEditingController _marca =
      TextEditingController(text: widget.vehiculo?.marca ?? '');
  late final TextEditingController _modelo =
      TextEditingController(text: widget.vehiculo?.modelo ?? '');
  late final TextEditingController _anio =
      TextEditingController(text: widget.vehiculo?.anio.toString() ?? '');
  late final TextEditingController _placa =
      TextEditingController(text: widget.vehiculo?.placa ?? '');

  /// Clientes disponibles para el selector de propietario.
  late Future<List<Cliente>> _clientes;

  /// Cliente seleccionado actualmente.
  int? _clienteId;

  /// Foto elegida en el dispositivo y todavía no subida.
  XFile? _fotoArchivo;

  /// `true` cuando el usuario pidió quitar la foto guardada.
  bool _quitarFoto = false;

  bool _guardando = false;
  bool _subiendoFoto = false;

  @override
  void initState() {
    super.initState();
    _clienteId = widget.vehiculo?.clienteId;
    _clientes = _clienteService.obtenerClientes();
  }

  @override
  void dispose() {
    _marca.dispose();
    _modelo.dispose();
    _anio.dispose();
    _placa.dispose();
    super.dispose();
  }

  bool get _esEdicion => widget.vehiculo != null;

  /// URL de la foto que se guardará en el vehículo.
  ///
  /// Es `null` si el usuario quitó la foto o si nunca hubo ninguna.
  String? get _fotoUrl => _quitarFoto ? null : widget.vehiculo?.fotoUrl;

  /// Elige una foto con la cámara.
  Future<void> _elegirDesdeCamara() => _elegirFoto(desdeCamara: true);

  /// Elige una foto de la galería.
  Future<void> _elegirDesdeGaleria() => _elegirFoto(desdeCamara: false);

  Future<void> _elegirFoto({required bool desdeCamara}) async {
    final archivo = await _imagenService.elegir(desdeCamara: desdeCamara);
    if (!mounted) return;
    if (archivo == null) return;

    setState(() {
      _fotoArchivo = archivo;
      _quitarFoto = false;
    });
  }

  /// Marca la foto para ser eliminada al guardar.
  void _quitarLaFoto() {
    setState(() {
      _fotoArchivo = null;
      _quitarFoto = true;
    });
  }

  /// Sube la foto elegida y devuelve su URL pública.
  ///
  /// Devuelve `null` si no hay foto nueva.
  Future<String?> _subirFoto() async {
    final archivo = _fotoArchivo;
    if (archivo == null) return null;

    setState(() => _subiendoFoto = true);

    final nombre = 'vehiculo_${DateTime.now().millisecondsSinceEpoch}.jpg';
    final bytes = await archivo.readAsBytes();

    try {
      return await _almacenamientoService.subirFoto(
        nombreArchivo: nombre,
        datos: bytes,
      );
    } finally {
      if (mounted) setState(() => _subiendoFoto = false);
    }
  }

  Future<void> _guardar() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    if (_clienteId == null) {
      AppSnack.info(context, 'Selecciona el cliente propietario del vehículo');
      return;
    }

    setState(() => _guardando = true);

    try {
      // La foto se sube al guardar: si el usuario cancela el formulario no
      // quedan archivos huérfanos en el bucket.
      final fotoUrl = await _subirFoto();
      if (!mounted) return;

      final vehiculo = Vehiculo(
        id: widget.vehiculo?.id,
        clienteId: _clienteId!,
        marca: _marca.text.trim(),
        modelo: _modelo.text.trim(),
        anio: int.parse(_anio.text.trim()),
        placa: _placa.text.trim().toUpperCase(),
        fotoUrl: fotoUrl ?? _fotoUrl,
      );

      final guardado = _esEdicion
          ? await _vehiculoService.actualizarVehiculo(
              vehiculo,
              quitarFoto: _quitarFoto,
            )
          : await _vehiculoService.guardarVehiculo(vehiculo);

      if (!mounted) return;

      // Si se cambió la foto, la anterior queda huérfana en el bucket: se
      // borra para no acumular archivos.
      final fotoAnterior = widget.vehiculo?.fotoUrl;
      if (fotoAnterior != null && fotoAnterior != guardado.fotoUrl) {
        await _almacenamientoService.eliminarFoto(fotoAnterior);
      }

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
        title: Text(_esEdicion ? 'Editar vehículo' : 'Nuevo vehículo'),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [
              FutureBuilder<List<Cliente>>(
                future: _clientes,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const InputDecorator(
                      decoration: InputDecoration(
                        labelText: 'Cliente propietario *',
                        prefixIcon: Icon(Icons.person_outline_rounded),
                      ),
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: 14),
                        child: LinearProgressIndicator(),
                      ),
                    );
                  }

                  if (snapshot.hasError) {
                    return InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Cliente propietario *',
                        prefixIcon: Icon(Icons.person_outline_rounded),
                        errorText: 'No se pudieron cargar los clientes',
                      ),
                      child: TextButton.icon(
                        onPressed: () => setState(() {
                          _clientes = _clienteService.obtenerClientes();
                        }),
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Reintentar'),
                      ),
                    );
                  }

                  final clientes = snapshot.data ?? [];
                  if (clientes.isEmpty) {
                    return const InputDecorator(
                      decoration: InputDecoration(
                        labelText: 'Cliente propietario *',
                        prefixIcon: Icon(Icons.person_outline_rounded),
                        errorText:
                            'Primero registra un cliente en la pestaña Clientes',
                      ),
                      child: SizedBox.shrink(),
                    );
                  }

                  // No se muta el estado dentro del build: se calcula en una
                  // variable local el valor que realmente existe en la lista.
                  final ids = clientes.map((c) => c.id).toSet();
                  final clienteSeleccionado =
                      (_clienteId != null && ids.contains(_clienteId))
                          ? _clienteId
                          : null;

                  return DropdownButtonFormField<int>(
                    initialValue: clienteSeleccionado,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Cliente propietario *',
                      prefixIcon: Icon(Icons.person_outline_rounded),
                    ),
                    items: clientes
                        .map(
                          (cliente) => DropdownMenuItem(
                            value: cliente.id,
                            child: Text(
                              cliente.nombreCompleto,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (valor) => setState(() => _clienteId = valor),
                    validator: (valor) =>
                        valor == null ? 'Selecciona el cliente propietario' : null,
                  );
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _marca,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Marca *',
                  prefixIcon: Icon(Icons.factory_outlined),
                ),
                validator: (valor) {
                  if (valor == null || valor.trim().isEmpty) {
                    return 'La marca es obligatoria';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _modelo,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Modelo *',
                  prefixIcon: Icon(Icons.directions_car_outlined),
                ),
                validator: (valor) {
                  if (valor == null || valor.trim().isEmpty) {
                    return 'El modelo es obligatorio';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _anio,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Año *',
                  prefixIcon: Icon(Icons.calendar_today_outlined),
                ),
                validator: (valor) {
                  final texto = valor?.trim() ?? '';
                  if (texto.isEmpty) return 'El año es obligatorio';
                  final anio = int.tryParse(texto);
                  if (anio == null) return 'Ingresa un número válido';
                  if (anio < 1900 || anio > 2100) {
                    return 'Debe estar entre 1900 y 2100';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _placa,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'Placa *',
                  prefixIcon: Icon(Icons.pin_outlined),
                ),
                validator: (valor) {
                  if (valor == null || valor.trim().isEmpty) {
                    return 'La placa es obligatoria';
                  }
                  if (valor.trim().length < 5) {
                    return 'Debe tener al menos 5 caracteres';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 24),
              SelectorFoto(
                fotoUrl: _fotoUrl,
                archivoLocal: _fotoArchivo,
                cargando: _subiendoFoto,
                onCamara: _elegirDesdeCamara,
                onGaleria: _elegirDesdeGaleria,
                onQuitar: _quitarLaFoto,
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
                    : Text(_esEdicion ? 'Guardar cambios' : 'Registrar vehículo'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
