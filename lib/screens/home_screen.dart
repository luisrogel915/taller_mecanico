import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../services/cliente_service.dart';
import '../services/orden_de_trabajo_service.dart';
import '../services/vehiculo_service.dart';
import 'clientes/clientes_list_screen.dart';
import 'ordenes/ordenes_list_screen.dart';
import 'vehiculos/vehiculos_list_screen.dart';

/// Pantalla principal con la navegación entre los tres módulos del taller.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.autenticacion});

  /// Autenticación del botón de cerrar sesión.
  ///
  /// Si es `null` se crea una real contra Supabase.
  final AuthService? autenticacion;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _indice = 0;

  /// Autenticación compartida por los tres módulos.
  late final AuthService _autenticacion =
      widget.autenticacion ?? SupabaseAuthService();

  /// Servicios compartidos por los tres módulos.
  ///
  /// Se crean una sola vez para que todos los listados y formularios
  /// hablen con la misma instancia de Supabase.
  late final ClienteService _clienteService = ClienteService();
  late final VehiculoService _vehiculoService = VehiculoService();
  late final OrdenDeTrabajoService _ordenService = OrdenDeTrabajoService();

  /// Claves para poder pedirle a cada listado que recargue sus datos.
  final _claveClientes = GlobalKey<ClientesListScreenState>();
  final _claveVehiculos = GlobalKey<VehiculosListScreenState>();
  final _claveOrdenes = GlobalKey<OrdenesListScreenState>();

  /// Los módulos se mantienen vivos en un [IndexedStack] para no perder
  /// el estado de scroll.
  ///
  /// No pueden ser `const`: cada módulo necesita su propia clave global para
  /// poder recargarse al volver a la pestaña.
  late final List<Widget> _modulos = [
    ClientesListScreen(
      key: _claveClientes,
      servicio: _clienteService,
      autenticacion: _autenticacion,
    ),
    VehiculosListScreen(
      key: _claveVehiculos,
      servicio: _vehiculoService,
      autenticacion: _autenticacion,
    ),
    OrdenesListScreen(
      key: _claveOrdenes,
      servicio: _ordenService,
      vehiculoService: _vehiculoService,
      autenticacion: _autenticacion,
    ),
  ];

  /// Vuelve a pedir los datos del módulo que queda visible.
  ///
  /// Así el listado muestra siempre lo último que se guardó en los otros
  /// módulos (por ejemplo, una orden nueva aparece al cambiar de pestaña).
  void _alCambiarDePestana(int indice) {
    setState(() => _indice = indice);
    _recargarModulo(indice);
  }

  /// Pide al módulo de la pestaña [indice] que recargue sus datos.
  void _recargarModulo(int indice) {
    switch (indice) {
      case 0:
        _claveClientes.currentState?.recargar();
      case 1:
        _claveVehiculos.currentState?.recargar();
      case 2:
        _claveOrdenes.currentState?.recargar();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _indice,
        children: _modulos,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _indice,
        onDestinationSelected: _alCambiarDePestana,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.people_outline_rounded),
            selectedIcon: Icon(Icons.people_rounded),
            label: 'Clientes',
          ),
          NavigationDestination(
            icon: Icon(Icons.directions_car_outlined),
            selectedIcon: Icon(Icons.directions_car_filled_rounded),
            label: 'Vehículos',
          ),
          NavigationDestination(
            icon: Icon(Icons.assignment_outlined),
            selectedIcon: Icon(Icons.assignment_rounded),
            label: 'Órdenes',
          ),
        ],
      ),
    );
  }
}
