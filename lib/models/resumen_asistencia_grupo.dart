import 'registro_asistencia.dart';

/// Una sola fuente de cálculo para las pantallas y los reportes.
/// Las faltas son derivadas; no se escriben registros de falta en SQLite.
String normalizarCurp(String curp) => curp.trim().toUpperCase();

bool esRegistroValido(RegistroAsistencia r) =>
    r.sessionId.trim().isNotEmpty &&
    normalizarCurp(r.curp).isNotEmpty &&
    (r.tipoRegistro.trim().toLowerCase() == 'asistencia' ||
        r.tipoRegistro.trim().toLowerCase() == 'justificada');

class AlumnoResumenAsistencia {
  final String curp;
  final String nombre;
  final String matricula;
  final int asistencias;
  final int justificadas;
  final int faltas;

  const AlumnoResumenAsistencia({required this.curp, required this.nombre,
    required this.matricula, required this.asistencias,
    required this.justificadas, required this.faltas});

  int get totalSesiones => asistencias + justificadas + faltas;
  double get porcentaje => totalSesiones == 0 ? 0.0 :
      (asistencias + justificadas) * 100 / totalSesiones;
}

class SesionResumenAsistencia {
  final RegistroAsistencia referencia;
  final Map<String, RegistroAsistencia> registrosPorCurp;

  SesionResumenAsistencia(this.referencia, Map<String, RegistroAsistencia> registros)
      : registrosPorCurp = Map.unmodifiable(registros);

  String get sessionId => referencia.sessionId;
  String estado(String curp) {
    final r = registrosPorCurp[normalizarCurp(curp)];
    if (r == null) return 'Falta';
    return r.tipoRegistro.trim().toLowerCase() == 'asistencia'
        ? 'Asistencia' : 'Justificada';
  }
}

class ResumenAsistenciaGrupo {
  final int parcial;
  final List<int> parcialesDisponibles;
  final List<AlumnoResumenAsistencia> alumnos;
  final List<SesionResumenAsistencia> sesiones;

  ResumenAsistenciaGrupo._(this.parcial, List<int> parciales,
      List<AlumnoResumenAsistencia> alumnos, List<SesionResumenAsistencia> sesiones)
      : parcialesDisponibles = List.unmodifiable(parciales),
        alumnos = List.unmodifiable(alumnos), sesiones = List.unmodifiable(sesiones);

  int get totalSesiones => sesiones.length;
  int get totalAsistencias => alumnos.fold<int>(0, (n, a) => n + a.asistencias);
  int get totalJustificadas => alumnos.fold<int>(0, (n, a) => n + a.justificadas);
  int get totalFaltas => alumnos.fold<int>(0, (n, a) => n + a.faltas);
  double get promedio => alumnos.isEmpty || sesiones.isEmpty ? 0.0 :
      (totalAsistencias + totalJustificadas) * 100 / (alumnos.length * sesiones.length);

  /// Los registros deben venir filtrados por docente y asignación, de todos
  /// los parciales. El padrón completo aplica también a las sesiones anteriores.
  factory ResumenAsistenciaGrupo.calcular({required List<RegistroAsistencia> registros,
    required List<Map<String, dynamic>> padron, int? parcial}) {
    final validos = registros.where((r) => esRegistroValido(r) &&
        r.parcial >= 1 && r.parcial <= 5).toList()
      ..sort((a, b) {
        final c = a.fechaHoraEscaneo.compareTo(b.fechaHoraEscaneo);
        return c == 0 ? a.idRegistro.compareTo(b.idRegistro) : c;
      });
    final parciales = validos.map((r) => r.parcial).toSet().toList()..sort();
    final elegido = parcial ?? (parciales.isEmpty ? 1 : parciales.first);
    // Conserva la selección cuando se elimina el último registro del parcial.
    if (parciales.isEmpty) { parciales.addAll([1, 2, 3, 4, 5]); }
    if (!parciales.contains(elegido)) { parciales.add(elegido); parciales.sort(); }

    final identidad = <String, Map<String, dynamic>>{};
    for (final a in padron) {
      final curp = normalizarCurp((a['curp'] ?? '').toString());
      if (curp.isNotEmpty) identidad[curp] = a;
    }
    // Respaldo para historiales anteriores sin padrón. Nunca mezcla asignaciones.
    for (final r in validos) {
      identidad.putIfAbsent(normalizarCurp(r.curp), () => {
        'nombre': r.nombre, 'matricula': r.matricula,
      });
    }
    final referencias = <String, RegistroAsistencia>{};
    final porSesion = <String, Map<String, RegistroAsistencia>>{};
    for (final r in validos.where((r) => r.parcial == elegido)) {
      referencias.putIfAbsent(r.sessionId, () => r);
      final mapa = porSesion.putIfAbsent(r.sessionId, () => {});
      final curp = normalizarCurp(r.curp);
      final previo = mapa[curp];
      // Una sola marca por alumno/sesión. Si existen ambas, prevalece presencia.
      if (previo == null || (previo.tipoRegistro.trim().toLowerCase() == 'justificada' &&
          r.tipoRegistro.trim().toLowerCase() == 'asistencia')) {
        mapa[curp] = r;
      }
    }
    final sesiones = porSesion.entries.map((e) =>
        SesionResumenAsistencia(referencias[e.key]!, e.value)).toList()
      ..sort((a, b) {
        final c = a.referencia.fechaClase.compareTo(b.referencia.fechaClase);
        if (c != 0) return c;
        final h = a.referencia.fechaHoraEscaneo.compareTo(b.referencia.fechaHoraEscaneo);
        return h == 0 ? a.sessionId.compareTo(b.sessionId) : h;
      });
    final alumnos = identidad.entries.map((e) {
      var asistencias = 0;
      var justificadas = 0;
      for (final s in sesiones) {
        final estado = s.estado(e.key);
        if (estado == 'Asistencia') asistencias++;
        if (estado == 'Justificada') justificadas++;
      }
      return AlumnoResumenAsistencia(curp: e.key,
        nombre: (e.value['nombre'] ?? '').toString(),
        matricula: (e.value['matricula'] ?? '').toString(),
        asistencias: asistencias, justificadas: justificadas,
        faltas: sesiones.length - asistencias - justificadas);
    }).toList()..sort((a, b) {
      final c = a.nombre.toUpperCase().compareTo(b.nombre.toUpperCase());
      return c == 0 ? a.curp.compareTo(b.curp) : c;
    });
    return ResumenAsistenciaGrupo._(elegido, parciales, alumnos, sesiones);
  }
}
