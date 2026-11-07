import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/theme.dart';
import 'widgets/sesion_gate.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // `isOptional` evita que un .env ausente o vacío reviente la app antes de
  // que exista interfaz: la validación de abajo muestra un mensaje claro.
  try {
    await dotenv.load(fileName: '.env', isOptional: true);
  } catch (e) {
    runApp(_ErrorDeConfiguracionApp(
      detalle: 'No se pudo leer el archivo .env: $e',
    ));
    return;
  }

  final url = dotenv.env['SUPABASE_URL']?.trim() ?? '';
  final publishableKey = dotenv.env['SUPABASE_ANON_KEY']?.trim() ?? '';

  // La URL debe ser completa y cifrada (https://<ref>.supabase.co). Si solo
  // tiene el identificador del proyecto, Supabase no puede construir el
  // cliente y la app no podría leer nada.
  if (!url.startsWith('https://') || publishableKey.isEmpty) {
    runApp(const _ErrorDeConfiguracionApp());
    return;
  }

  try {
    await Supabase.initialize(
      url: url,
      publishableKey: publishableKey,
    );
  } catch (e) {
    runApp(_ErrorDeConfiguracionApp(detalle: e.toString()));
    return;
  }

  runApp(const TallerMecanicoApp());
}

/// Raíz de la aplicación del taller mecánico.
class TallerMecanicoApp extends StatelessWidget {
  const TallerMecanicoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Taller Mecánico',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.claro,
      // `SesionGate` muestra el login si no hay sesión y el taller si la hay.
      // Supabase restaura la sesión guardada al arrancar, así que el usuario
      // no tiene que volver a entrar cada vez.
      home: const SesionGate(),
    );
  }
}

/// Pantalla mostrada cuando la conexión con Supabase no está configurada.
class _ErrorDeConfiguracionApp extends StatelessWidget {
  const _ErrorDeConfiguracionApp({this.detalle});

  final String? detalle;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.claro,
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.cloud_off_rounded, size: 64),
                const SizedBox(height: 16),
                Text(
                  'No se pudo conectar con Supabase',
                  style: Theme.of(context).textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 10),
                const Text(
                  'Revisa el archivo .env. La URL debe tener el formato '
                  'https://<tu-proyecto>.supabase.co',
                  textAlign: TextAlign.center,
                ),
                if (detalle != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    detalle!,
                    style: Theme.of(context).textTheme.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
