class SessionData {
  final String sessionId;
  final String fechaCreacion;
  final bool activa;
  final String tipoRegistro;
  final String fechaClase;
  final int parcial;
  final String materiaClave;
  final String materiaNombre;
  final int docenteId;
  final int grupoDocenteId;

  SessionData({
    required this.sessionId,
    required this.fechaCreacion,
    required this.activa,
    required this.tipoRegistro,
    required this.fechaClase,
    required this.parcial,
    required this.materiaClave,
    required this.materiaNombre,
    this.docenteId = 0,
    this.grupoDocenteId = 0,
  });

  Map<String, dynamic> toMap() => {
        'session_id': sessionId,
        'fecha_creacion': fechaCreacion,
        'activa': activa ? 1 : 0,
        'tipo_registro': tipoRegistro,
        'fecha_clase': fechaClase,
        'parcial': parcial,
        'materia_clave': materiaClave,
        'materia_nombre': materiaNombre,
        'docente_id': docenteId,
        'grupo_docente_id': grupoDocenteId,
      };

  factory SessionData.fromMap(Map<String, dynamic> map) {
    return SessionData(
      sessionId: (map['session_id'] ?? '').toString(),
      fechaCreacion: (map['fecha_creacion'] ?? '').toString(),
      activa: (map['activa'] ?? 0) == 1,
      tipoRegistro: (map['tipo_registro'] ?? '').toString(),
      fechaClase: (map['fecha_clase'] ?? '').toString(),
      parcial: map['parcial'] is int
          ? map['parcial']
          : int.tryParse((map['parcial'] ?? '1').toString()) ?? 1,
      materiaClave: (map['materia_clave'] ?? '').toString(),
      materiaNombre: (map['materia_nombre'] ?? '').toString(),
      docenteId: map['docente_id'] is int
          ? map['docente_id'] as int
          : int.tryParse((map['docente_id'] ?? '0').toString()) ?? 0,
      grupoDocenteId: map['grupo_docente_id'] is int
          ? map['grupo_docente_id'] as int
          : int.tryParse((map['grupo_docente_id'] ?? '0').toString()) ?? 0,
    );
  }
}
