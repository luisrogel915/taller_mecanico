import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Aviso que se muestra en el login cuando la sesión dejó de ser válida.
const String mensajeSesionExpirada =
    'Tu sesión ha expirado. Vuelve a iniciar sesión para continuar.';

/// Mensaje para un rechazo de permisos teniendo la sesión activa.
///
/// Se usa con el código `42501` (PostgreSQL) y con el `403` de Storage cuando
/// la política RLS niega la operación. En este caso NO se cierra la sesión:
/// el usuario está dentro y el problema es la política, no el token.
const String mensajeSinPermiso =
    'No tienes permiso para realizar esta acción. Revisa las políticas de '
    'seguridad de la base de datos.';

/// Canal global para avisar de que hay que volver al login.
///
/// Los servicios de datos lo emiten cuando Supabase responde con un error de
/// sesión; [SesionGate] lo escucha para cerrar la sesión y mostrar el login
/// con el aviso de sesión expirada.
///
/// Es un [ChangeNotifier] y no un `ValueNotifier<int>` porque cada aviso debe
/// llegar a los oyentes aunque el anterior siga sin resolverse: no hay ningún
/// estado que comparar, solo el hecho de que hubo un aviso.
class AvisoSesion extends ChangeNotifier {
  AvisoSesion._();

  /// Instancia única que comparten los servicios y [SesionGate].
  static final AvisoSesion instancia = AvisoSesion._();

  /// Avisa a quien esté escuchando de que la sesión ya no sirve.
  void notificar() => notifyListeners();
}

/// Códigos de PostgREST que indican que el JWT no es válido o expiró.
///
/// PostgREST responde `PGRST301` ("JWT expired" o firma inválida) con HTTP 401;
/// el `401` se contempla por si el cuerpo del error trae el código HTTP.
const Set<String> _codigosDePostgrestSinSesion = {'401', 'PGRST301'};

/// Códigos de Supabase Auth que indican que el token ya no se puede refrescar.
///
/// GoTrue los devuelve al intentar renovar una sesión cuyo refresh token fue
/// rechazado (caducado, revocado o ya usado).
const Set<String> _codigosDeAuthSinSesion = {
  'session_expired',
  'session_missing',
  'session_not_found',
  'refresh_token_not_found',
  'refresh_token_already_used',
};

/// Código de PostgreSQL para "permiso denegado" (lo devuelve una política RLS).
const String _codigoSinPermiso = '42501';

/// Indica si [error] significa que la sesión ya no es válida y hay que volver
/// al login.
///
/// Reglas:
///
///  * `401`, `PGRST301` y un token que no se puede refrescar → siempre cierran
///    la sesión: el JWT ya no sirve, haya o no una sesión local.
///  * `42501` **sin** sesión → la petición viajó como `anon` y RLS la rechazó;
///    hay que volver al login, porque no hay usuario dentro.
///  * `42501` **con** sesión → el usuario está dentro pero la política de la
///    tabla no lo permite. NO se cierra la sesión: si se cerrara, el usuario
///    volvería a entrar y el error se repetiría, creando un bucle de login.
///    En este caso la app muestra [mensajeSinPermiso].
///
/// Un fallo de red o un error normal de la base de datos (clave duplicada,
/// columna inexistente, etc.) no es un error de sesión.
bool esErrorDeSesion(Object error, {required bool haySesion}) {
  if (error is PostgrestException) {
    final codigo = error.code;
    if (codigo == null) return false;
    if (_codigosDePostgrestSinSesion.contains(codigo)) return true;
    if (codigo == _codigoSinPermiso) return !haySesion;
    return false;
  }

  if (error is StorageException) {
    // Storage responde 401 cuando el JWT no sirve y 403 cuando la política del
    // bucket rechaza la operación. Con sesión, el 403 es un problema de
    // permisos (no se cierra la sesión); sin sesión, es que la petición fue
    // anónima y hay que volver al login.
    if (error.statusCode == '401') return true;
    return error.statusCode == '403' && !haySesion;
  }

  if (error is AuthException) {
    // Un AuthRetryableFetchException (sin código) es un fallo de red: no se
    // cierra la sesión por eso.
    return _codigosDeAuthSinSesion.contains(error.code);
  }

  return false;
}

/// Avisa a la app si [error] indica que la sesión dejó de ser válida.
///
/// Devuelve `true` cuando el error es de sesión. Es el punto único que usan
/// los servicios de datos, para no repetir la comprobación ni el aviso.
bool avisarSiLaSesionNoSirve(Object error, {required bool haySesion}) {
  if (!esErrorDeSesion(error, haySesion: haySesion)) return false;
  AvisoSesion.instancia.notificar();
  return true;
}
