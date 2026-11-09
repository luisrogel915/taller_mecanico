import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taller_mecanico/core/app_exception.dart';
import 'package:taller_mecanico/core/sesion.dart';
import 'package:taller_mecanico/screens/login_screen.dart';
import 'package:taller_mecanico/services/auth_service.dart';
import 'package:taller_mecanico/widgets/sesion_gate.dart';

/// Pruebas de la pantalla de login y del portero de sesión.
///
/// No tocan Supabase: usan una autenticación falsa que emite los mismos
/// cambios de sesión (`Stream<bool>`) que la implementación real.
void main() {
  Widget app(Widget home) => MaterialApp(home: home);

  /// Escribe las credenciales y pulsa el botón de entrar.
  Future<void> entrar(
    WidgetTester tester, {
    String correo = 'dueno@taller.com',
    String contrasena = 'secreta123',
  }) async {
    await tester.enterText(find.byKey(const Key('login-correo')), correo);
    await tester.enterText(
      find.byKey(const Key('login-contrasena')),
      contrasena,
    );
    await tester.tap(find.byKey(const Key('login-entrar')));
    await tester.pump();
  }

  group('LoginScreen', () {
    testWidgets('muestra el aviso inicial de sesión expirada', (tester) async {
      final auth = _AutenticacionFalsa();
      addTearDown(auth.dispose);

      await tester.pumpWidget(
        app(
          LoginScreen(
            autenticacion: auth,
            mensajeInicial: mensajeSesionExpirada,
          ),
        ),
      );

      expect(find.text(mensajeSesionExpirada), findsOneWidget);
    });

    testWidgets('valida que el correo y la contraseña no estén vacíos',
        (tester) async {
      final auth = _AutenticacionFalsa();
      addTearDown(auth.dispose);

      await tester.pumpWidget(app(LoginScreen(autenticacion: auth)));
      await tester.tap(find.byKey(const Key('login-entrar')));
      await tester.pump();

      expect(find.text('Escribe tu correo electrónico.'), findsOneWidget);
      expect(find.text('Escribe tu contraseña.'), findsOneWidget);
      expect(auth.correos, isEmpty, reason: 'no debe llamar al servicio');
    });

    testWidgets('rechaza un correo sin formato de dirección', (tester) async {
      final auth = _AutenticacionFalsa();
      addTearDown(auth.dispose);

      await tester.pumpWidget(app(LoginScreen(autenticacion: auth)));
      await entrar(tester, correo: 'sin-arroba');

      expect(find.text('Escribe un correo electrónico válido.'), findsOneWidget);
      expect(auth.correos, isEmpty, reason: 'no debe llamar al servicio');
    });

    testWidgets('con credenciales válidas llama al servicio y avisa de que entró',
        (tester) async {
      final auth = _AutenticacionFalsa();
      addTearDown(auth.dispose);
      var entro = false;

      await tester.pumpWidget(
        app(LoginScreen(autenticacion: auth, alEntrar: () => entro = true)),
      );
      await entrar(tester);
      await tester.pumpAndSettle();

      expect(auth.correos, ['dueno@taller.com']);
      expect(auth.contrasenas, ['secreta123']);
      expect(entro, isTrue);
    });

    testWidgets('muestra el mensaje del AppException cuando el login falla',
        (tester) async {
      final auth = _AutenticacionFalsa()
        ..errorDeLogin = const AppException('Correo o contraseña incorrectos.');
      addTearDown(auth.dispose);
      var entro = false;

      await tester.pumpWidget(
        app(LoginScreen(autenticacion: auth, alEntrar: () => entro = true)),
      );
      await entrar(tester);
      await tester.pumpAndSettle();

      expect(find.text('Correo o contraseña incorrectos.'), findsOneWidget);
      expect(entro, isFalse);
    });

    testWidgets('muestra un mensaje genérico ante un error inesperado',
        (tester) async {
      final auth = _AutenticacionFalsa()
        ..errorInesperado = StateError('falló algo raro');
      addTearDown(auth.dispose);

      await tester.pumpWidget(app(LoginScreen(autenticacion: auth)));
      await entrar(tester);
      await tester.pumpAndSettle();

      expect(
        find.text('No se pudo iniciar sesión. Inténtalo de nuevo.'),
        findsOneWidget,
      );
    });

    testWidgets('deshabilita el botón y muestra el indicador mientras espera',
        (tester) async {
      final auth = _AutenticacionFalsa()..espera = Completer<void>();
      addTearDown(auth.dispose);

      await tester.pumpWidget(app(LoginScreen(autenticacion: auth)));
      await entrar(tester);

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      final boton = tester.widget<FilledButton>(
        find.byKey(const Key('login-entrar')),
      );
      expect(boton.onPressed, isNull);

      auth.espera!.complete();
      await tester.pumpAndSettle();

      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('el botón del ojo muestra y oculta la contraseña',
        (tester) async {
      final auth = _AutenticacionFalsa();
      addTearDown(auth.dispose);

      await tester.pumpWidget(app(LoginScreen(autenticacion: auth)));

      expect(find.byTooltip('Mostrar contraseña'), findsOneWidget);
      await tester.tap(find.byTooltip('Mostrar contraseña'));
      await tester.pump();

      expect(find.byTooltip('Ocultar contraseña'), findsOneWidget);
    });
  });

  group('SesionGate', () {
    Widget conPortero(_AutenticacionFalsa auth) {
      return app(
        SesionGate(
          autenticacion: auth,
          alAutenticado: (_) => const _PantallaDentro(),
        ),
      );
    }

    testWidgets('sin sesión muestra el login', (tester) async {
      final auth = _AutenticacionFalsa();
      addTearDown(auth.dispose);

      await tester.pumpWidget(conPortero(auth));
      await tester.pump();

      expect(find.byKey(const Key('login-entrar')), findsOneWidget);
      expect(find.text('Dentro'), findsNothing);
    });

    testWidgets('con sesión muestra la pantalla autenticada', (tester) async {
      final auth = _AutenticacionFalsa(haySesion: true);
      addTearDown(auth.dispose);

      await tester.pumpWidget(conPortero(auth));
      await tester.pump();

      expect(find.text('Dentro'), findsOneWidget);
      expect(find.byKey(const Key('login-entrar')), findsNothing);
    });

    testWidgets('cambia a la pantalla autenticada cuando el stream emite true',
        (tester) async {
      final auth = _AutenticacionFalsa();
      addTearDown(auth.dispose);

      await tester.pumpWidget(conPortero(auth));
      await tester.pump();

      auth.emitirSesion(true);
      await tester.pumpAndSettle();

      expect(find.text('Dentro'), findsOneWidget);
    });

    testWidgets('vuelve al login cuando el stream emite false', (tester) async {
      final auth = _AutenticacionFalsa(haySesion: true);
      addTearDown(auth.dispose);

      await tester.pumpWidget(conPortero(auth));
      await tester.pump();

      auth.emitirSesion(false);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('login-entrar')), findsOneWidget);
    });

    testWidgets('al iniciar sesión muestra la app y limpia el aviso anterior',
        (tester) async {
      final auth = _AutenticacionFalsa();
      addTearDown(auth.dispose);

      await tester.pumpWidget(conPortero(auth));
      await tester.pump();

      // Un error de sesión sin sesión activa deja el aviso en el login.
      AvisoSesion.instancia.notificar();
      await tester.pumpAndSettle();
      expect(find.text(mensajeSesionExpirada), findsOneWidget);

      await entrar(tester);
      await tester.pumpAndSettle();
      expect(find.text('Dentro'), findsOneWidget);

      // Al salir de nuevo, el aviso viejo ya no debe reaparecer.
      auth.emitirSesion(false);
      await tester.pumpAndSettle();
      expect(find.text(mensajeSesionExpirada), findsNothing);
    });

    testWidgets('un aviso con sesión la cierra y muestra la sesión expirada',
        (tester) async {
      final auth = _AutenticacionFalsa(haySesion: true);
      addTearDown(auth.dispose);

      await tester.pumpWidget(conPortero(auth));
      await tester.pump();
      expect(find.text('Dentro'), findsOneWidget);

      AvisoSesion.instancia.notificar();
      await tester.pumpAndSettle();

      expect(auth.cierres, 1, reason: 'el aviso debe cerrar la sesión');
      expect(find.byKey(const Key('login-entrar')), findsOneWidget);
      expect(find.text(mensajeSesionExpirada), findsOneWidget);
    });

    testWidgets('un aviso sin sesión solo muestra el aviso, no cierra nada',
        (tester) async {
      final auth = _AutenticacionFalsa();
      addTearDown(auth.dispose);

      await tester.pumpWidget(conPortero(auth));
      await tester.pump();

      AvisoSesion.instancia.notificar();
      await tester.pumpAndSettle();

      expect(auth.cierres, 0);
      expect(find.text(mensajeSesionExpirada), findsOneWidget);
    });
  });
}

/// Pantalla de mentira que representa la app con sesión iniciada.
class _PantallaDentro extends StatelessWidget {
  const _PantallaDentro();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(child: Text('Dentro')),
    );
  }
}

/// Autenticación falsa: guarda lo que se le pide y emite cambios de sesión.
class _AutenticacionFalsa implements AuthService {
  _AutenticacionFalsa({this.haySesion = false});

  @override
  bool haySesion;

  @override
  String? correo;

  final _cambios = StreamController<bool>.broadcast();

  /// Correos y contraseñas con los que se intentó entrar.
  final List<String> correos = [];
  final List<String> contrasenas = [];

  /// Error que lanzará el próximo intento de login, si lo hay.
  AppException? errorDeLogin;

  /// Error no controlado que lanzará el próximo intento de login, si lo hay.
  Object? errorInesperado;

  /// Si no es `null`, el login espera a que se complete antes de responder.
  Completer<void>? espera;

  /// Veces que se pidió cerrar la sesión.
  int cierres = 0;

  @override
  Stream<bool> get cambiosDeSesion => _cambios.stream;

  /// Simula un cambio de sesión (login, expiración o cierre).
  void emitirSesion(bool hay) {
    haySesion = hay;
    _cambios.add(hay);
  }

  @override
  Future<void> iniciarSesion({
    required String correo,
    required String contrasena,
  }) async {
    correos.add(correo);
    contrasenas.add(contrasena);

    if (espera != null) await espera!.future;
    if (errorDeLogin != null) throw errorDeLogin!;
    if (errorInesperado != null) throw errorInesperado!;

    this.correo = correo;
    emitirSesion(true);
  }

  @override
  Future<void> cerrarSesion() async {
    cierres++;
    emitirSesion(false);
  }

  Future<void> dispose() => _cambios.close();
}
