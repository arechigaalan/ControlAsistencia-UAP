import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:asistencia_qr/widgets/dialogo_eliminacion.dart';

void main() {
  Future<void> abrir(WidgetTester tester, {required bool escribir,
      required void Function(bool?) resultado}) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(onPressed: () async {
        resultado(await mostrarDialogoEliminacion(context,
          titulo: escribir ? 'Eliminar grupo' : 'Eliminar alumno',
          principal: '5° A', aviso: 'Se eliminarán sus registros.',
          escribirEliminar: escribir));
      }, child: const Text('Abrir')),
    ))));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
  }

  testWidgets('El borrado de grupos exige ELIMINAR', (tester) async {
    bool? resultado;
    await abrir(tester, escribir: true, resultado: (v) => resultado = v);
    final boton = find.widgetWithText(FilledButton, 'Eliminar');
    expect(tester.widget<FilledButton>(boton).onPressed, isNull);
    await tester.enterText(find.byType(TextField), 'BORRAR');
    await tester.pump();
    expect(tester.widget<FilledButton>(boton).onPressed, isNull);
    await tester.enterText(find.byType(TextField), 'eliminar');
    await tester.pump();
    expect(tester.widget<FilledButton>(boton).onPressed, isNotNull);
    await tester.tap(boton);
    await tester.pumpAndSettle();
    expect(resultado, isTrue);
  });

  testWidgets('Eliminar alumno solo requiere confirmación', (tester) async {
    bool? resultado;
    await abrir(tester, escribir: false, resultado: (v) => resultado = v);
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.widgetWithText(FilledButton, 'Eliminar'));
    await tester.pumpAndSettle();
    expect(resultado, isTrue);
  });

  testWidgets('Cancelar nunca confirma la eliminación', (tester) async {
    bool? resultado;
    await abrir(tester, escribir: true, resultado: (v) => resultado = v);
    await tester.tap(find.widgetWithText(FilledButton, 'Cancelar'));
    await tester.pumpAndSettle();
    expect(resultado, isFalse);
  });
  testWidgets('Confirmación normal azul y dorado sin advertencia destructiva', (tester) async {
    bool? resultado;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(onPressed: () async {
        resultado = await mostrarDialogoConfirmacion(context,
          titulo: 'Justificar falta', principal: 'Alumno de prueba',
          detalle: '16/12/2026', accion: 'Justificar');
      }, child: const Text('Abrir')),
    ))));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    final cancelar = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Cancelar'));
    final aceptar = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Justificar'));
    expect(cancelar.style!.backgroundColor!.resolve({}), const Color(0xFF01152E));
    expect(aceptar.style!.backgroundColor!.resolve({}), const Color(0xFFE3C076));
    expect(aceptar.style!.foregroundColor!.resolve({}), const Color(0xFF01152E));
    expect(find.text('Esta acción es irreversible.'), findsNothing);
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.widgetWithText(FilledButton, 'Justificar'));
    await tester.pumpAndSettle();
    expect(resultado, isTrue);
  });

  testWidgets('Borrar registros permite omitir texto secundario', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(onPressed: () async {
        await mostrarDialogoEliminacion(context, titulo: 'Borrar registros',
          principal: 'Todos tus datos académicos');
      }, child: const Text('Abrir')),
    ))));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expect(find.text('Tu cuenta permanecerá abierta.'), findsNothing);
    expect(find.text('Esta acción es irreversible.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'ELIMINAR');
    await tester.pump();
    final eliminar = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Eliminar'));
    expect(eliminar.style!.backgroundColor!.resolve({}), const Color(0xFFB42318));
    expect(eliminar.style!.foregroundColor!.resolve({}), Colors.white);
    await tester.tap(find.widgetWithText(FilledButton, 'Cancelar'));
    await tester.pumpAndSettle();
  });
}
