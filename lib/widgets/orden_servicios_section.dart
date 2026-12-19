import 'package:flutter/material.dart';

import '../core/busqueda.dart';
import '../core/formato.dart';
import '../models/orden_servicio.dart';
import '../models/servicio.dart';
import '../services/orden_servicio_service.dart';
import '../services/servicio_service.dart';
import 'app_snack.dart';
import 'confirm_dialog.dart';

/// Sección de servicios asociados a una orden de trabajo.
///
/// Permite ver, agregar, editar y eliminar líneas de servicio cuando la orden
/// ya existe. Si la orden todavía no tiene [ordenId], bloquea las acciones y
/// muestra un aviso claro.
class OrdenServiciosSection extends StatefulWidget {
  const OrdenServiciosSection({
    super.key,
    required this.ordenId,
    this.ordenServicioService,
    this.servicioService,
    this.onLineasChanged,
  });

  /// Identificador de la orden. `null` cuando la orden aún no se ha guardado.
  final int? ordenId;

  /// Servicio de datos de líneas de la orden.
  final OrdenServicioService? ordenServicioService;

  /// Servicio del catálogo de servicios.
  final ServicioService? servicioService;

  /// Se llama cuando cambian las líneas cargadas de la orden.
  ///
  /// Incluye la carga inicial y las recargas después de agregar, editar o
  /// eliminar una línea.
  final ValueChanged<List<OrdenServicio>>? onLineasChanged;

  @override
  State<OrdenServiciosSection> createState() => _OrdenServiciosSectionState();
}

class _OrdenServiciosSectionState extends State<OrdenServiciosSection> {
  late final OrdenServicioService _ordenServicioService =
      widget.ordenServicioService ?? OrdenServicioService();
  late final ServicioService _servicioService =
      widget.servicioService ?? ServicioService();

  late Future<List<OrdenServicio>> _lineas;

  bool get _ordenGuardada => widget.ordenId != null;

  @override
  void initState() {
    super.initState();
    _lineas = _cargar();
  }

  Future<List<OrdenServicio>> _cargar() async {
    final ordenId = widget.ordenId;
    if (ordenId == null) return const <OrdenServicio>[];
    final lineas = await _ordenServicioService.obtenerPorOrden(ordenId);
    if (mounted) {
      widget.onLineasChanged?.call(lineas);
    }
    return lineas;
  }

  void _recargar() {
    setState(() {
      _lineas = _cargar();
    });
  }

  Future<void> _agregarDesdeCatalogo() async {
    final ordenId = widget.ordenId;
    if (ordenId == null) return;

    final servicio = await showDialog<Servicio>(
      context: context,
      builder: (_) => _SelectorServicioDialog(servicioService: _servicioService),
    );
    if (!mounted || servicio == null) return;

    try {
      await _ordenServicioService.agregar(
        OrdenServicio(
          ordenId: ordenId,
          servicioId: servicio.id,
          nombre: servicio.nombre,
          precio: servicio.precioBase,
          cantidad: 1,
        ),
      );
      if (!mounted) return;
      _recargar();
      AppSnack.exito(context, 'Servicio agregado');
    } catch (e) {
      if (!mounted) return;
      AppSnack.error(context, e);
    }
  }

  Future<void> _agregarServicioSuelto() async {
    final ordenId = widget.ordenId;
    if (ordenId == null) return;

    final linea = await showDialog<OrdenServicio>(
      context: context,
      builder: (_) => _LineaServicioDialog(
        titulo: 'Servicio suelto',
        confirmarTexto: 'Agregar',
        ordenId: ordenId,
      ),
    );
    if (!mounted || linea == null) return;

    try {
      await _ordenServicioService.agregar(linea);
      if (!mounted) return;
      _recargar();
      AppSnack.exito(context, 'Servicio agregado');
    } catch (e) {
      if (!mounted) return;
      AppSnack.error(context, e);
    }
  }

  Future<void> _editarLinea(OrdenServicio actual) async {
    final ordenId = widget.ordenId;
    if (ordenId == null) return;

    final linea = await showDialog<OrdenServicio>(
      context: context,
      builder: (_) => _LineaServicioDialog(
        titulo: 'Editar servicio',
        confirmarTexto: 'Guardar',
        ordenId: ordenId,
        linea: actual,
      ),
    );
    if (!mounted || linea == null) return;

    try {
      await _ordenServicioService.actualizar(linea);
      if (!mounted) return;
      _recargar();
      AppSnack.exito(context, 'Servicio actualizado');
    } catch (e) {
      if (!mounted) return;
      AppSnack.error(context, e);
    }
  }

  Future<void> _eliminarLinea(OrdenServicio linea) async {
    final id = linea.id;
    if (id == null) return;

    final confirmado = await confirmarAccion(
      context,
      titulo: 'Eliminar servicio',
      mensaje:
          '¿Eliminar "${linea.nombre}" de esta orden? Esta acción no se puede '
          'deshacer.',
    );
    if (!confirmado || !mounted) return;

    try {
      await _ordenServicioService.eliminar(id);
      if (!mounted) return;
      _recargar();
      AppSnack.exito(context, 'Servicio eliminado');
    } catch (e) {
      if (!mounted) return;
      AppSnack.error(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Servicios',
                style: tema.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (!_ordenGuardada)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: tema.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              'Guarda la orden primero para agregar servicios.',
              style: tema.textTheme.bodyMedium?.copyWith(
                color: tema.colorScheme.onSurfaceVariant,
              ),
            ),
          )
        else
          FutureBuilder<List<OrdenServicio>>(
            future: _lineas,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Center(child: CircularProgressIndicator()),
                );
              }

              if (snapshot.hasError) {
                return Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: tema.colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'No se pudieron cargar los servicios de la orden.',
                        style: tema.textTheme.bodyMedium?.copyWith(
                          color: tema.colorScheme.onErrorContainer,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextButton.icon(
                        onPressed: _recargar,
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Reintentar'),
                      ),
                    ],
                  ),
                );
              }

              final lineas = snapshot.data ?? const <OrdenServicio>[];
              if (lineas.isEmpty) {
                return Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: tema.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'Esta orden no tiene servicios.',
                    style: tema.textTheme.bodyMedium?.copyWith(
                      color: tema.colorScheme.onSurfaceVariant,
                    ),
                  ),
                );
              }

              return Column(
                children: [
                  for (final linea in lineas) ...[
                    _LineaServicioTile(
                      linea: linea,
                      onEditar: () => _editarLinea(linea),
                      onEliminar: () => _eliminarLinea(linea),
                    ),
                    const SizedBox(height: 8),
                  ],
                ],
              );
            },
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: _ordenGuardada ? _agregarDesdeCatalogo : null,
              icon: const Icon(Icons.playlist_add_rounded),
              label: const Text('Agregar servicio'),
            ),
            OutlinedButton.icon(
              onPressed: _ordenGuardada ? _agregarServicioSuelto : null,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Servicio suelto'),
            ),
          ],
        ),
      ],
    );
  }
}

class _LineaServicioTile extends StatelessWidget {
  const _LineaServicioTile({
    required this.linea,
    required this.onEditar,
    required this.onEliminar,
  });

  final OrdenServicio linea;
  final VoidCallback onEditar;
  final VoidCallback onEliminar;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    linea.nombre,
                    style: tema.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Cantidad: ${_formatearCantidad(linea.cantidad)} · '
                    'Precio: ${formatearDinero(linea.precio)}',
                    style: tema.textTheme.bodySmall?.copyWith(
                      color: tema.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Subtotal: ${formatearDinero(linea.subtotal)}',
                    style: tema.textTheme.bodySmall?.copyWith(
                      color: tema.colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: onEditar,
              icon: const Icon(Icons.edit_outlined),
              tooltip: 'Editar',
            ),
            IconButton(
              onPressed: onEliminar,
              icon: const Icon(Icons.delete_outline_rounded),
              tooltip: 'Eliminar',
            ),
          ],
        ),
      ),
    );
  }

  static String _formatearCantidad(double valor) {
    if (valor == valor.roundToDouble()) return valor.toStringAsFixed(0);
    return valor.toStringAsFixed(2);
  }
}

class _SelectorServicioDialog extends StatefulWidget {
  const _SelectorServicioDialog({required this.servicioService});

  final ServicioService servicioService;

  @override
  State<_SelectorServicioDialog> createState() =>
      _SelectorServicioDialogState();
}

class _SelectorServicioDialogState extends State<_SelectorServicioDialog> {
  late Future<List<Servicio>> _servicios;
  String _busqueda = '';

  @override
  void initState() {
    super.initState();
    _servicios = widget.servicioService.obtenerServiciosActivos();
  }

  void _recargar() {
    setState(() {
      _servicios = widget.servicioService.obtenerServiciosActivos();
    });
  }

  List<Servicio> _filtrar(List<Servicio> servicios) {
    if (_busqueda.trim().isEmpty) return servicios;
    return servicios
        .where((s) => coincideConBusqueda(_busqueda, [s.nombre, s.descripcion]))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Agregar servicio'),
      content: SizedBox(
        width: 420,
        height: 420,
        child: Column(
          children: [
            TextField(
              onChanged: (texto) => setState(() => _busqueda = texto),
              decoration: const InputDecoration(
                hintText: 'Buscar servicio',
                prefixIcon: Icon(Icons.search_rounded),
                isDense: true,
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: FutureBuilder<List<Servicio>>(
                future: _servicios,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('No se pudieron cargar los servicios.'),
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: _recargar,
                            child: const Text('Reintentar'),
                          ),
                        ],
                      ),
                    );
                  }

                  final filtrados = _filtrar(snapshot.data ?? const <Servicio>[]);
                  if (filtrados.isEmpty) {
                    return const Center(
                      child: Text('No hay servicios activos para mostrar.'),
                    );
                  }

                  return ListView.separated(
                    itemCount: filtrados.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final servicio = filtrados[index];
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(servicio.nombre),
                        subtitle: (servicio.descripcion ?? '').isEmpty
                            ? null
                            : Text(
                                servicio.descripcion!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                        trailing: Text(formatearDinero(servicio.precioBase)),
                        onTap: () => Navigator.of(context).pop(servicio),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
      ],
    );
  }
}

class _LineaServicioDialog extends StatefulWidget {
  const _LineaServicioDialog({
    required this.titulo,
    required this.confirmarTexto,
    required this.ordenId,
    this.linea,
  });

  final String titulo;
  final String confirmarTexto;
  final int ordenId;
  final OrdenServicio? linea;

  @override
  State<_LineaServicioDialog> createState() => _LineaServicioDialogState();
}

class _LineaServicioDialogState extends State<_LineaServicioDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nombre =
      TextEditingController(text: widget.linea?.nombre ?? '');
  late final TextEditingController _precio = TextEditingController(
    text: widget.linea == null ? '' : _formatearNumero(widget.linea!.precio),
  );
  late final TextEditingController _cantidad = TextEditingController(
    text: _formatearNumero(widget.linea?.cantidad ?? 1),
  );

  @override
  void dispose() {
    _nombre.dispose();
    _precio.dispose();
    _cantidad.dispose();
    super.dispose();
  }

  static String _formatearNumero(double valor) {
    if (valor == valor.roundToDouble()) return valor.toStringAsFixed(0);
    return valor.toStringAsFixed(2);
  }

  double? _leerNumero(String? valor) {
    final texto = (valor ?? '').trim().replaceAll(',', '.');
    if (texto.isEmpty) return null;
    return double.tryParse(texto);
  }

  void _guardar() {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final precio = _leerNumero(_precio.text)!;
    final cantidad = _leerNumero(_cantidad.text)!;

    Navigator.of(context).pop(
      OrdenServicio(
        id: widget.linea?.id,
        ordenId: widget.ordenId,
        servicioId: widget.linea?.servicioId,
        nombre: _nombre.text.trim(),
        precio: precio,
        cantidad: cantidad,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final esEdicion = widget.linea != null;

    return AlertDialog(
      title: Text(widget.titulo),
      content: Form(
        key: _formKey,
        child: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                key: const Key('campo-linea-nombre'),
                controller: _nombre,
                enabled: !esEdicion,
                decoration: InputDecoration(
                  labelText: 'Nombre *',
                  helperText: esEdicion
                      ? 'El nombre se copia de la línea original.'
                      : null,
                ),
                textCapitalization: TextCapitalization.sentences,
                validator: (valor) {
                  if (valor == null || valor.trim().isEmpty) {
                    return 'El nombre es obligatorio';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('campo-linea-precio'),
                controller: _precio,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Precio *',
                ),
                validator: (valor) {
                  final numero = _leerNumero(valor);
                  if (numero == null) {
                    return 'Ingresa un precio válido';
                  }
                  if (numero < 0) {
                    return 'El precio debe ser mayor o igual a cero';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('campo-linea-cantidad'),
                controller: _cantidad,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Cantidad *',
                ),
                validator: (valor) {
                  final numero = _leerNumero(valor);
                  if (numero == null) {
                    return 'Ingresa una cantidad válida';
                  }
                  if (numero < 0) {
                    return 'La cantidad debe ser mayor o igual a cero';
                  }
                  return null;
                },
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
          onPressed: _guardar,
          child: Text(widget.confirmarTexto),
        ),
      ],
    );
  }
}
