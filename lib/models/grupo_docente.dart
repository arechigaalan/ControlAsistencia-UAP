class GrupoDocente {
  final int? id;
  final int docenteId;
  final String plantel;
  final String modalidad;
  final String turno;
  final String semestre;
  final String grupo;
  final String materiaClave;
  final String materiaNombre;
  final String plan;
  final bool activo;
  final String fechaCreacion;

  const GrupoDocente({
    this.id,
    required this.docenteId,
    required this.plantel,
    required this.modalidad,
    required this.turno,
    required this.semestre,
    required this.grupo,
    required this.materiaClave,
    required this.materiaNombre,
    required this.plan,
    this.activo = true,
    this.fechaCreacion = '',
  });

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'docente_id': docenteId,
        'plantel': plantel,
        'modalidad': modalidad,
        'turno': turno,
        'semestre': semestre,
        'grupo': grupo,
        'materia_clave': materiaClave,
        'materia_nombre': materiaNombre,
        'plan': plan,
        'activo': activo ? 1 : 0,
        'fecha_creacion': fechaCreacion,
      };

  factory GrupoDocente.fromMap(Map<String, dynamic> map) {
    return GrupoDocente(
      id: map['id'] is int
          ? map['id'] as int
          : int.tryParse((map['id'] ?? '').toString()),
      docenteId: map['docente_id'] is int
          ? map['docente_id'] as int
          : int.tryParse((map['docente_id'] ?? '0').toString()) ?? 0,
      plantel: (map['plantel'] ?? '').toString(),
      modalidad: (map['modalidad'] ?? '').toString(),
      turno: (map['turno'] ?? '').toString(),
      semestre: (map['semestre'] ?? '').toString(),
      grupo: (map['grupo'] ?? '').toString(),
      materiaClave: (map['materia_clave'] ?? '').toString(),
      materiaNombre: (map['materia_nombre'] ?? '').toString(),
      plan: (map['plan'] ?? '').toString(),
      activo: (map['activo'] ?? 1) == 1,
      fechaCreacion: (map['fecha_creacion'] ?? '').toString(),
    );
  }
}
