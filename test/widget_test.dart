import 'package:asistencia_qr/screens/login_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Inicio de sesion: protege la contrasena y valida campos vacios', (
    tester,
  ) async {
    var autenticado = false;
    await tester.pumpWidget(MaterialApp(
      home: LoginPage(onLoginCorrecto: () => autenticado = true),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Iniciar sesión'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2));
    final campos = tester.widgetList<TextField>(find.byType(TextField)).toList();
    expect(campos.first.obscureText, isFalse);
    expect(campos.last.obscureText, isTrue);

    final ingresar = find.text('Ingresar');
    await tester.ensureVisible(ingresar);
    await tester.pumpAndSettle();
    await tester.tap(ingresar);
    await tester.pumpAndSettle();

    expect(find.text('Ingresa usuario y contraseña.'), findsOneWidget);
    expect(autenticado, isFalse);
  });
}
