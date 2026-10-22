import 'package:flutter/material.dart';

import '../core/app_exception.dart';
import '../core/lista_controller.dart';

/// Vista genérica de un listado alimentado por un [ListaController].
///
/// Resuelve los cuatro estados de una carga asíncrona: cargando, error,
/// vacío y con datos.
///
/// Durante una recarga la lista se queda montada (el controlador conserva los
/// datos), así que no hay parpadeo ni se pierde la posición del scroll; el
/// estado de error solo se muestra a pantalla completa cuando todavía no se
/// ha cargado ningún registro.
class AsyncView<T> extends StatelessWidget {
  const AsyncView({
    super.key,
    required this.controller,
    required this.builder,
    this.isEmpty,
    this.emptyBuilder,
    this.onRetry,
    this.loading,
  });

  /// Controlador con los datos que se muestran.
  final ListaController<T> controller;

  /// Constructor del contenido cuando hay datos.
  final Widget Function(BuildContext context, List<T> datos) builder;

  /// Determina si los datos recibidos se consideran "sin resultados".
  final bool Function(List<T> datos)? isEmpty;

  /// Contenido a mostrar cuando no hay resultados.
  final WidgetBuilder? emptyBuilder;

  /// Reintento cuando la carga falla.
  final VoidCallback? onRetry;

  /// Contenido a mostrar mientras carga.
  final Widget? loading;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final datos = controller.datos;

        if (controller.cargando && !controller.hayDatos) {
          return loading ??
              const Center(
                child: CircularProgressIndicator(),
              );
        }

        if (controller.error != null && !controller.hayDatos) {
          return _ErrorState(
            error: controller.error,
            onRetry: onRetry,
          );
        }

        if (datos.isEmpty || (isEmpty != null && isEmpty!(datos))) {
          return emptyBuilder?.call(context) ??
              const Center(child: Text('No hay registros todavía'));
        }

        return builder(context, datos);
      },
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.error, this.onRetry});

  final Object? error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final mensaje = switch (error) {
      AppException e => e.mensaje,
      null => 'Ocurrió un error inesperado',
      _ => 'No se pudieron cargar los datos. Revisa tu conexión.',
    };

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_rounded,
              size: 56,
              color: tema.colorScheme.error,
            ),
            const SizedBox(height: 16),
            Text(
              'No se pudo cargar la información',
              style: tema.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              mensaje,
              style: tema.textTheme.bodyMedium?.copyWith(
                color: tema.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Reintentar'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
