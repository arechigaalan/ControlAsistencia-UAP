class Alumno {
  final String curp;
  final String nombre;

  /// Campo único que contiene matrícula (8 caracteres) o número de aspirante
  /// (6 caracteres). La CURP es la clave de identidad del alumno.
  final String identificador;

  const Alumno({
    required this.curp,
    required this.nombre,
    required this.identificador,
  });

  bool get esAspirante => identificador.trim().length == 6;
  bool get esMatricula => identificador.trim().length == 8;
  bool get identificadorValido => esAspirante || esMatricula;

  Map<String, dynamic> toMap() => {
        'curp': curp.trim().toUpperCase(),
        'nombre': nombre.trim(),
        'identificador': identificador.trim(),
      };

  factory Alumno.fromMap(Map<String, dynamic> map) {
    final identificador = (map['identificador'] ??
            map['matricula'] ??
            '')
        .toString();

    return Alumno(
      curp: (map['curp'] ?? '').toString(),
      nombre: (map['nombre'] ?? '').toString(),
      identificador: identificador,
    );
  }
}
