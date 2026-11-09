import 'package:flutter/material.dart';

import '../../core/busqueda.dart';
import '../../core/lista_controller.dart';
import '../../models/cliente.dart';
import '../../services/auth_service.dart';
import '../../services/cliente_service.dart';
import '../../widgets/app_snack.dart';
import '../../widgets/async_view.dart';
import '../../widgets/boton_cerrar_sesion.dart';
import '../../widgets/buscador.dart';
import '../../widgets/confirm_dialog.dart';
import 'cliente_form_screen.dart';

/// Listado de clientes del taller.
class ClientesListScreen extends StatefulWidget {
  const ClientesListScreen({super.key, this.servicio, this.autenticacion});

  /// Servicio de datos. Se crea uno por defecto si no se inyecta.
  final ClienteService? servicio;

  /// Autenticación del botón de cerrar sesión.
  ///
  /// Si es `null` se crea una real contra Supabase.
  final AuthService? autenticacion;

  @override
  State<ClientesListScreen> createState() => ClientesListScreenState();
}

/// Estado del listado de clientes.
///
/// Es público porque [HomeScreen] lo usa para recargar los datos cuando el
/// módulo vuelve a quedar visible.
class ClientesListScreenState extends State<ClientesListScreen> {
  late final ClienteService _servicio = widget.servicio ?? ClienteService();

  late final AuthService _autenticacion =
      widget.autenticacion ?? SupabaseAuthService();

  /// Datos de la lista. Se conservan en memoria para poder refrescarlos sin
  /// volver a montar la lista entera.
  late final ListaController<Cliente> _controller = ListaController<Cliente>(
    cargar: () => _servicio.obtenerClientes(),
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

  /// Vuelve a pedir los clientes al servidor.
  ///
  /// La ejecuta [HomeScreen] al cambiar de pestaña y el propio listado tras
  /// guardar o eliminar un cliente.
  Future<void> recargar() => _recargar();

  /// Recarga los datos y avisa si la recarga falla.
  ///
  /// Cuando ya hay clientes en pantalla la lista se mantiene (con los datos
  /// anteriores) y el error se comunica con un SnackBar que ofrece
  /// reintentar. Si no hay ningún cliente, el error lo muestra el propio
  /// listado a pantalla completa.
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

  /// Clientes que coinciden con el texto del buscador.
  List<Cliente> _filtrar(List<Cliente> clientes) {
    if (_busqueda.trim().isEmpty) return clientes;
    return clientes
        .where((cliente) => coincideConBusqueda(_busqueda, [
              cliente.nombre,
              cliente.apellido,
              cliente.telefono,
              cliente.correo,
              cliente.direccion,
            ]))
        .toList();
  }

  Future<void> _abrirFormulario({Cliente? cliente}) async {
    final esEdicion = cliente != null;

    final resultado = await Navigator.of(context).push<Cliente>(
      MaterialPageRoute(
        builder: (_) => ClienteFormScreen(
          cliente: cliente,
          servicio: _servicio,
        ),
      ),
    );
    if (!mounted) return;
    if (resultado == null) return;

    await _recargar();
    if (!mounted) return;
    AppSnack.exito(
      context,
      esEdicion ? 'Cliente actualizado' : 'Cliente registrado',
    );
  }

  Future<void> _eliminar(Cliente cliente) async {
    final id = cliente.id;
    if (id == null) return;

    final confirmado = await confirmarAccion(
      context,
      titulo: 'Eliminar cliente',
      mensaje:
          '¿Eliminar a ${cliente.nombreCompleto}? Esta acción no se puede '
          'deshacer.',
    );
    if (!confirmado || !mounted) return;

    try {
      await _servicio.eliminarCliente(id);
      if (!mounted) return;
      await _recargar();
      if (!mounted) return;
      AppSnack.exito(context, 'Cliente eliminado');
    } catch (e) {
      if (!mounted) return;
      AppSnack.error(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Clientes'),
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
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('Nuevo'),
      ),
      body: Column(
        children: [
          Buscador(
            hint: 'Buscar por nombre, teléfono o correo',
            onChanged: (texto) => setState(() => _busqueda = texto),
          ),
          Expanded(
            child: AsyncView<Cliente>(
              controller: _controller,
              onRetry: _recargar,
              emptyBuilder: (_) => const _EmptyClientes(),
              builder: (context, clientes) {
                final filtrados = _filtrar(clientes);

                if (filtrados.isEmpty) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'No hay clientes que coincidan con la búsqueda',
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
                      final cliente = filtrados[index];
                      return _ClienteCard(
                        cliente: cliente,
                        onEditar: () => _abrirFormulario(cliente: cliente),
                        onEliminar: () => _eliminar(cliente),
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

class _ClienteCard extends StatelessWidget {
  const _ClienteCard({
    required this.cliente,
    required this.onEditar,
    required this.onEliminar,
  });

  final Cliente cliente;
  final VoidCallback onEditar;
  final VoidCallback onEliminar;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);

    return Card(
      child: InkWell(
        onTap: onEditar,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: tema.colorScheme.primaryContainer,
                child: Text(
                  _iniciales(cliente),
                  style: TextStyle(
                    color: tema.colorScheme.onPrimaryContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cliente.nombreCompleto,
                      style: tema.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      cliente.telefono,
                      style: tema.textTheme.bodySmall?.copyWith(
                        color: tema.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if ((cliente.correo ?? '').isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        cliente.correo!,
                        style: tema.textTheme.bodySmall?.copyWith(
                          color: tema.colorScheme.onSurfaceVariant,
                        ),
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

  /// Iniciales del cliente para el avatar.
  static String _iniciales(Cliente cliente) {
    final nombre = cliente.nombre.trim();
    final apellido = cliente.apellido.trim();
    if (nombre.isEmpty && apellido.isEmpty) return '?';
    final inicialNombre = nombre.isNotEmpty ? nombre[0] : '';
    final inicialApellido = apellido.isNotEmpty ? apellido[0] : '';
    return (inicialNombre + inicialApellido).toUpperCase();
  }
}

class _EmptyClientes extends StatelessWidget {
  const _EmptyClientes();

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
              Icons.people_outline_rounded,
              size: 64,
              color: tema.colorScheme.outline,
            ),
            const SizedBox(height: 16),
            Text(
              'Aún no hay clientes',
              style: tema.textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              'Registra el primer cliente con el botón "Nuevo".',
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
