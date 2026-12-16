
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'auth_service.dart';

class ReporteGrupoAlumno {
  final String nombre;
  final int asistencias;
  final int justificadas;
  final int faltas;
  final double porcentaje;

  const ReporteGrupoAlumno({
    required this.nombre,
    required this.asistencias,
    required this.justificadas,
    required this.faltas,
    required this.porcentaje,
  });
}

class ReporteGrupoData {
  final String plantel;
  final String semestre;
  final String grupo;
  final String turno;
  final String modalidad;
  final String materiaNombre;
  final int parcial;
  final int totalSesiones;
  final double promedioAsistencia;
  final int totalFaltas;
  final List<ReporteGrupoAlumno> alumnos;

  const ReporteGrupoData({
    required this.plantel,
    required this.semestre,
    required this.grupo,
    required this.turno,
    required this.modalidad,
    required this.materiaNombre,
    required this.parcial,
    required this.totalSesiones,
    required this.promedioAsistencia,
    required this.totalFaltas,
    required this.alumnos,
  });
}

class ReportePdfService {
  static const PdfColor _azul = PdfColor(0.004, 0.082, 0.180);
  static const PdfColor _azulSecundario = PdfColor(0.090, 0.196, 0.361);
  static const PdfColor _dorado = PdfColor(0.890, 0.753, 0.463);
  static const PdfColor _grisTexto = PdfColor(0.357, 0.396, 0.451);
  static const PdfColor _grisBorde = PdfColor(0.890, 0.902, 0.918);
  static const PdfColor _grisClaro = PdfColor(0.969, 0.973, 0.980);
  static const PdfColor _verde = PdfColor(0.118, 0.557, 0.243);
  static const PdfColor _naranja = PdfColor(0.698, 0.416, 0.000);
  static const PdfColor _rojo = PdfColor(0.851, 0.188, 0.145);

  static Future<Uint8List> generarReporteGrupo(
    ReporteGrupoData datos,
  ) async {
    final nombreDocente =
        (await AuthService.obtenerNombreDocente())?.trim() ?? '';

    final logoData = await rootBundle.load('assets/icon/report_logo.jpg');
    final logo = pw.MemoryImage(
      logoData.buffer.asUint8List(
        logoData.offsetInBytes,
        logoData.lengthInBytes,
      ),
    );

    final fechaGeneracion = DateTime.now();
    final fechaTexto = DateFormat('dd/MM/yyyy HH:mm').format(fechaGeneracion);

    final documento = pw.Document(
      title:
          'Reporte de asistencia - ${datos.materiaNombre} - Parcial ${datos.parcial}',
      author: nombreDocente.isEmpty ? 'Control de Asistencia' : nombreDocente,
      creator: 'Control de Asistencia',
      subject: 'Reporte general de asistencia por grupo',
    );

    final pageTheme = pw.PageTheme(
      pageFormat: PdfPageFormat.a4.landscape,
      margin: const pw.EdgeInsets.fromLTRB(28, 26, 28, 30),
    );

    documento.addPage(
      pw.MultiPage(
        pageTheme: pageTheme,
        maxPages: 50,
        header: (context) {
          if (context.pageNumber == 1) {
            return pw.SizedBox();
          }

          return pw.Container(
            margin: const pw.EdgeInsets.only(bottom: 10),
            padding: const pw.EdgeInsets.only(bottom: 7),
            decoration: const pw.BoxDecoration(
              border: pw.Border(
                bottom: pw.BorderSide(
                  color: _grisBorde,
                  width: 0.8,
                ),
              ),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'Reporte de asistencia',
                  style: pw.TextStyle(
                    color: _azul,
                    fontSize: 9,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.Text(
                  '${datos.materiaNombre} · ${datos.semestre}° ${datos.grupo} · Parcial ${datos.parcial}',
                  style: const pw.TextStyle(
                    color: _grisTexto,
                    fontSize: 8,
                  ),
                ),
              ],
            ),
          );
        },
        footer: (context) => _footer(
          context: context,
          fechaTexto: fechaTexto,
        ),
        build: (context) => [
          _encabezadoPrincipal(
            logo: logo,
            datos: datos,
          ),
          pw.SizedBox(height: 12),
          _datosAcademicos(
            datos: datos,
            docente: nombreDocente,
            fechaTexto: fechaTexto,
          ),
          pw.SizedBox(height: 12),
          _resumen(datos),
          pw.SizedBox(height: 15),
          pw.Text(
            'Resumen por alumno',
            style: pw.TextStyle(
              color: _azul,
              fontSize: 13,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          pw.SizedBox(height: 7),
          _tablaAlumnos(datos),
          pw.SizedBox(height: 10),
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 7,
            ),
            decoration: pw.BoxDecoration(
              color: _grisClaro,
              borderRadius: pw.BorderRadius.circular(6),
            ),
            child: pw.Text(
              'Nota: el porcentaje considera asistencias y justificadas como válidas. '
              'Solo se cuentan sesiones con al menos un registro válido. '
              'El padrón completo se evalúa en todas las sesiones del parcial.',
              style: const pw.TextStyle(
                color: _grisTexto,
                fontSize: 8,
              ),
            ),
          ),
        ],
      ),
    );

    return documento.save();
  }

  static String nombreArchivoGrupo(ReporteGrupoData datos) {
    final materia = _limpiarNombreArchivo(datos.materiaNombre);
    final grupo = _limpiarNombreArchivo('${datos.semestre}${datos.grupo}');

    return 'Reporte_Asistencia_${materia}_${grupo}_Parcial_${datos.parcial}.pdf';
  }

  static pw.Widget _encabezadoPrincipal({
    required pw.MemoryImage logo,
    required ReporteGrupoData datos,
  }) {
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: pw.BoxDecoration(
        color: _azul,
        borderRadius: pw.BorderRadius.circular(10),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.Container(
            width: 62,
            height: 62,
            padding: const pw.EdgeInsets.all(3),
            decoration: pw.BoxDecoration(
              color: _azulSecundario,
              borderRadius: pw.BorderRadius.circular(8),
              border: pw.Border.all(
                color: _dorado,
                width: 0.8,
              ),
            ),
            child: pw.Image(
              logo,
              fit: pw.BoxFit.contain,
            ),
          ),
          pw.SizedBox(width: 15),
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              mainAxisSize: pw.MainAxisSize.min,
              children: [
                pw.Text(
                  'REPORTE DE ASISTENCIA',
                  style: pw.TextStyle(
                    color: PdfColors.white,
                    fontSize: 18,
                    fontWeight: pw.FontWeight.bold,
                    letterSpacing: 0.8,
                  ),
                ),
                pw.SizedBox(height: 5),
                pw.Text(
                  datos.materiaNombre,
                  style: pw.TextStyle(
                    color: _dorado,
                    fontSize: 13,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: 3),
                pw.Text(
                  'Resumen general del grupo',
                  style: const pw.TextStyle(
                    color: PdfColor(0.86, 0.89, 0.93),
                    fontSize: 9,
                  ),
                ),
              ],
            ),
          ),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(
              horizontal: 13,
              vertical: 9,
            ),
            decoration: pw.BoxDecoration(
              color: _dorado,
              borderRadius: pw.BorderRadius.circular(999),
            ),
            child: pw.Text(
              'PARCIAL ${datos.parcial}',
              style: pw.TextStyle(
                color: _azul,
                fontSize: 10,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _datosAcademicos({
    required ReporteGrupoData datos,
    required String docente,
    required String fechaTexto,
  }) {
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.all(11),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(
          color: _grisBorde,
          width: 0.8,
        ),
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                _dato('Docente', docente.isEmpty ? 'No disponible' : docente),
                pw.SizedBox(height: 6),
                _dato('Materia', datos.materiaNombre),
                pw.SizedBox(height: 6),
                _dato('Grupo', '${datos.semestre}° ${datos.grupo}'),
              ],
            ),
          ),
          pw.SizedBox(width: 22),
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                _dato('Plantel', datos.plantel),
                pw.SizedBox(height: 6),
                _dato('Turno / modalidad', '${datos.turno} · ${datos.modalidad}'),
                pw.SizedBox(height: 6),
                _dato('Generado', fechaTexto),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _dato(String etiqueta, String valor) {
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.SizedBox(
          width: 92,
          child: pw.Text(
            '$etiqueta:',
            style: pw.TextStyle(
              color: _azul,
              fontSize: 8.5,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ),
        pw.Expanded(
          child: pw.Text(
            valor,
            style: const pw.TextStyle(
              color: _grisTexto,
              fontSize: 8.5,
            ),
          ),
        ),
      ],
    );
  }

  static pw.Widget _resumen(ReporteGrupoData datos) {
    return pw.Row(
      children: [
        _tarjetaResumen(
          etiqueta: 'Alumnos',
          valor: '${datos.alumnos.length}',
        ),
        pw.SizedBox(width: 12),
        _tarjetaResumen(
          etiqueta: 'Sesiones',
          valor: '${datos.totalSesiones}',
        ),
        pw.SizedBox(width: 12),
        _tarjetaResumen(
          etiqueta: 'Asistencia promedio',
          valor: '${datos.promedioAsistencia.toStringAsFixed(0)}%',
        ),
      ],
    );
  }

  static pw.Widget _tarjetaResumen({
    required String etiqueta,
    required String valor,
  }) {
    return pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.symmetric(
          horizontal: 10,
          vertical: 10,
        ),
        decoration: pw.BoxDecoration(
          color: _grisClaro,
          borderRadius: pw.BorderRadius.circular(8),
          border: pw.Border.all(
            color: _grisBorde,
            width: 0.7,
          ),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            pw.Text(
              valor,
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(
                color: _azul,
                fontSize: 17,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.SizedBox(height: 3),
            pw.Text(
              etiqueta,
              textAlign: pw.TextAlign.center,
              style: const pw.TextStyle(
                color: _grisTexto,
                fontSize: 8,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static pw.Widget _tablaAlumnos(ReporteGrupoData datos) {
    final filas = <pw.TableRow>[
      pw.TableRow(
        repeat: true,
        decoration: const pw.BoxDecoration(
          color: _azul,
        ),
        children: [
          _celdaEncabezado('#'),
          _celdaEncabezado('Nombre completo', alineacion: pw.Alignment.centerLeft),
          _celdaEncabezado('Asistencias'),
          _celdaEncabezado('Justificadas'),
          _celdaEncabezado('Faltas'),
          _celdaEncabezado('% asistencia'),
        ],
      ),
    ];

    for (var i = 0; i < datos.alumnos.length; i++) {
      final alumno = datos.alumnos[i];
      final fondo = i.isEven ? PdfColors.white : _grisClaro;

      filas.add(
        pw.TableRow(
          decoration: pw.BoxDecoration(color: fondo),
          children: [
            _celda('${i + 1}', alineacion: pw.Alignment.center),
            _celda(alumno.nombre),
            _celda('${alumno.asistencias}', alineacion: pw.Alignment.center),
            _celda('${alumno.justificadas}', alineacion: pw.Alignment.center),
            _celda('${alumno.faltas}', alineacion: pw.Alignment.center),
            _celda(
              '${alumno.porcentaje.toStringAsFixed(0)}%',
              alineacion: pw.Alignment.center,
              color: _colorPorcentajePdf(alumno.porcentaje),
              negrita: true,
            ),
          ],
        ),
      );
    }

    filas.add(
      pw.TableRow(
        decoration: const pw.BoxDecoration(
          color: PdfColor(0.922, 0.937, 0.957),
        ),
        children: [
          _celda(''),
          _celda('TOTALES / PROMEDIO DEL GRUPO', negrita: true, color: _azul),
          _celda('${datos.alumnos.fold<int>(0, (n, a) => n + a.asistencias)}',
            alineacion: pw.Alignment.center, negrita: true, color: _azul),
          _celda('${datos.alumnos.fold<int>(0, (n, a) => n + a.justificadas)}',
            alineacion: pw.Alignment.center, negrita: true, color: _azul),
          _celda('${datos.totalFaltas}', alineacion: pw.Alignment.center,
            negrita: true, color: _azul),
          _celda(
            '${datos.promedioAsistencia.toStringAsFixed(0)}%',
            alineacion: pw.Alignment.center,
            negrita: true,
            color: _azul,
          ),
        ],
      ),
    );

    return pw.Table(
      columnWidths: const {
        0: pw.FixedColumnWidth(28),
        1: pw.FlexColumnWidth(4.2),
        2: pw.FlexColumnWidth(1.15),
        3: pw.FlexColumnWidth(1.15),
        4: pw.FlexColumnWidth(1.0),
        5: pw.FlexColumnWidth(1.2),
      },
      border: const pw.TableBorder(
        top: pw.BorderSide(color: _grisBorde, width: 0.7),
        bottom: pw.BorderSide(color: _grisBorde, width: 0.7),
        left: pw.BorderSide(color: _grisBorde, width: 0.7),
        right: pw.BorderSide(color: _grisBorde, width: 0.7),
        horizontalInside: pw.BorderSide(color: _grisBorde, width: 0.5),
        verticalInside: pw.BorderSide(color: _grisBorde, width: 0.5),
      ),
      defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
      children: filas,
    );
  }

  static pw.Widget _celdaEncabezado(
    String texto, {
    pw.Alignment alineacion = pw.Alignment.center,
  }) {
    return pw.Container(
      alignment: alineacion,
      padding: const pw.EdgeInsets.symmetric(
        horizontal: 7,
        vertical: 7,
      ),
      child: pw.Text(
        texto,
        textAlign: alineacion == pw.Alignment.centerLeft
            ? pw.TextAlign.left
            : pw.TextAlign.center,
        style: pw.TextStyle(
          color: PdfColors.white,
          fontSize: 7.5,
          fontWeight: pw.FontWeight.bold,
        ),
      ),
    );
  }

  static pw.Widget _celda(
    String texto, {
    pw.Alignment alineacion = pw.Alignment.centerLeft,
    PdfColor color = _grisTexto,
    bool negrita = false,
  }) {
    return pw.Container(
      alignment: alineacion,
      padding: const pw.EdgeInsets.symmetric(
        horizontal: 7,
        vertical: 6,
      ),
      child: pw.Text(
        texto,
        style: pw.TextStyle(
          color: color,
          fontSize: 7.5,
          fontWeight: negrita ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
      ),
    );
  }

  static pw.Widget _footer({
    required pw.Context context,
    required String fechaTexto,
  }) {
    return pw.Container(
      margin: const pw.EdgeInsets.only(top: 10),
      padding: const pw.EdgeInsets.only(top: 7),
      decoration: const pw.BoxDecoration(
        border: pw.Border(
          top: pw.BorderSide(
            color: _grisBorde,
            width: 0.8,
          ),
        ),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            'Generado desde Control de Asistencia · $fechaTexto',
            style: const pw.TextStyle(
              color: _grisTexto,
              fontSize: 7,
            ),
          ),
          pw.Text(
            'Página ${context.pageNumber} de ${context.pagesCount}',
            style: const pw.TextStyle(
              color: _grisTexto,
              fontSize: 7,
            ),
          ),
        ],
      ),
    );
  }

  static PdfColor _colorPorcentajePdf(double porcentaje) {
    if (porcentaje >= 80) return _verde;
    if (porcentaje >= 60) return _naranja;
    return _rojo;
  }

  static String _limpiarNombreArchivo(String valor) {
    final sinCaracteresInvalidos = valor
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), '')
        .trim();

    return sinCaracteresInvalidos
        .replaceAll(RegExp(r'\s+'), '_')
        .replaceAll(RegExp(r'_+'), '_');
  }
}
