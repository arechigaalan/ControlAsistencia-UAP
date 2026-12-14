import 'package:flutter_test/flutter_test.dart';
import 'package:asistencia_qr/services/qr_identidad.dart';

void main() {
  const curp = 'TEST060101HZSNNA01';
  test('Admite matrícula y datos escolares diferentes', () {
    final alumno = parsearQrIdentidad('Otro plantel|12345678|ALUMNO PRUEBA|6|C|2|E|$curp');
    expect(alumno?.identificador, '12345678');
    expect(alumno?.nombre, 'ALUMNO PRUEBA');
    expect(alumno?.curp, curp);
  });
  test('Admite aspirante sin información académica', () {
    final alumno = parsearQrIdentidad('|123456|ALUMNO PRUEBA|||||$curp');
    expect(alumno?.identificador, '123456');
  });
  test('Ignora el turno y modalidad desactualizados', () {
    expect(parsearQrIdentidad('X|12345678|ALUMNO PRUEBA|1|A|99|DESCONOCIDA|$curp'), isNotNull);
  });
  test('Rechaza identidad incompleta o formato no reconocido', () {
    expect(parsearQrIdentidad('X|1234567|ALUMNO PRUEBA|1|A|1|E|$curp'), isNull);
    expect(parsearQrIdentidad('X|12345678||1|A|1|E|$curp'), isNull);
    expect(parsearQrIdentidad('X|12345678|ALUMNO PRUEBA|1|A|1|E|ABC'), isNull);
    expect(parsearQrIdentidad('ALUMNO PRUEBA|12345678|$curp'), isNull);
  });
}
