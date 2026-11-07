import 'package:flutter/material.dart';

import '../../core/busqueda.dart';
import '../../core/lista_controller.dart';
import '../../models/vehiculo.dart';
import '../../services/auth_service.dart';
import '../../services/cliente_service.dart';
import '../../services/vehiculo_service.dart';
import '../../widgets/app_snack.dart';
import '../../widgets/async_view.dart';
import '../../widgets/boton_cerrar_sesion.dart';
import '../../widgets/buscador.dart';
import '../../widgets/confirm_dialog.dart';
import 'vehiculo_form_screen.dart';

/// Listado de vehículos del taller.
class VehiculosListScreen extends StatefulWidget {
  const VehiculosListScreen({
    super.key,
    this.servicio,
    this.clienteService,
    this.autenticacion,
  });

  /// Servicio de datos. Se crea uno por defecto si no se inyecta.
  final VehiculoService? servicio;

  /// Servicio de clientes, usado por el formulario para el de propietario.
  final ClienteService? clienteService;

  /// Autenticación del botón de cerrar sesión.
  ///
  /// Si es `null` se crea una real contra Supabase.
  final AuthService? autenticacion;

  @override
  State<VehiculosListScreen> createState() => VehiculosListScreenState();
}

/// Estado del listado de vehículos.
///
/// Es público porque [HomeScreen] lo usa para recargar los datos cuando el
/// módulo vuelve a quedar visible.
class VehiculosListScreenState extends State<VehiculosListScreen> {
  late final VehiculoService _servicio = widget.servicio ?? VehiculoService();
  late final ClienteService _clienteService =
      widget.clienteService ?? ClienteService();
  late final AuthService _autenticacion =
      widget.autenticacion ?? SupabaseAuthService();

  /// Datos de la lista. Se conservan en memoria para poder refrescarlos sin
  /// volver a montar la lista entera.
  late final ListaController<Vehiculo> _controller =
      ListaController<Vehiculo>(
    cargar: () => _servicio.obtenerVehiculos(),
  );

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

  /// Vuelve a pedir los vehículos al servidor.
  ///
  /// La ejecuta [HomeScreen] al cambiar de pestaña y el propio listado tras
  /// guardar o eliminar un vehículo.
  Future<void> recargar() => _recargar();

  /// Recarga los datos y avisa si la recarga falla.
  Future<void> _recargar() async {
    await _controller.recargar();
    if (!mounted) return;

    final error = _controller.error;
    if (error == null) return;
    if (!_controller.hayDatos) return;

    AppSnack.error(
      context,
      error,
      accion: 'Reintentar',
      onAccion: _recargar,
    );
  }

  /// Vehículos que coinciden con el texto del buscador.
  List<Vehiculo> _filtrar(List<Vehiculo> vehiculos) {
    if (_busqueda.trim().isEmpty) return vehiculos;
    return vehiculos
        .where((vehiculo) => coincideConBusqueda(_busqueda, [
              vehiculo.marca,
              vehiculo.modelo,
              vehiculo.placa,
              '${vehiculo.anio}',
              vehiculo.cliente?.nombre,
              vehiculo.cliente?.apellido,
            ]))
        .toList();
  }

  Future<void> _abrirFormulario({Vehiculo? vehiculo}) async {
    final esEdicion = vehiculo != null;

    final resultado = await Navigator.of(context).push<Vehiculo>(
      MaterialPageRoute(
        builder: (_) => VehiculoFormScreen(
          vehiculo: vehiculo,
          vehiculoService: _servicio,
          clienteService: _clienteService,
        ),
      ),
    );
    if (!mounted) return;
    if (resultado == null) return;

    await _recargar();
    if (!mounted) return;
    AppSnack.exito(
      context,
      esEdicion ? 'Vehículo actualizado' : 'Vehículo registrado',
    );
  }

  Future<void> _eliminar(Vehiculo vehiculo) async {
    final id = vehiculo.id;
    if (id == null) return;

    final confirmado = await confirmarAccion(
      context,
      titulo: 'Eliminar vehículo',
      mensaje:
          '¿Eliminar el vehículo ${vehiculo.descripcion}? Esta acción no se '
          'puede deshacer.',
    );
    if (!confirmado || !mounted) return;

    try {
      await _servicio.eliminarVehiculo(id);
      if (!mounted) return;
      await _recargar();
      if (!mounted) return;
      AppSnack.exito(context, 'Vehículo eliminado');
    } catch (e) {
      if (!mounted) return;
      AppSnack.error(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Vehículos'),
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
        icon: const Icon(Icons.add_road_rounded),
        label: const Text('Nuevo'),
      ),
      body: Column(
        children: [
          Buscador(
            hint: 'Buscar por marca, modelo o placa',
            onChanged: (texto) => setState(() => _busqueda = texto),
          ),
          Expanded(
            child: AsyncView<Vehiculo>(
              controller: _controller,
              onRetry: _recargar,
              emptyBuilder: (_) => const _EmptyVehiculos(),
              builder: (context, vehiculos) {
                final filtrados = _filtrar(vehiculos);

                if (filtrados.isEmpty) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'No hay vehículos que coincidan con la búsqueda',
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
                    itemCount: filtrados.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final vehiculo = filtrados[index];
                      return _VehiculoCard(
                        vehiculo: vehiculo,
                        onEditar: () => _abrirFormulario(vehiculo: vehiculo),
                        onEliminar: () => _eliminar(vehiculo),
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

class _VehiculoCard extends StatelessWidget {
  const _VehiculoCard({
    required this.vehiculo,
    required this.onEditar,
    required this.onEliminar,
  });

  final Vehiculo vehiculo;
  final VoidCallback onEditar;
  final VoidCallback onEliminar;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final cliente = vehiculo.cliente;

    return Card(
      child: InkWell(
        onTap: onEditar,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 8, 14),
          child: Row(
            children: [
              _miniatura(tema),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${vehiculo.marca} ${vehiculo.modelo}',
                      style: tema.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Placa ${vehiculo.placa} · ${vehiculo.anio}',
                      style: tema.textTheme.bodySmall?.copyWith(
                        color: tema.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (cliente != null) ...[
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Icon(
                            Icons.person_outline_rounded,
                            size: 14,
                            color: tema.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              cliente.nombreCompleto,
                              style: tema.textTheme.bodySmall?.copyWith(
                                color: tema.colorScheme.onSurfaceVariant,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Acciones',
                onSelected: (opcion) {
                  if (opcion == 'editar') onEditar();
                  if (opcion == 'eliminar') onEliminar();
                },
                itemBuilder: (context) => const [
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
        ),
      ),
    );
  }

  /// Miniatura con la foto del vehículo o el icono de coche.
  Widget _miniatura(ThemeData tema) {
    final esquema = tema.colorScheme;
    final url = vehiculo.fotoUrl;

    final Widget contenido;
    if (url != null && url.isNotEmpty) {
      contenido = Image.network(
        url,
        width: 46,
        height: 46,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _icono(esquema),
        loadingBuilder: (context, child, progreso) => progreso == null
            ? child
            : _icono(esquema),
      );
    } else {
      contenido = _icono(esquema);
    }

    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        color: esquema.secondaryContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      clipBehavior: Clip.antiAlias,
      child: contenido,
    );
  }

  Widget _icono(ColorScheme esquema) {
    return Center(
      child: Icon(
        Icons.directions_car_filled_outlined,
        color: esquema.onSecondaryContainer,
      ),
    );
  }
}

class _EmptyVehiculos extends StatelessWidget {
  const _EmptyVehiculos();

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
              Icons.directions_car_outlined,
              size: 64,
              color: tema.colorScheme.outline,
            ),
            const SizedBox(height: 16),
            Text(
              'Aún no hay vehículos',
              style: tema.textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              'Registra el primer vehículo con el botón "Nuevo".',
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
