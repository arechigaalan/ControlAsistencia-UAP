import 'alumno.dart';

class PadronAlumno {
  final int? id;
  final int docenteId;
  final int grupoDocenteId;
  final String curp;
  final bool activo;
  final String fechaAlta;
  final String? fechaBaja;
  final Alumno? alumno;

  const PadronAlumno({
    this.id,
    required this.docenteId,
    required this.grupoDocenteId,
    required this.curp,
    this.activo = true,
    required this.fechaAlta,
    this.fechaBaja,
    this.alumno,
  });

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'docente_id': docenteId,
        'grupo_docente_id': grupoDocenteId,
        'curp': curp.trim().toUpperCase(),
        'activo': activo ? 1 : 0,
        'fecha_alta': fechaAlta,
        'fecha_baja': fechaBaja,
      };

  factory PadronAlumno.fromMap(Map<String, dynamic> map) {
    final tieneAlumno = map.containsKey('nombre') ||
        map.containsKey('identificador') ||
        map.containsKey('matricula');

    return PadronAlumno(
      id: map['id'] is int
          ? map['id'] as int
          : int.tryParse((map['id'] ?? '').toString()),
      docenteId: map['docente_id'] is int
          ? map['docente_id'] as int
          : int.tryParse((map['docente_id'] ?? '0').toString()) ?? 0,
      grupoDocenteId: map['grupo_docente_id'] is int
          ? map['grupo_docente_id'] as int
          : int.tryParse((map['grupo_docente_id'] ?? '0').toString()) ?? 0,
      curp: (map['curp'] ?? '').toString(),
      activo: (map['activo'] ?? 1) == 1,
      fechaAlta: (map['fecha_alta'] ?? '').toString(),
      fechaBaja: map['fecha_baja']?.toString(),
      alumno: tieneAlumno ? Alumno.fromMap(map) : null,
    );
  }
}
