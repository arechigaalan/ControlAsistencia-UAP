/// Reglas institucionales de configuración de grupos.
/// Los valores son etiquetas canónicas de la asignación docente, no datos del QR.
class GrupoAcademicoCatalogo {
  GrupoAcademicoCatalogo._();

  static const planteles = <String>[
    'I Centro', 'I Campus', 'II', 'II Extensión', 'III', 'IV', 'V',
    'VI', 'VII', 'VIII', 'IX', 'X', 'XI Tacoaleche',
    'XI Vetagrande', 'XII', 'XIII',
  ];
  static const escolarizado = 'Escolarizado';
  static const semiescolarizado = 'Semiescolarizado';
  static const semestres = <String>['1', '2', '3', '4', '5', '6'];
  static const _conVespertino = {'I Centro', 'II', 'III', 'IV'};
  static const _conSemiescolarizado = {'II', 'III', 'IV', 'V', 'VI', 'VII', 'X'};

  static List<String> modalidades(String? plantel) {
    if (!planteles.contains(plantel)) return [];
    return [escolarizado, if (_conSemiescolarizado.contains(plantel)) semiescolarizado];
  }

  static List<String> turnos(String? plantel, String? modalidad) {
    if (!modalidades(plantel).contains(modalidad)) return [];
    // Semiescolarizado nunca es vespertino, incluso en II, III y IV.
    // SINMES también puede identificarlo como matutino.
    if (modalidad == semiescolarizado) return ['Matutino', 'Sabatino'];
    return [
      'Matutino',
      if (_conVespertino.contains(plantel)) 'Vespertino',
      if (_conSemiescolarizado.contains(plantel)) 'Sabatino',
    ];
  }

  /// Regla prevista para enero-junio de 2027, no para reinterpretar el historial.
  /// Revisar el límite de transición institucional al cambiar de ciclo.
  static String? plan(String? modalidad, String? semestre) {
    if (!semestres.contains(semestre)) return null;
    if (modalidad == semiescolarizado) return '04';
    if (modalidad != escolarizado) return null;
    return int.parse(semestre!) <= 4 ? '05' : '04';
  }
}
