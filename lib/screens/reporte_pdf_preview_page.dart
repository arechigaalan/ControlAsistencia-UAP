import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

class ReportePdfPreviewPage extends StatelessWidget {
  final String titulo;
  final String nombreArchivo;
  final Future<Uint8List> Function(PdfPageFormat format) buildPdf;

  const ReportePdfPreviewPage({
    super.key,
    required this.titulo,
    required this.nombreArchivo,
    required this.buildPdf,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(titulo),
      ),
      body: PdfPreview(
        build: buildPdf,
        initialPageFormat: PdfPageFormat.a4.landscape,
        pdfFileName: nombreArchivo,
        allowPrinting: true,
        allowSharing: true,
        canChangeOrientation: false,
        canChangePageFormat: false,
        canDebug: false,
        dynamicLayout: false,
        maxPageWidth: 900,
        scrollViewDecoration: const BoxDecoration(
          color: Color(0xFFF1F3F5),
        ),
        loadingWidget: const Center(
          child: CircularProgressIndicator(),
        ),
        onError: (context, error) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.error_outline,
                    size: 42,
                    color: Color(0xFFD93025),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'No fue posible generar la vista previa del reporte.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(0xFF01152E),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    error.toString(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xFF5B6573),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
