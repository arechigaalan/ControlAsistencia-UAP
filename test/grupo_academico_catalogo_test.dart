import 'package:flutter_test/flutter_test.dart';
import 'package:asistencia_qr/services/grupo_academico_catalogo.dart';

void main() {
  test('Catálogo institucional: 16 sedes, sin plantel XI genérico', () {
    expect(GrupoAcademicoCatalogo.planteles.length, 16);
    expect(GrupoAcademicoCatalogo.planteles.toSet().length, 16);
    expect(GrupoAcademicoCatalogo.planteles, isNot(contains('XI')));
  });
  test('I Centro e I Campus tienen distintos turnos', () {
    expect(GrupoAcademicoCatalogo.modalidades('I Centro'), ['Escolarizado']);
    expect(GrupoAcademicoCatalogo.turnos('I Centro', 'Escolarizado'), ['Matutino', 'Vespertino']);
    expect(GrupoAcademicoCatalogo.turnos('I Campus', 'Escolarizado'), ['Matutino']);
  });
  test('Semiescolarizado: solo matutino y sabatino en las siete sedes', () {
    const sedes = ['II', 'III', 'IV', 'V', 'VI', 'VII', 'X'];
    for (final plantel in GrupoAcademicoCatalogo.planteles) {
      final modalidades = GrupoAcademicoCatalogo.modalidades(plantel);
      if (sedes.contains(plantel)) {
        expect(modalidades, ['Escolarizado', 'Semiescolarizado']);
        expect(GrupoAcademicoCatalogo.turnos(plantel, 'Semiescolarizado'),
            ['Matutino', 'Sabatino'], reason: plantel);
      } else {
        expect(modalidades, ['Escolarizado']);
        expect(GrupoAcademicoCatalogo.turnos(plantel, 'Semiescolarizado'), isEmpty);
      }
    }
    expect(GrupoAcademicoCatalogo.turnos('II', 'Escolarizado'), contains('Vespertino'));
  });
  test('Plan previsto para enero-junio 2027', () {
    for (final semestre in ['1', '2', '3', '4']) {
      expect(GrupoAcademicoCatalogo.plan('Escolarizado', semestre), '05');
    }
    for (final semestre in ['5', '6']) {
      expect(GrupoAcademicoCatalogo.plan('Escolarizado', semestre), '04');
    }
    for (final semestre in GrupoAcademicoCatalogo.semestres) {
      expect(GrupoAcademicoCatalogo.plan('Semiescolarizado', semestre), '04');
    }
    expect(GrupoAcademicoCatalogo.plan(null, '2'), isNull);
    expect(GrupoAcademicoCatalogo.plan('Escolarizado', '7'), isNull);
  });
}
