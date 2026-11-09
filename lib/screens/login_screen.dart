import 'package:flutter/material.dart';

import '../core/app_exception.dart';
import '../services/auth_service.dart';

/// Pantalla de inicio de sesión del taller.
///
/// No ofrece registro: la cuenta la crea el administrador desde el panel de
/// Supabase (Authentication > Users).
class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    required this.autenticacion,
    this.mensajeInicial,
    this.alEntrar,
  });

  /// Servicio de autenticación a usar.
  final AuthService autenticacion;

  /// Aviso que se muestra al abrir la pantalla.
  ///
  /// Se usa, por ejemplo, cuando la sesión anterior expiró.
  final String? mensajeInicial;

  /// Se llama cuando el inicio de sesión se completa.
  ///
  /// El cambio de pantalla lo decide [SesionGate] escuchando la sesión; este
  /// callback es el respaldo por si el evento tarda en llegar.
  final VoidCallback? alEntrar;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _correo = TextEditingController();
  final _contrasena = TextEditingController();

  /// `true` mientras se espera la respuesta de Supabase.
  bool _cargando = false;

  /// `true` si la contraseña se muestra en texto claro.
  bool _verContrasena = false;

  /// Mensaje en español del último error (o el aviso inicial).
  String? _mensaje;

  @override
  void initState() {
    super.initState();
    _mensaje = widget.mensajeInicial;
  }

  @override
  void didUpdateWidget(covariant LoginScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.mensajeInicial != null &&
        widget.mensajeInicial != oldWidget.mensajeInicial) {
      setState(() => _mensaje = widget.mensajeInicial);
    }
  }

  @override
  void dispose() {
    _correo.dispose();
    _contrasena.dispose();
    super.dispose();
  }

  /// Valida el formulario e intenta iniciar sesión.
  Future<void> _entrar() async {
    if (_cargando) return;

    final form = _formKey.currentState;
    if (form == null || !form.validate()) return;

    FocusScope.of(context).unfocus();
    setState(() {
      _cargando = true;
      _mensaje = null;
    });

    try {
      await widget.autenticacion.iniciarSesion(
        correo: _correo.text,
        contrasena: _contrasena.text,
      );
      if (!mounted) return;
      widget.alEntrar?.call();
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() => _mensaje = e.mensaje);
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _mensaje = 'No se pudo iniciar sesión. Inténtalo de nuevo.',
      );
    } finally {
      // Si el login tuvo éxito la pantalla ya se desmontó: no hay nada que
      // actualizar.
      if (mounted) setState(() => _cargando = false);
    }
  }

  /// El correo debe tener forma de dirección (algo@dominio.ext).
  String? _validarCorreo(String? valor) {
    final correo = (valor ?? '').trim();
    if (correo.isEmpty) return 'Escribe tu correo electrónico.';

    final patron = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
    if (!patron.hasMatch(correo)) {
      return 'Escribe un correo electrónico válido.';
    }
    return null;
  }

  /// La contraseña solo se comprueba que no esté vacía.
  ///
  /// La longitud mínima la impone Supabase al crear la cuenta; rechazarla aquí
  /// podría bloquear una contraseña válida si el proyecto usa otra política.
  String? _validarContrasena(String? valor) {
    if ((valor ?? '').isEmpty) return 'Escribe tu contraseña.';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final esquema = tema.colorScheme;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(
                    Icons.car_repair_rounded,
                    size: 56,
                    color: esquema.primary,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Taller Mecánico',
                    style: tema.textTheme.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Inicia sesión para continuar',
                    style: tema.textTheme.bodyMedium?.copyWith(
                      color: esquema.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: AutofillGroup(
                        child: Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (_mensaje != null) ...[
                                _Aviso(mensaje: _mensaje!),
                                const SizedBox(height: 16),
                              ],
                              TextFormField(
                                key: const Key('login-correo'),
                                controller: _correo,
                                enabled: !_cargando,
                                keyboardType: TextInputType.emailAddress,
                                textInputAction: TextInputAction.next,
                                autofillHints: const [AutofillHints.email],
                                autocorrect: false,
                                decoration: const InputDecoration(
                                  labelText: 'Correo electrónico',
                                  prefixIcon:
                                      Icon(Icons.alternate_email_rounded),
                                ),
                                validator: _validarCorreo,
                              ),
                              const SizedBox(height: 16),
                              TextFormField(
                                key: const Key('login-contrasena'),
                                controller: _contrasena,
                                enabled: !_cargando,
                                obscureText: !_verContrasena,
                                textInputAction: TextInputAction.done,
                                autofillHints: const [AutofillHints.password],
                                decoration: InputDecoration(
                                  labelText: 'Contraseña',
                                  prefixIcon: const Icon(Icons.lock_outline),
                                  suffixIcon: IconButton(
                                    onPressed: _cargando
                                        ? null
                                        : () => setState(
                                              () => _verContrasena =
                                                  !_verContrasena,
                                            ),
                                    icon: Icon(
                                      _verContrasena
                                          ? Icons.visibility_off_rounded
                                          : Icons.visibility_rounded,
                                    ),
                                    tooltip: _verContrasena
                                        ? 'Ocultar contraseña'
                                        : 'Mostrar contraseña',
                                  ),
                                ),
                                validator: _validarContrasena,
                                onFieldSubmitted: (_) => _entrar(),
                              ),
                              const SizedBox(height: 24),
                              FilledButton(
                                key: const Key('login-entrar'),
                                onPressed: _cargando ? null : _entrar,
                                child: _cargando
                                    ? const SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Text('Entrar'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'La cuenta la crea el administrador del taller.',
                    style: tema.textTheme.bodySmall?.copyWith(
                      color: esquema.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Aviso en línea con el color de error del tema.
///
/// Se usa para los errores de credenciales y para el aviso de sesión expirada,
/// así el mensaje permanece visible mientras el usuario corrige los datos.
class _Aviso extends StatelessWidget {
  const _Aviso({required this.mensaje});

  final String mensaje;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: esquema.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.error_outline_rounded,
            size: 20,
            color: esquema.onErrorContainer,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              mensaje,
              style: TextStyle(color: esquema.onErrorContainer),
            ),
          ),
        ],
      ),
    );
  }
}
