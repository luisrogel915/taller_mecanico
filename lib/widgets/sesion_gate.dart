import 'dart:async';

import 'package:flutter/material.dart';

import '../screens/home_screen.dart';
import '../screens/login_screen.dart';
import '../services/auth_service.dart';

/// Pantalla raíz: login si no hay sesión y la app del taller si la hay.
///
/// Escucha los cambios de sesión de Supabase, así que al iniciar o cerrar
/// sesión cambia de pantalla sin navegación manual. Al arrancar la app,
/// Supabase restaura la sesión guardada en el dispositivo, de modo que el
/// usuario no tiene que volver a entrar cada vez.
class SesionGate extends StatefulWidget {
  const SesionGate({
    super.key,
    this.autenticacion,
    this.alAutenticado,
  });

  /// Autenticación a usar. Si es `null` se crea una real contra Supabase.
  final AuthService? autenticacion;

  /// Constructor de la pantalla con sesión iniciada.
  ///
  /// Por defecto se muestra [HomeScreen]. Se inyecta en las pruebas para no
  /// montar los servicios reales.
  final WidgetBuilder? alAutenticado;

  @override
  State<SesionGate> createState() => _SesionGateState();
}

class _SesionGateState extends State<SesionGate> {
  late final AuthService _auth = widget.autenticacion ?? SupabaseAuthService();

  /// `true` si Supabase restauró o abrió una sesión.
  late bool _haySesion = _auth.haySesion;

  StreamSubscription<bool>? _suscripcion;

  @override
  void initState() {
    super.initState();
    _suscripcion = _auth.cambiosDeSesion.listen(_alCambiarSesion);
  }

  @override
  void dispose() {
    _suscripcion?.cancel();
    super.dispose();
  }

  void _alCambiarSesion(bool haySesion) {
    if (!mounted || haySesion == _haySesion) return;
    setState(() => _haySesion = haySesion);
  }

  /// Relee la sesión después de un intento de login.
  ///
  /// Es un respaldo del stream: si el evento tarda en llegar, la pantalla
  /// cambia igualmente.
  void _refrescarSesion() {
    if (!mounted) return;
    final hay = _auth.haySesion;
    if (hay != _haySesion) setState(() => _haySesion = hay);
  }

  @override
  Widget build(BuildContext context) {
    if (_haySesion) {
      final alAutenticado = widget.alAutenticado;
      if (alAutenticado != null) return alAutenticado(context);
      return HomeScreen(autenticacion: _auth);
    }

    return LoginScreen(
      autenticacion: _auth,
      alEntrar: _refrescarSesion,
    );
  }
}
