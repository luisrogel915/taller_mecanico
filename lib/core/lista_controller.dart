import 'package:flutter/foundation.dart';

/// Controlador de la carga de un listado.
///
/// Guarda los datos en memoria para poder refrescarlos sin volver a montar la
/// lista entera:
///
/// - La primera carga muestra el estado de "cargando" a pantalla completa.
/// - Las recargas posteriores mantienen la lista montada (no hay parpadeo ni
///   se pierde la posición del scroll) y solo muestran una barra de progreso
///   fina.
/// - Los errores de recarga se guardan en [error] para que la interfaz pueda
///   avisar y ofrecer un botón de reintento.
///
/// No es una librería de gestión de estado: es una clase propia basada en
/// [ChangeNotifier], que forma parte del SDK de Flutter.
class ListaController<T> extends ChangeNotifier {
  ListaController({required Future<List<T>> Function() cargar})
      : _cargar = cargar;

  /// Función que trae los datos desde la base de datos.
  final Future<List<T>> Function() _cargar;

  List<T> _datos = const [];
  bool _cargando = true;
  bool _refrescando = false;
  Object? _error;
  DateTime? _ultimaCarga;
  Future<void>? _cargaEnCurso;
  bool _descartado = false;

  /// Datos cargados actualmente.
  List<T> get datos => _datos;

  /// `true` mientras la primera carga está en curso.
  bool get cargando => _cargando;

  /// `true` mientras una recarga está en curso con datos ya en pantalla.
  bool get refrescando => _refrescando;

  /// Último error de carga, o `null` si la última carga fue correcta.
  Object? get error => _error;

  /// Momento de la última carga correcta.
  DateTime? get ultimaCarga => _ultimaCarga;

  /// `true` si hay al menos un registro que mostrar.
  bool get hayDatos => _datos.isNotEmpty;

  /// Vuelve a pedir los datos al servidor.
  ///
  /// Si ya hay una carga en curso se devuelve la misma: así se evita lanzar
  /// varias peticiones seguidas (por ejemplo, al pulsar el botón de refresco
  /// varias veces o al cambiar de pestaña mientras carga).
  Future<void> recargar() {
    final enCurso = _cargaEnCurso;
    if (enCurso != null) return enCurso;

    final carga = _cargarDatos();
    _cargaEnCurso = carga;
    return carga;
  }

  Future<void> _cargarDatos() async {
    _refrescando = true;
    _error = null;
    _notificar();

    try {
      final resultado = await _cargar();
      _datos = List<T>.unmodifiable(resultado);
      _ultimaCarga = DateTime.now();
      _error = null;
    } catch (e) {
      _error = e;
    } finally {
      _cargando = false;
      _refrescando = false;
      _cargaEnCurso = null;
      _notificar();
    }
  }

  void _notificar() {
    if (_descartado) return;
    notifyListeners();
  }

  @override
  void dispose() {
    _descartado = true;
    super.dispose();
  }
}
