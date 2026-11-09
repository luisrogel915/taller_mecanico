import 'dart:async';

import 'package:flutter/material.dart';

import '../core/sesion.dart';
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

  /// Aviso que se muestra en el login cuando la sesión dejó de ser válida.
  String? _aviso;

  StreamSubscription<bool>? _suscripcion;

  @override
  void initState() {
    super.initState();
    _suscripcion = _auth.cambiosDeSesion.listen(_alCambiarSesion);
    AvisoSesion.instancia.addListener(_alRecibirAviso);
  }

  @override
  void dispose() {
    AvisoSesion.instancia.removeListener(_alRecibirAviso);
    _suscripcion?.cancel();
    super.dispose();
  }

  void _alCambiarSesion(bool haySesion) {
    if (!mounted || haySesion == _haySesion) return;
    setState(() {
      _haySesion = haySesion;
      if (haySesion) _aviso = null;
    });
  }

  /// Relee la sesión después de un intento de login.
  ///
  /// Es un respaldo del stream: si el evento tarda en llegar, la pantalla
  /// cambia igualmente.
  void _refrescarSesion() {
    if (!mounted) return;
    final hay = _auth.haySesion;
    if (hay != _haySesion) {
      setState(() {
        _haySesion = hay;
        if (hay) _aviso = null;
      });
    }
  }

  /// Reacciona a un error de sesión detectado por cualquier servicio.
  ///
  /// Si había sesión, la cierra y deja que el stream de Supabase cambie la
  /// pantalla. Si ya no había (el SDK la cerró al no poder refrescar el
  /// token), solo deja el aviso para el login.
  void _alRecibirAviso() {
    if (!mounted) return;
    final estabaDentro = _haySesion;
    setState(() => _aviso = mensajeSesionExpirada);
    if (estabaDentro) unawaited(_cerrarSesion());
  }

  Future<void> _cerrarSesion() async {
    try {
      await _auth.cerrarSesion();
    } catch (_) {
      // El SDK borra la sesión local antes de llamar al servidor, así que el
      // login sigue siendo el estado correcto aunque la red falle.
    }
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
      mensajeInicial: _aviso,
      alEntrar: _refrescarSesion,
    );
  }
}
