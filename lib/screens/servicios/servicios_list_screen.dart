import 'package:flutter/material.dart';

import '../../core/busqueda.dart';
import '../../core/formato.dart';
import '../../core/lista_controller.dart';
import '../../models/servicio.dart';
import '../../services/auth_service.dart';
import '../../services/servicio_service.dart';
import '../../widgets/app_snack.dart';
import '../../widgets/async_view.dart';
import '../../widgets/boton_cerrar_sesion.dart';
import '../../widgets/buscador.dart';
import 'servicio_form_screen.dart';

/// Listado de servicios del taller.
class ServiciosListScreen extends StatefulWidget {
  const ServiciosListScreen({super.key, this.servicio, this.autenticacion});

  /// Servicio de datos. Se crea uno por defecto si no se inyecta.
  final ServicioService? servicio;

  /// Autenticación del botón de cerrar sesión.
  ///
  /// Si es `null` se crea una real contra Supabase.
  final AuthService? autenticacion;

  @override
  State<ServiciosListScreen> createState() => ServiciosListScreenState();
}

/// Estado del listado de servicios.
///
/// Es público porque [HomeScreen] lo usa para recargar los datos cuando el
/// módulo vuelve a quedar visible.
class ServiciosListScreenState extends State<ServiciosListScreen> {
  late final ServicioService _servicio = widget.servicio ?? ServicioService();

  late final AuthService _autenticacion =
      widget.autenticacion ?? SupabaseAuthService();

  /// Datos de la lista. Se conservan en memoria para poder refrescarlos sin
  /// volver a montar la lista entera.
  late final ListaController<Servicio> _controller = ListaController<Servicio>(
    cargar: () => _servicio.obtenerServicios(),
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

  /// Vuelve a pedir los servicios al servidor.
  ///
  /// La ejecuta [HomeScreen] al cambiar de pestaña y el propio listado tras
  /// guardar o cambiar el estado de un servicio.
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

  /// Servicios que coinciden con el texto del buscador.
  List<Servicio> _filtrar(List<Servicio> servicios) {
    if (_busqueda.trim().isEmpty) return servicios;
    return servicios
        .where((servicio) => coincideConBusqueda(_busqueda, [
              servicio.nombre,
              servicio.descripcion,
            ]))
        .toList();
  }

  Future<void> _abrirFormulario({Servicio? servicio}) async {
    final esEdicion = servicio != null;

    final resultado = await Navigator.of(context).push<Servicio>(
      MaterialPageRoute(
        builder: (_) => ServicioFormScreen(
          servicio: servicio,
          servicioService: _servicio,
        ),
      ),
    );
    if (!mounted) return;
    if (resultado == null) return;

    await _recargar();
    if (!mounted) return;
    AppSnack.exito(
      context,
      esEdicion ? 'Servicio actualizado' : 'Servicio registrado',
    );
  }

  Future<void> _cambiarActivo(Servicio servicio) async {
    final id = servicio.id;
    if (id == null) return;

    final nuevoEstado = !servicio.activo;
    try {
      await _servicio.cambiarActivo(id, activo: nuevoEstado);
      if (!mounted) return;
      await _recargar();
      if (!mounted) return;
      AppSnack.exito(
        context,
        nuevoEstado ? 'Servicio activado' : 'Servicio desactivado',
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
        title: const Text('Servicios'),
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
        icon: const Icon(Icons.add_rounded),
        label: const Text('Nuevo'),
      ),
      body: Column(
        children: [
          Buscador(
            hint: 'Buscar por nombre o descripción',
            onChanged: (texto) => setState(() => _busqueda = texto),
          ),
          Expanded(
            child: AsyncView<Servicio>(
              controller: _controller,
              onRetry: _recargar,
              emptyBuilder: (_) => const _EmptyServicios(),
              builder: (context, servicios) {
                final filtrados = _filtrar(servicios);

                if (filtrados.isEmpty) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'No hay servicios que coincidan con la búsqueda',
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
                      final servicio = filtrados[index];
                      return _ServicioCard(
                        servicio: servicio,
                        onEditar: () => _abrirFormulario(servicio: servicio),
                        onCambiarActivo: () => _cambiarActivo(servicio),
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

class _ServicioCard extends StatelessWidget {
  const _ServicioCard({
    required this.servicio,
    required this.onEditar,
    required this.onCambiarActivo,
  });

  final Servicio servicio;
  final VoidCallback onEditar;
  final VoidCallback onCambiarActivo;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final esquema = tema.colorScheme;
    final inactivo = !servicio.activo;

    return Opacity(
      opacity: inactivo ? 0.72 : 1,
      child: Card(
        child: InkWell(
          onTap: onEditar,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 8, 14),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: inactivo
                        ? esquema.surfaceContainerHighest
                        : esquema.secondaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    servicio.tipo.icono,
                    color: inactivo
                        ? esquema.onSurfaceVariant
                        : esquema.onSecondaryContainer,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              servicio.nombre,
                              style: tema.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: esquema.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              servicio.tipo.etiqueta,
                              style: tema.textTheme.labelSmall?.copyWith(
                                color: esquema.onSurfaceVariant,
                              ),
                            ),
                          ),
                          if (inactivo) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: esquema.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                'Inactivo',
                                style: tema.textTheme.labelSmall?.copyWith(
                                  color: esquema.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        formatearDinero(servicio.precioBase),
                        style: tema.textTheme.bodyMedium?.copyWith(
                          color: esquema.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if ((servicio.descripcion ?? '').isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          servicio.descripcion!,
                          style: tema.textTheme.bodySmall?.copyWith(
                            color: esquema.onSurfaceVariant,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Acciones',
                  onSelected: (opcion) {
                    if (opcion == 'editar') onEditar();
                    if (opcion == 'estado') onCambiarActivo();
                  },
                  itemBuilder: (context) => [
                    const PopupMenuItem(
                      value: 'editar',
                      child: ListTile(
                        leading: Icon(Icons.edit_outlined),
                        title: Text('Editar'),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                    PopupMenuItem(
                      value: 'estado',
                      child: ListTile(
                        leading: Icon(
                          servicio.activo
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                        ),
                        title: Text(servicio.activo ? 'Desactivar' : 'Activar'),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyServicios extends StatelessWidget {
  const _EmptyServicios();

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
              Icons.home_repair_service_outlined,
              size: 64,
              color: tema.colorScheme.outline,
            ),
            const SizedBox(height: 16),
            Text(
              'Aún no hay servicios',
              style: tema.textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              'Registra el primer servicio con el botón "Nuevo".',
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
