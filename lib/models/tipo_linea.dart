import 'package:flutter/material.dart';

/// Tipo de una línea de orden / ítem de catálogo.
enum TipoLinea {
  servicio,
  repuesto;

  /// Convierte el valor guardado en PostgreSQL.
  ///
  /// Las líneas viejas (null/desconocido) se interpretan como [servicio].
  static TipoLinea fromPostgres(String? valor) {
    switch ((valor ?? '').trim().toLowerCase()) {
      case 'repuesto':
        return TipoLinea.repuesto;
      case 'servicio':
      default:
        return TipoLinea.servicio;
    }
  }

  /// Valor que se guarda en PostgreSQL.
  String get valorDb => switch (this) {
        TipoLinea.servicio => 'servicio',
        TipoLinea.repuesto => 'repuesto',
      };

  String get etiqueta => switch (this) {
        TipoLinea.servicio => 'Servicio',
        TipoLinea.repuesto => 'Repuesto',
      };

  IconData get icono => switch (this) {
        TipoLinea.servicio => Icons.home_repair_service_outlined,
        TipoLinea.repuesto => Icons.settings_suggest_outlined,
      };
}
