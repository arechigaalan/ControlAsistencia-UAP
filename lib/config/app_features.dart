class AppFeatures {
  const AppFeatures._();

  /// Por defecto la aplicación se compila en modo de entrega.
  ///
  /// Versión completa:
  /// flutter run --dart-define=MODO_ENTREGA=false
  /// flutter build apk --release --dart-define=MODO_ENTREGA=false
  static const bool modoEntrega = bool.fromEnvironment(
    'MODO_ENTREGA',
    defaultValue: true,
  );

  static const bool mostrarBienvenidaAnimada = !modoEntrega;
  static const bool mostrarNombreDocenteEnInicio = !modoEntrega;
  static const bool permitirCerrarSesion = !modoEntrega;
  static const bool mostrarReportesPdf = !modoEntrega;
  static const bool mostrarSincronizacion = !modoEntrega;

  // Funciones recientes de toma de asistencia.
  static const bool permitirCambiarMateria = !modoEntrega;
  static const bool permitirAsistenciaMasiva = !modoEntrega;
}
