import 'package:shared_preferences/shared_preferences.dart';

import '../models/taller_config.dart';

/// Guarda y recupera los datos del taller que se imprimen en los recibos.
///
/// Se separa del [ReciboService] porque el PDF no debe saber nada de cómo se
/// guardan los datos: solo los recibe.
abstract class TallerService {
  /// Devuelve los datos guardados, o [TallerConfig.vacio] si no hay ninguno.
  Future<TallerConfig> cargar();

  /// Guarda los datos del taller para el próximo recibo.
  Future<void> guardar(TallerConfig config);
}

/// Implementación real con `shared_preferences`.
///
/// La instancia de preferencias se resuelve de forma diferida: así el
/// servicio se puede construir en cualquier sitio (incluidas las pruebas)
/// sin exigir que el plugin esté inicializado.
class SharedPreferencesTallerService implements TallerService {
  SharedPreferencesTallerService({SharedPreferences? prefs}) : _prefs = prefs;

  /// Preferencias ya resueltas, si se inyectaron.
  final SharedPreferences? _prefs;

  static const String _claveNombre = 'taller_nombre';
  static const String _claveNit = 'taller_nit';
  static const String _claveDireccion = 'taller_direccion';
  static const String _claveTelefono = 'taller_telefono';
  static const String _claveCorreo = 'taller_correo';
  static const String _claveGarantiaCondicionesDefault =
      'taller_garantia_condiciones_default';

  Future<SharedPreferences> get _preferencias async =>
      _prefs ?? await SharedPreferences.getInstance();

  @override
  Future<TallerConfig> cargar() async {
    try {
      final prefs = await _preferencias;
      return TallerConfig(
        nombre: prefs.getString(_claveNombre) ?? '',
        nit: prefs.getString(_claveNit) ?? '',
        direccion: prefs.getString(_claveDireccion) ?? '',
        telefono: prefs.getString(_claveTelefono) ?? '',
        correo: prefs.getString(_claveCorreo) ?? '',
        garantiaCondicionesDefault:
            prefs.getString(_claveGarantiaCondicionesDefault) ?? '',
      );
    } catch (_) {
      // Si las preferencias no están disponibles, el recibo se genera igual
      // con los datos que el usuario escriba en el diálogo.
      return const TallerConfig.vacio();
    }
  }

  @override
  Future<void> guardar(TallerConfig config) async {
    final prefs = await _preferencias;
    await prefs.setString(_claveNombre, config.nombre.trim());
    await prefs.setString(_claveNit, config.nit.trim());
    await prefs.setString(_claveDireccion, config.direccion.trim());
    await prefs.setString(_claveTelefono, config.telefono.trim());
    await prefs.setString(_claveCorreo, config.correo.trim());
  }
}

/// Implementación en memoria: se pierde al reiniciar la app.
///
/// Sirve para las pruebas y como respaldo cuando las preferencias del
/// dispositivo no están disponibles.
class TallerServiceEnMemoria implements TallerService {
  TallerServiceEnMemoria([this._config = const TallerConfig.vacio()]);

  TallerConfig _config;

  /// Datos guardados actualmente.
  TallerConfig get config => _config;

  /// Número de veces que se han guardado datos.
  int vecesGuardadas = 0;

  @override
  Future<TallerConfig> cargar() async => _config;

  @override
  Future<void> guardar(TallerConfig config) async {
    _config = config;
    vecesGuardadas++;
  }
}
