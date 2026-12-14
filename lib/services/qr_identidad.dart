import '../models/alumno.dart';

/// Lee el formato institucional vigente de ocho campos separados por '|'.
/// Los cinco campos académicos del QR no forman parte de la validación.
Alumno? parsearQrIdentidad(String codigo) {
  final partes = codigo.split('|').map((e) => e.trim()).toList();
  if (partes.length != 8) return null;

  final alumno = Alumno(
    identificador: partes[1],
    nombre: partes[2],
    curp: partes[7].toUpperCase(),
  );
  if (alumno.nombre.isEmpty || !alumno.identificadorValido ||
      !RegExp(r'^[A-Z0-9]{18}$').hasMatch(alumno.curp)) {
    return null;
  }
  return alumno;
}
