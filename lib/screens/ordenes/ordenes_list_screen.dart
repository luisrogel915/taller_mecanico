import 'package:flutter/material.dart';

import '../../core/busqueda.dart';
import '../../core/formato.dart';
import '../../core/lista_controller.dart';
import '../../models/estado_orden.dart';
import '../../models/orden_de_trabajo.dart';
import '../../models/orden_servicio.dart';
import '../../services/auth_service.dart';
import '../../services/comprobante_garantia_service.dart';
import '../../services/impresor_service.dart';
import '../../services/orden_de_trabajo_service.dart';
import '../../services/orden_servicio_service.dart';
import '../../services/recibo_service.dart';
import '../../services/taller_service.dart';
import '../../services/vehiculo_service.dart';
import '../../services/voz_service.dart';
import '../../widgets/app_snack.dart';
import '../../widgets/async_view.dart';
import '../../widgets/boton_cerrar_sesion.dart';
import '../../widgets/buscador.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/datos_taller_dialog.dart';
import 'orden_form_screen.dart';

/// Listado de órdenes de trabajo.
class OrdenesListScreen extends StatefulWidget {
  const OrdenesListScreen({
    super.key,
    this.servicio,
    this.vehiculoService,
    this.vozService,
    this.reciboService,
    this.impresor,
    this.tallerService,
    this.autenticacion,
    this.ordenServicioService,
    this.comprobanteService,
  });

  /// Servicio de datos. Se crea uno por defecto si no se inyecta.
  final OrdenDeTrabajoService? servicio;

  /// Servicio de vehículos, usado por el formulario para el selector.
  final VehiculoService? vehiculoService;

  /// Servicio de dictado por voz del formulario. Si es `null` se crea uno real.
  final VozService? vozService;

  /// Generador de recibos en PDF.
  final ReciboService? reciboService;

  /// Apertura de la vista previa de impresión.
  final ImpresorService? impresor;

  /// Guarda los datos del taller que se ponen en el recibo.
  ///
  /// Si es `null` se crea uno real con `shared_preferences`.
  final TallerService? tallerService;

  /// Autenticación del botón de cerrar sesión.
  ///
  /// Si es `null` se crea una real contra Supabase.
  final AuthService? autenticacion;

  /// Servicio de líneas de servicio de la orden.
  final OrdenServicioService? ordenServicioService;

  /// Generador del comprobante de garantía en PDF.
  final ComprobanteGarantiaService? comprobanteService;

  @override
  State<OrdenesListScreen> createState() => OrdenesListScreenState();
}

/// Estado del listado de órdenes.
///
/// Es público porque [HomeScreen] lo usa para recargar los datos cuando el
/// módulo vuelve a quedar visible.
class OrdenesListScreenState extends State<OrdenesListScreen> {
  late final OrdenDeTrabajoService _servicio =
      widget.servicio ?? OrdenDeTrabajoService();
  late final VehiculoService _vehiculoService =
      widget.vehiculoService ?? VehiculoService();
  late final OrdenServicioService _ordenServicioService =
      widget.ordenServicioService ?? OrdenServicioService();
  late final ReciboService _reciboService =
      widget.reciboService ?? const ReciboService();
  late final ComprobanteGarantiaService _comprobanteService =
      widget.comprobanteService ?? const ComprobanteGarantiaService();
  late final ImpresorService _impresor =
      widget.impresor ?? const PrintingImpresorService();
  late final TallerService _tallerService =
      widget.tallerService ?? SharedPreferencesTallerService();
  late final AuthService _autenticacion =
      widget.autenticacion ?? SupabaseAuthService();

  /// Datos de la lista. Se conservan en memoria para poder refrescarlos sin
  /// volver a montar la lista entera.
  late final ListaController<OrdenDeTrabajo> _controller =
      ListaController<OrdenDeTrabajo>(cargar: () => _servicio.obtenerOrdenes());

  /// Filtro por estado. `null` significa "todas".
  EstadoOrden? _filtro;

  /// Texto del buscador.
  String _busqueda = '';

  @override
  void initState() {
    super.initState();
    _controller.recargar();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Vuelve a pedir las órdenes al servidor.
  ///
  /// La ejecuta [HomeScreen] al cambiar de pestaña y el propio listado tras
  /// guardar o eliminar una orden.
  Future<void> recargar() => _recargar();

  /// Recarga los datos y avisa si la recarga falla.
  Future<void> _recargar() async {
    await _controller.recargar();
    if (!mounted) return;

    final error = _controller.error;
    if (error == null) return;
    if (!_controller.hayDatos) return;

    AppSnack.error(context, error, accion: 'Reintentar', onAccion: _recargar);
  }

  /// Aplica el filtro de estado y el buscador sobre la lista.
  List<OrdenDeTrabajo> _filtrar(List<OrdenDeTrabajo> ordenes) {
    final filtro = _filtro;
    return ordenes.where((orden) {
      if (filtro != null && orden.estado != filtro) return false;
      return coincideConBusqueda(_busqueda, [
        '${orden.id ?? ''}',
        orden.descripcionDelCaso,
        orden.vehiculo?.placa,
        orden.vehiculo?.marca,
        orden.vehiculo?.modelo,
        orden.vehiculo?.cliente?.nombre,
        orden.vehiculo?.cliente?.apellido,
      ]);
    }).toList();
  }

  Future<void> _abrirFormulario({OrdenDeTrabajo? orden}) async {
    final esEdicion = orden != null;

    final resultado = await Navigator.of(context).push<OrdenDeTrabajo>(
      MaterialPageRoute(
        builder: (_) => OrdenFormScreen(
          orden: orden,
          ordenService: _servicio,
          vehiculoService: _vehiculoService,
          vozService: widget.vozService,
        ),
      ),
    );
    if (!mounted) return;
    if (resultado == null) return;

    await _recargar();
    if (!mounted) return;
    AppSnack.exito(
      context,
      esEdicion ? 'Orden actualizada' : 'Orden registrada',
    );
  }

  Future<void> _eliminar(OrdenDeTrabajo orden) async {
    final id = orden.id;
    if (id == null) return;

    final vehiculo = orden.vehiculo;
    final confirmado = await confirmarAccion(
      context,
      titulo: 'Eliminar orden',
      mensaje:
          '¿Eliminar la orden de ${vehiculo?.descripcion ?? 'este vehículo'}? '
          'Esta acción no se puede deshacer.',
    );
    if (!confirmado || !mounted) return;

    try {
      await _servicio.eliminarOrden(id);
      if (!mounted) return;
      await _recargar();
      if (!mounted) return;
      AppSnack.exito(context, 'Orden eliminada');
    } catch (e) {
      if (!mounted) return;
      AppSnack.error(context, e);
    }
  }

  /// Pide los datos del taller y genera el recibo en PDF.
  ///
  /// Primero se abre el diálogo con los datos del taller: el usuario los
  /// escribe (o edita los que quedaron guardados) y, si confirma, se genera
  /// el PDF con esa información y se abre la vista previa de impresión.
  Future<void> _generarRecibo(OrdenDeTrabajo orden) async {
    final resultado = await pedirDatosTaller(
      context,
      tallerService: _tallerService,
    );
    if (resultado == null) return;
    if (!mounted) return;

    try {
      final ordenId = orden.id;
      final servicios = ordenId == null
          ? const <OrdenServicio>[]
          : await _ordenServicioService.obtenerPorOrden(ordenId);
      if (!mounted) return;

      final bytes = await _reciboService.generarRecibo(
        orden,
        datos: resultado.config,
        incluirContactoCliente: resultado.incluirContactoCliente,
        servicios: servicios,
      );
      if (!mounted) return;
      await _impresor.mostrar(
        bytes,
        nombre: ReciboService.nombreArchivo(orden),
      );
    } catch (e) {
      if (!mounted) return;
      AppSnack.error(context, e);
    }
  }

  /// Genera el comprobante de trabajo y garantía en PDF.
  ///
  /// Carga los servicios de la orden antes de generar el PDF. Si la carga
  /// falla, muestra un mensaje claro y no genera el comprobante.
  Future<void> _generarComprobanteGarantia(OrdenDeTrabajo orden) async {
    final resultado = await pedirDatosTaller(
      context,
      tallerService: _tallerService,
      titulo: 'Datos del taller',
      textoConfirmar: 'Generar comprobante',
    );
    if (resultado == null) return;
    if (!mounted) return;

    final ordenId = orden.id;
    List<OrdenServicio> servicios = const [];
    if (ordenId != null) {
      try {
        servicios = await _ordenServicioService.obtenerPorOrden(ordenId);
      } catch (e) {
        if (!mounted) return;
        AppSnack.error(context, e);
        return;
      }
    }
    if (!mounted) return;

    try {
      final bytes = await _comprobanteService.generarComprobante(
        orden,
        datos: resultado.config,
        servicios: servicios,
      );
      if (!mounted) return;
      await _impresor.mostrar(
        bytes,
        nombre: _comprobanteService.nombreArchivo(orden),
      );
    } catch (e) {
      if (!mounted) return;
      AppSnack.error(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Órdenes de trabajo'),
        actions: [
          IconButton(
            onPressed: _recargar,
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Actualizar',
          ),
          BotonCerrarSesion(autenticacion: _autenticacion),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _abrirFormulario(),
        icon: const Icon(Icons.assignment_add),
        label: const Text('Nueva'),
      ),
      body: Column(
        children: [
          Buscador(
            hint: 'Buscar por placa, cliente o nº de orden',
            onChanged: (texto) => setState(() => _busqueda = texto),
          ),
          _FiltroEstado(
            seleccionado: _filtro,
            onSeleccion: (estado) => setState(() => _filtro = estado),
          ),
          Expanded(
            child: AsyncView<OrdenDeTrabajo>(
              controller: _controller,
              onRetry: _recargar,
              emptyBuilder: (_) => const _EmptyOrdenes(),
              builder: (context, ordenes) {
                final filtradas = _filtrar(ordenes);

                if (filtradas.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        _filtro == null
                            ? 'No hay órdenes que coincidan con la búsqueda'
                            : 'No hay órdenes en este estado',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  );
                }

                return RefreshIndicator(
                  onRefresh: _recargar,
                  child: ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                    itemCount: filtradas.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final orden = filtradas[index];
                      return _OrdenCard(
                        orden: orden,
                        onEditar: () => _abrirFormulario(orden: orden),
                        onEliminar: () => _eliminar(orden),
                        onRecibo: () => _generarRecibo(orden),
                        onComprobante: () => _generarComprobanteGarantia(orden),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Fila de filtros rápidos por estado.
class _FiltroEstado extends StatelessWidget {
  const _FiltroEstado({required this.seleccionado, required this.onSeleccion});

  final EstadoOrden? seleccionado;
  final ValueChanged<EstadoOrden?> onSeleccion;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 56,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        children: [
          FilterChip(
            label: const Text('Todas'),
            selected: seleccionado == null,
            onSelected: (_) => onSeleccion(null),
          ),
          const SizedBox(width: 8),
          for (final estado in EstadoOrden.values) ...[
            FilterChip(
              label: Text(estado.etiqueta),
              selected: seleccionado == estado,
              onSelected: (_) =>
                  onSeleccion(seleccionado == estado ? null : estado),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }
}

class _OrdenCard extends StatelessWidget {
  const _OrdenCard({
    required this.orden,
    required this.onEditar,
    required this.onEliminar,
    required this.onRecibo,
    required this.onComprobante,
  });

  final OrdenDeTrabajo orden;
  final VoidCallback onEditar;
  final VoidCallback onEliminar;
  final VoidCallback onRecibo;
  final VoidCallback onComprobante;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final vehiculo = orden.vehiculo;
    final cliente = vehiculo?.cliente;

    return Card(
      child: InkWell(
        onTap: onEditar,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 8, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      vehiculo == null
                          ? 'Vehículo eliminado'
                          : '${vehiculo.marca} ${vehiculo.modelo}',
                      style: tema.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  _BadgeEstado(estado: orden.estado),
                  PopupMenuButton<String>(
                    tooltip: 'Acciones',
                    onSelected: (opcion) {
                      if (opcion == 'recibo') onRecibo();
                      if (opcion == 'comprobante') onComprobante();
                      if (opcion == 'editar') onEditar();
                      if (opcion == 'eliminar') onEliminar();
                    },
                    itemBuilder: (context) => const [
                      PopupMenuItem(
                        value: 'recibo',
                        child: ListTile(
                          leading: Icon(Icons.picture_as_pdf_outlined),
                          title: Text('Generar recibo'),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                      PopupMenuItem(
                        value: 'comprobante',
                        child: ListTile(
                          leading: Icon(Icons.verified_outlined),
                          title: Text('Comprobante de garantía'),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                      PopupMenuItem(
                        value: 'editar',
                        child: ListTile(
                          leading: Icon(Icons.edit_outlined),
                          title: Text('Editar'),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                      PopupMenuItem(
                        value: 'eliminar',
                        child: ListTile(
                          leading: Icon(Icons.delete_outline_rounded),
                          title: Text('Eliminar'),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              if (vehiculo != null) ...[
                const SizedBox(height: 4),
                Text(
                  'Placa ${vehiculo.placa}'
                  '${cliente != null ? ' · ${cliente.nombreCompleto}' : ''}',
                  style: tema.textTheme.bodySmall?.copyWith(
                    color: tema.colorScheme.onSurfaceVariant,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(
                    Icons.event_outlined,
                    size: 15,
                    color: tema.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    orden.fechaDeIngreso == null
                        ? 'Sin fecha de ingreso'
                        : 'Ingreso ${_formatearFecha(orden.fechaDeIngreso!)}',
                    style: tema.textTheme.bodySmall?.copyWith(
                      color: tema.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (orden.fechaDeEntrega != null) ...[
                    const SizedBox(width: 12),
                    Icon(
                      Icons.event_available_outlined,
                      size: 15,
                      color: tema.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      'Entrega ${_formatearFecha(orden.fechaDeEntrega!)}',
                      style: tema.textTheme.bodySmall?.copyWith(
                        color: tema.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const Spacer(),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        formatearDinero(orden.costo),
                        style: tema.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: tema.colorScheme.primary,
                        ),
                      ),
                      // El saldo solo aporta información cuando el cliente
                      // abonó algo: sin anticipo, el saldo es el costo.
                      if (orden.anticipo > 0) ...[
                        const SizedBox(height: 2),
                        Text(
                          'Saldo ${formatearDinero(orden.saldoPendiente)}',
                          style: tema.textTheme.bodySmall?.copyWith(
                            color: orden.saldoPendiente > 0
                                ? tema.colorScheme.onSurfaceVariant
                                : tema.colorScheme.error,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
              if ((orden.descripcionDelCaso ?? '').isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  orden.descripcionDelCaso!,
                  style: tema.textTheme.bodySmall?.copyWith(
                    color: tema.colorScheme.onSurfaceVariant,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Formatea una fecha como `dd/mm/yyyy`.
  static String _formatearFecha(DateTime fecha) {
    final dia = fecha.day.toString().padLeft(2, '0');
    final mes = fecha.month.toString().padLeft(2, '0');
    return '$dia/$mes/${fecha.year}';
  }
}

/// Etiqueta con el color del estado de la orden.
class _BadgeEstado extends StatelessWidget {
  const _BadgeEstado({required this.estado});

  final EstadoOrden estado;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;

    final (Color fondo, Color texto) = switch (estado) {
      EstadoOrden.pendiente => (
        esquema.errorContainer,
        esquema.onErrorContainer,
      ),
      EstadoOrden.enProceso => (
        esquema.tertiaryContainer,
        esquema.onTertiaryContainer,
      ),
      EstadoOrden.entregado => (
        esquema.secondaryContainer,
        esquema.onSecondaryContainer,
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        estado.etiqueta,
        style: TextStyle(
          color: texto,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _EmptyOrdenes extends StatelessWidget {
  const _EmptyOrdenes();

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.assignment_outlined,
              size: 64,
              color: tema.colorScheme.outline,
            ),
            const SizedBox(height: 16),
            Text(
              'Aún no hay órdenes de trabajo',
              style: tema.textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              'Registra la primera orden con el botón "Nueva".',
              style: tema.textTheme.bodyMedium?.copyWith(
                color: tema.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
