import 'package:flutter/material.dart';

import '../../core/formato.dart';
import '../../core/total_servicios.dart';
import '../../models/estado_orden.dart';
import '../../models/orden_de_trabajo.dart';
import '../../models/orden_servicio.dart';
import '../../models/taller_config.dart';
import '../../models/vehiculo.dart';
import '../../services/orden_de_trabajo_service.dart';
import '../../services/orden_servicio_service.dart';
import '../../services/servicio_service.dart';
import '../../services/taller_service.dart';
import '../../services/vehiculo_service.dart';
import '../../services/voz_service.dart';
import '../../widgets/app_snack.dart';
import '../../widgets/mic_boton.dart';
import '../../widgets/orden_servicios_section.dart';

/// Formulario para crear o editar una orden de trabajo.
///
/// Devuelve la orden guardada mediante [Navigator.pop].
class OrdenFormScreen extends StatefulWidget {
  const OrdenFormScreen({
    super.key,
    this.orden,
    this.ordenService,
    this.vehiculoService,
    this.vozService,
    this.ordenServicioService,
    this.servicioService,
    this.tallerService,
  });

  /// Orden a editar. `null` para crear una nueva.
  final OrdenDeTrabajo? orden;

  /// Servicio de datos de órdenes.
  final OrdenDeTrabajoService? ordenService;

  /// Servicio de datos de vehículos, usado para el selector.
  final VehiculoService? vehiculoService;

  /// Servicio de dictado por voz. Si es `null` se crea uno real.
  final VozService? vozService;

  /// Servicio de líneas de servicio de la orden.
  final OrdenServicioService? ordenServicioService;

  /// Servicio del catálogo de servicios.
  final ServicioService? servicioService;

  /// Servicio de configuración del taller (condiciones de garantía por defecto).
  final TallerService? tallerService;

  @override
  State<OrdenFormScreen> createState() => _OrdenFormScreenState();
}

class _OrdenFormScreenState extends State<OrdenFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final OrdenDeTrabajoService _ordenService =
      widget.ordenService ?? OrdenDeTrabajoService();
  late final VehiculoService _vehiculoService =
      widget.vehiculoService ?? VehiculoService();
  late final TallerService _tallerService =
      widget.tallerService ?? SharedPreferencesTallerService();
  late final VozService _vozService = widget.vozService ?? SpeechToTextVozService();

  /// `true` cuando el servicio de voz se creó aquí y hay que liberarlo.
  late final bool _vozPropia = widget.vozService == null;

  late final TextEditingController _costo = TextEditingController(
    text: widget.orden == null ? '' : _formatearCosto(widget.orden!.costo),
  );
  late final TextEditingController _anticipo = TextEditingController(
    text: widget.orden == null ? '' : _formatearCosto(widget.orden!.anticipo),
  );
  late final TextEditingController _kilometraje = TextEditingController(
    text: widget.orden?.kilometraje?.toString() ?? '',
  );
  late final TextEditingController _kmEntrega = TextEditingController(
    text: widget.orden?.kmEntrega?.toString() ?? '',
  );
  late final TextEditingController _garantiaKm = TextEditingController(
    text: widget.orden?.garantiaKm?.toString() ?? '',
  );
  late final TextEditingController _garantiaCondiciones = TextEditingController(
    text: widget.orden?.garantiaCondiciones ?? '',
  );
  late final TextEditingController _descripcion = TextEditingController(
    text: widget.orden?.descripcionDelCaso ?? '',
  );

  /// Vehículos disponibles para el selector.
  late Future<List<Vehiculo>> _vehiculos;

  /// Vehículo seleccionado actualmente.
  int? _vehiculoId;

  /// Estado de la orden.
  late EstadoOrden _estado = widget.orden?.estado ?? EstadoOrden.pendiente;

  /// Fecha de ingreso del vehículo.
  ///
  /// En una orden nueva se propone la fecha de hoy. Al editar, se mantiene el
  /// valor que viene de la base de datos (o `null` si la columna venía vacía,
  /// para no persistir una fecha que el usuario nunca confirmó).
  late DateTime? _fechaIngreso =
      widget.orden == null ? DateTime.now() : widget.orden?.fechaDeIngreso;

  /// Fecha de entrega, opcional.
  late DateTime? _fechaEntrega = widget.orden?.fechaDeEntrega;

  /// Fecha hasta la que aplica la garantía (opcional).
  late DateTime? _garantiaHasta = widget.orden?.garantiaHasta;

  /// Valor original de garantía cargado al abrir (para regla de validación).
  late final DateTime? _garantiaHastaOriginal = widget.orden?.garantiaHasta;

  /// Texto que había en la descripción antes de empezar a dictar.
  ///
  /// Sirve para que cada resultado del micrófono reemplace el fragmento
  /// dictado, en vez de ir acumulando duplicados.
  String? _baseDictado;

  bool _guardando = false;
  bool _tieneLineasServicio = false;
  late bool _cargaInicialLineasPendiente = widget.orden?.id != null;
  late double _costoGuardado = widget.orden?.costo ?? 0;

  @override
  void initState() {
    super.initState();
    _vehiculoId = widget.orden?.vehiculoId;
    _vehiculos = _vehiculoService.obtenerVehiculos();
    _precargarCondicionesGarantia();
  }

  /// Precarga condiciones por defecto solo al crear una orden nueva.
  Future<void> _precargarCondicionesGarantia() async {
    if (_esEdicion) return;
    if (_garantiaCondiciones.text.trim().isNotEmpty) return;
    try {
      final config = await _tallerService.cargar();
      if (!mounted || _esEdicion) return;
      if (_garantiaCondiciones.text.trim().isNotEmpty) return;
      final texto = config.garantiaCondicionesDefault.trim().isNotEmpty
          ? config.garantiaCondicionesDefault.trim()
          : TallerConfig.condicionesGarantiaEjemplo;
      _garantiaCondiciones.text = texto;
    } catch (_) {
      // Si falla la carga, se deja el ejemplo para que el usuario lo edite.
      if (mounted && _garantiaCondiciones.text.trim().isEmpty) {
        _garantiaCondiciones.text = TallerConfig.condicionesGarantiaEjemplo;
      }
    }
  }

  @override
  void dispose() {
    _costo.dispose();
    _anticipo.dispose();
    _kilometraje.dispose();
    _kmEntrega.dispose();
    _garantiaKm.dispose();
    _garantiaCondiciones.dispose();
    _descripcion.dispose();
    if (_vozPropia) _vozService.dispose();
    super.dispose();
  }

  bool get _esEdicion => widget.orden != null;

  Future<void> _elegirFechaIngreso() async {
    final primero = DateTime(2000);
    final ultimo = DateTime.now().add(const Duration(days: 365));

    final fecha = await showDatePicker(
      context: context,
      // La fecha puede venir de la base de datos fuera de este rango, y
      // showDatePicker exige que initialDate esté dentro de [firstDate,
      // lastDate]. Por eso se acota antes de abrirlo.
      initialDate: _acotarFecha(_fechaIngreso ?? DateTime.now(), primero, ultimo),
      firstDate: primero,
      lastDate: ultimo,
      helpText: 'Fecha de ingreso',
    );
    if (fecha != null && mounted) {
      setState(() => _fechaIngreso = fecha);
    }
  }

  Future<void> _elegirFechaEntrega() async {
    final primero = DateTime(2000);
    final ultimo = DateTime.now().add(const Duration(days: 365 * 5));

    final fecha = await showDatePicker(
      context: context,
      initialDate: _acotarFecha(_fechaEntrega ?? DateTime.now(), primero, ultimo),
      firstDate: primero,
      lastDate: ultimo,
      helpText: 'Fecha de entrega',
    );
    if (fecha != null && mounted) {
      setState(() => _fechaEntrega = fecha);
    }
  }

  Future<void> _elegirGarantiaHasta() async {
    final hoy = _soloFecha(DateTime.now());
    final primero = DateTime(2000);
    final ultimo = hoy.add(const Duration(days: 365 * 10));
    final inicial = _garantiaHasta ?? hoy;
    final fecha = await showDatePicker(
      context: context,
      initialDate: _acotarFecha(inicial, primero, ultimo),
      firstDate: primero,
      lastDate: ultimo,
      helpText: 'Garantía válida hasta',
    );
    if (fecha != null && mounted) {
      setState(() => _garantiaHasta = _soloFecha(fecha));
    }
  }

  void _limpiarGarantiaHasta() {
    setState(() => _garantiaHasta = null);
  }

  void _aplicarAtajoGarantia(int dias) {
    final hoy = _soloFecha(DateTime.now());
    setState(() => _garantiaHasta = hoy.add(Duration(days: dias)));
  }

  static DateTime _soloFecha(DateTime fecha) =>
      DateTime(fecha.year, fecha.month, fecha.day);

  /// `true` si el usuario cambió la fecha de garantía respecto a la original.
  bool _cambioFechaGarantia() {
    final a = _garantiaHasta;
    final b = _garantiaHastaOriginal;
    if (a == null && b == null) return false;
    if (a == null || b == null) return true;
    return _soloFecha(a) != _soloFecha(b);
  }

  /// Mantiene una fecha dentro del rango admitido por el selector.
  static DateTime _acotarFecha(DateTime fecha, DateTime primero, DateTime ultimo) {
    if (fecha.isBefore(primero)) return primero;
    if (fecha.isAfter(ultimo)) return ultimo;
    return fecha;
  }

  Future<void> _manejarCambioLineas(List<OrdenServicio> lineas) async {
    final total = redondearDinero(calcularTotalServicios(lineas));
    final tieneLineas = lineas.isNotEmpty;
    final esCargaInicial = _cargaInicialLineasPendiente;
    _cargaInicialLineasPendiente = false;

    if (!mounted) return;
    setState(() {
      _tieneLineasServicio = tieneLineas;
      if (tieneLineas) {
        _costo.text = _formatearCosto(total);
      }
      // Sin líneas: conserva el último valor del costo como punto de partida.
    });

    // Persistir solo después de una acción del usuario (no en carga inicial),
    // solo cuando hay líneas (valor calculado) y solo si cambió.
    if (esCargaInicial || !tieneLineas) return;
    final ordenId = widget.orden?.id;
    if (ordenId == null) return;
    if (total == _costoGuardado) return;

    try {
      await _ordenService.actualizarCosto(ordenId, total);
      _costoGuardado = total;
    } catch (e) {
      if (!mounted) return;
      AppSnack.error(context, e);
    }
  }

  Future<void> _guardar() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    if (_vehiculoId == null) {
      AppSnack.info(context, 'Selecciona el vehículo de la orden');
      return;
    }

    if (_fechaIngreso == null) {
      AppSnack.info(context, 'Selecciona la fecha de ingreso');
      return;
    }

    if (_fechaEntrega != null && _fechaEntrega!.isBefore(_fechaIngreso!)) {
      AppSnack.info(
        context,
        'La fecha de entrega no puede ser anterior al ingreso',
      );
      return;
    }

    // La fecha de garantía solo se valida cuando el usuario la cambia/elige.
    // Si la orden ya traía una fecha anterior a hoy y no se tocó, se permite.
    if (_garantiaHasta != null &&
        _cambioFechaGarantia() &&
        _soloFecha(_garantiaHasta!).isBefore(_soloFecha(DateTime.now()))) {
      AppSnack.info(
        context,
        'La fecha de garantía no puede ser anterior a hoy',
      );
      return;
    }

    setState(() => _guardando = true);

    final orden = OrdenDeTrabajo(
      id: widget.orden?.id,
      vehiculoId: _vehiculoId!,
      fechaDeIngreso: _fechaIngreso,
      estado: _estado,
      costo: double.parse(_costo.text.trim().replaceAll(',', '.')),
      anticipo: _leerNumero(_anticipo.text),
      kilometraje: _leerEntero(_kilometraje.text),
      fechaDeEntrega: _fechaEntrega,
      descripcionDelCaso:
          _descripcion.text.trim().isEmpty ? null : _descripcion.text.trim(),
      garantiaHasta: _garantiaHasta,
      garantiaKm: _leerEntero(_garantiaKm.text),
      garantiaCondiciones: _garantiaCondiciones.text.trim().isEmpty
          ? null
          : _garantiaCondiciones.text.trim(),
      kmEntrega: _leerEntero(_kmEntrega.text),
    );

    try {
      final guardado = _esEdicion
          ? await _ordenService.actualizarOrden(orden)
          : await _ordenService.guardarOrden(orden);

      if (!mounted) return;

      // Si la base de datos todavía no tiene las columnas nuevas, la orden se
      // guardó igual pero sin kilometraje ni anticipo. Se avisa para que el
      // usuario aplique el bloque 4 del esquema.
      if (!_ordenService.hayColumnasNuevas) {
        AppSnack.info(
          context,
          'La orden se guardó sin kilometraje ni anticipo: falta aplicar el '
          'bloque 4 de supabase/schema.sql en Supabase.',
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

  /// Guarda el texto que había en la descripción al empezar a dictar.
  void _alCambiarEstadoVoz(bool escuchando) {
    if (!escuchando) return;
    _baseDictado = _descripcion.text.trim();
  }

  /// Añade el texto reconocido por el micrófono a la descripción.
  ///
  /// El texto dictado se **añade** al final de lo que ya había escrito, sin
  /// borrar nada de lo que el usuario escribió a mano.
  void _agregarTextoDictado(String texto) {
    final base = _baseDictado ?? '';
    final separado = base.isEmpty ? '' : '$base ';
    final nuevo = '$separado$texto';

    _descripcion.value = TextEditingValue(
      text: nuevo,
      selection: TextSelection.collapsed(offset: nuevo.length),
    );
  }

  /// Formatea el costo para mostrarlo en el campo de texto.
  ///
  /// No se redondea a 2 decimales: la columna `costo` es `numeric` y truncar
  /// aquí modificaría el dato real al guardar sin que el usuario lo cambie.
  static String _formatearCosto(double valor) {
    if (valor == valor.roundToDouble()) {
      return valor.toStringAsFixed(0);
    }
    return valor.toString();
  }

  /// Lee un número del campo, aceptando coma o punto decimal.
  ///
  /// Un campo vacío significa `0`: es el caso del anticipo cuando el cliente
  /// no ha abonado nada.
  static double _leerNumero(String texto) {
    final limpio = texto.trim().replaceAll(',', '.');
    if (limpio.isEmpty) return 0;
    return double.tryParse(limpio) ?? 0;
  }

  /// Lee un entero del campo. Un campo vacío significa `null`.
  static int? _leerEntero(String texto) {
    final limpio = texto.trim();
    if (limpio.isEmpty) return null;
    return int.tryParse(limpio);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_esEdicion ? 'Editar orden' : 'Nueva orden'),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [
              FutureBuilder<List<Vehiculo>>(
                future: _vehiculos,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const InputDecorator(
                      decoration: InputDecoration(
                        labelText: 'Vehículo *',
                        prefixIcon: Icon(Icons.directions_car_outlined),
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
                        labelText: 'Vehículo *',
                        prefixIcon: Icon(Icons.directions_car_outlined),
                        errorText: 'No se pudieron cargar los vehículos',
                      ),
                      child: TextButton.icon(
                        onPressed: () => setState(() {
                          _vehiculos = _vehiculoService.obtenerVehiculos();
                        }),
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Reintentar'),
                      ),
                    );
                  }

                  final vehiculos = snapshot.data ?? [];
                  if (vehiculos.isEmpty) {
                    return const InputDecorator(
                      decoration: InputDecoration(
                        labelText: 'Vehículo *',
                        prefixIcon: Icon(Icons.directions_car_outlined),
                        errorText:
                            'Primero registra un vehículo en la pestaña Vehículos',
                      ),
                      child: SizedBox.shrink(),
                    );
                  }

                  // No se muta el estado dentro del build: se calcula en una
                  // variable local el valor que realmente existe en la lista.
                  final ids = vehiculos.map((v) => v.id).toSet();
                  final vehiculoSeleccionado =
                      (_vehiculoId != null && ids.contains(_vehiculoId))
                          ? _vehiculoId
                          : null;

                  return DropdownButtonFormField<int>(
                    initialValue: vehiculoSeleccionado,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Vehículo *',
                      prefixIcon: Icon(Icons.directions_car_outlined),
                    ),
                    items: vehiculos
                        .map(
                          (vehiculo) => DropdownMenuItem(
                            value: vehiculo.id,
                            child: Text(
                              '${vehiculo.marca} ${vehiculo.modelo} · ${vehiculo.placa}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (valor) => setState(() => _vehiculoId = valor),
                    validator: (valor) =>
                        valor == null ? 'Selecciona el vehículo' : null,
                  );
                },
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<EstadoOrden>(
                initialValue: _estado,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Estado *',
                  prefixIcon: Icon(Icons.flag_outlined),
                ),
                items: EstadoOrden.values
                    .map(
                      (estado) => DropdownMenuItem(
                        value: estado,
                        child: Text(estado.etiqueta),
                      ),
                    )
                    .toList(),
                onChanged: (valor) {
                  if (valor != null) setState(() => _estado = valor);
                },
              ),
              const SizedBox(height: 16),
              _SelectorFecha(
                etiqueta: 'Fecha de ingreso *',
                fecha: _fechaIngreso,
                onTap: _elegirFechaIngreso,
              ),
              const SizedBox(height: 16),
              _SelectorFecha(
                etiqueta: 'Fecha de entrega',
                fecha: _fechaEntrega,
                onTap: _elegirFechaEntrega,
                onLimpiar: () => setState(() => _fechaEntrega = null),
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const Key('campo-kilometraje'),
                controller: _kilometraje,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Kilometraje de ingreso',
                  prefixIcon: Icon(Icons.speed_rounded),
                  helperText: 'Kilometraje con el que ingresa el vehículo',
                ),
                validator: (valor) {
                  final texto = valor?.trim() ?? '';
                  // El kilometraje es opcional: las órdenes anteriores a este
                  // campo no lo tienen y no se inventa uno.
                  if (texto.isEmpty) return null;
                  final kilometraje = int.tryParse(texto);
                  if (kilometraje == null) {
                    return 'El kilometraje debe ser un número entero';
                  }
                  if (kilometraje < 0) {
                    return 'El kilometraje no puede ser negativo';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const Key('campo-costo'),
                controller: _costo,
                readOnly: _tieneLineasServicio,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: 'Costo estimado *',
                  prefixIcon: const Icon(Icons.payments_outlined),
                  helperText: _tieneLineasServicio
                      ? 'Calculado automáticamente desde los servicios'
                      : 'Escribe 0 si aún no se cotiza',
                ),
                validator: (valor) {
                  final texto = valor?.trim().replaceAll(',', '.') ?? '';
                  if (texto.isEmpty) return 'El costo es obligatorio';
                  final costo = double.tryParse(texto);
                  if (costo == null) return 'Ingresa un número válido';
                  if (costo < 0) return 'El costo no puede ser negativo';
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const Key('campo-anticipo'),
                controller: _anticipo,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Anticipo / abono',
                  prefixIcon: Icon(Icons.savings_outlined),
                  helperText: 'Monto que el cliente deja abonado',
                ),
                validator: (valor) {
                  final texto = valor?.trim().replaceAll(',', '.') ?? '';
                  // Vacío significa que el cliente no ha abonado nada.
                  if (texto.isEmpty) return null;
                  final anticipo = double.tryParse(texto);
                  if (anticipo == null) return 'Ingresa un número válido';
                  if (anticipo < 0) {
                    return 'El anticipo no puede ser negativo';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              ListenableBuilder(
                listenable: Listenable.merge([_costo, _anticipo]),
                builder: (context, _) {
                  final costo = _leerNumero(_costo.text);
                  final anticipo = _leerNumero(_anticipo.text);
                  return _ResumenCobro(
                    costo: costo,
                    anticipo: anticipo,
                    saldo: costo - anticipo,
                  );
                },
              ),
              const SizedBox(height: 24),
              OrdenServiciosSection(
                ordenId: widget.orden?.id,
                ordenServicioService: widget.ordenServicioService,
                servicioService: widget.servicioService,
                onLineasChanged: _manejarCambioLineas,
              ),
              const SizedBox(height: 24),
              Text(
                'Garantía',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              _SelectorFecha(
                key: const Key('selector-garantia-hasta'),
                etiqueta: 'Garantía válida hasta',
                fecha: _garantiaHasta,
                onTap: _elegirGarantiaHasta,
                onLimpiar: _garantiaHasta == null ? null : _limpiarGarantiaHasta,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ActionChip(
                    key: const Key('garantia-30-dias'),
                    label: const Text('30 días'),
                    onPressed: () => _aplicarAtajoGarantia(30),
                  ),
                  ActionChip(
                    key: const Key('garantia-60-dias'),
                    label: const Text('60 días'),
                    onPressed: () => _aplicarAtajoGarantia(60),
                  ),
                  ActionChip(
                    key: const Key('garantia-90-dias'),
                    label: const Text('90 días'),
                    onPressed: () => _aplicarAtajoGarantia(90),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const Key('campo-km-entrega'),
                controller: _kmEntrega,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Kilometraje de entrega',
                  prefixIcon: Icon(Icons.speed_outlined),
                  helperText: 'Opcional',
                ),
                validator: (valor) {
                  final texto = valor?.trim() ?? '';
                  if (texto.isEmpty) return null;
                  final km = int.tryParse(texto);
                  if (km == null) return 'El kilometraje debe ser un número entero';
                  if (km < 0) return 'El kilometraje no puede ser negativo';
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const Key('campo-garantia-km'),
                controller: _garantiaKm,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Kilometraje límite de garantía',
                  prefixIcon: Icon(Icons.speed_outlined),
                  helperText: 'Opcional',
                ),
                validator: (valor) {
                  final texto = valor?.trim() ?? '';
                  if (texto.isEmpty) return null;
                  final km = int.tryParse(texto);
                  if (km == null) return 'El kilometraje debe ser un número entero';
                  if (km < 0) return 'El kilometraje no puede ser negativo';
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const Key('campo-garantia-condiciones'),
                controller: _garantiaCondiciones,
                textCapitalization: TextCapitalization.sentences,
                minLines: 3,
                maxLines: 6,
                decoration: const InputDecoration(
                  labelText: 'Condiciones de garantía',
                  prefixIcon: Icon(Icons.verified_user_outlined),
                  alignLabelWithHint: true,
                  helperText: 'Opcional. Se precarga con el texto por defecto del taller.',
                ),
              ),
              const SizedBox(height: 24),
              TextFormField(
                controller: _descripcion,
                textCapitalization: TextCapitalization.sentences,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: 'Motivo de ingreso y observaciones',
                  prefixIcon: const Icon(Icons.description_outlined),
                  alignLabelWithHint: true,
                  suffixIcon: MicBoton(
                    servicio: _vozService,
                    onTexto: _agregarTextoDictado,
                    onEstadoCambiado: _alCambiarEstadoVoz,
                  ),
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
                    : Text(_esEdicion ? 'Guardar cambios' : 'Registrar orden'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Campo que muestra una fecha y abre el selector al pulsarlo.
class _SelectorFecha extends StatelessWidget {
  const _SelectorFecha({
    super.key,
    required this.etiqueta,
    required this.fecha,
    required this.onTap,
    this.onLimpiar,
  });

  final String etiqueta;
  final DateTime? fecha;
  final VoidCallback onTap;
  final VoidCallback? onLimpiar;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: etiqueta,
          prefixIcon: const Icon(Icons.event_outlined),
          suffixIcon: onLimpiar == null
              ? const Icon(Icons.expand_more_rounded)
              : IconButton(
                  onPressed: onLimpiar,
                  icon: const Icon(Icons.clear_rounded),
                  tooltip: 'Quitar fecha',
                ),
        ),
        child: Text(
          fecha == null
              ? 'Sin fecha'
              : '${fecha!.day.toString().padLeft(2, '0')}/'
                  '${fecha!.month.toString().padLeft(2, '0')}/${fecha!.year}',
          style: tema.textTheme.bodyLarge?.copyWith(
            color: fecha == null
                ? tema.colorScheme.onSurfaceVariant
                : tema.colorScheme.onSurface,
          ),
        ),
      ),
    );
  }
}

/// Resumen del cobro que se recalcula mientras se escribe el formulario.
///
/// Muestra el costo estimado, el anticipo y el saldo pendiente que el cliente
/// tendrá que pagar al retirar el vehículo.
class _ResumenCobro extends StatelessWidget {
  const _ResumenCobro({
    required this.costo,
    required this.anticipo,
    required this.saldo,
  });

  final double costo;
  final double anticipo;
  final double saldo;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    // Un saldo negativo significa que el anticipo superó el costo: el
    // cliente habría abonado de más.
    final negativo = saldo < 0;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: tema.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          _FilaResumen(etiqueta: 'Costo estimado', valor: costo),
          const SizedBox(height: 6),
          _FilaResumen(etiqueta: 'Anticipo / abono', valor: anticipo),
          const Divider(height: 18),
          _FilaResumen(
            etiqueta: 'Saldo pendiente',
            valor: saldo,
            destacado: true,
            color: negativo ? tema.colorScheme.error : tema.colorScheme.primary,
          ),
          if (negativo) ...[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'El anticipo supera el costo estimado',
                style: tema.textTheme.bodySmall?.copyWith(
                  color: tema.colorScheme.error,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Una fila del resumen de cobro: etiqueta a la izquierda, valor a la derecha.
class _FilaResumen extends StatelessWidget {
  const _FilaResumen({
    required this.etiqueta,
    required this.valor,
    this.destacado = false,
    this.color,
  });

  final String etiqueta;
  final double valor;
  final bool destacado;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);

    final estiloEtiqueta = destacado
        ? tema.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.bold,
            color: color,
          )
        : tema.textTheme.bodyMedium?.copyWith(
            color: tema.colorScheme.onSurfaceVariant,
          );

    return Row(
      children: [
        Expanded(child: Text(etiqueta, style: estiloEtiqueta)),
        const SizedBox(width: 12),
        Text(
          formatearDinero(valor),
          style: destacado
              ? tema.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: color,
                )
              : tema.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
        ),
      ],
    );
  }
}
