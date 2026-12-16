import 'package:flutter/material.dart';

import 'detalle_alumno_estadistica_page.dart';
import '../services/local_storage.dart';
import '../models/resumen_asistencia_grupo.dart';
import '../services/auth_service.dart';
import '../widgets/dialogo_eliminacion.dart';
import '../services/reporte_pdf_service.dart';
import '../services/turno_helper.dart';
import 'reporte_pdf_preview_page.dart';

class DetalleEstadisticasGrupoPage extends StatefulWidget {
  final int docenteId;
  final int? grupoDocenteId;
  final String plantel;
  final String semestre;
  final String grupo;
  final String turno;
  final String modalidad;
  final String materiaClave;
  final String materiaNombre;

  const DetalleEstadisticasGrupoPage({
    super.key,
    required this.docenteId,
    this.grupoDocenteId,
    required this.plantel,
    required this.semestre,
    required this.grupo,
    required this.turno,
    required this.modalidad,
    required this.materiaClave,
    required this.materiaNombre,
  });

  @override
  State<DetalleEstadisticasGrupoPage> createState() =>
      _DetalleEstadisticasGrupoPageState();
}

class _DetalleEstadisticasGrupoPageState
    extends State<DetalleEstadisticasGrupoPage> {
  bool cargando = true;
  bool _eliminando = false;
  String _busqueda = '';
  String? _alumnoDeslizado;
  final _busquedaController = TextEditingController();
  final _busquedaFocus = FocusNode();
  int parcialSeleccionado = 1;

  List<int> parcialesDisponibles = [];
  List<AlumnoResumenAsistencia> alumnos = [];

  int totalSesiones = 0;
  int totalAlumnos = 0;
  int totalFaltas = 0;
  double promedioAsistencia = 0;

  @override
  void initState() {
    super.initState();
    cargarParciales();
  }

  @override
  void dispose() {
    _busquedaController.dispose();
    _busquedaFocus.dispose();
    super.dispose();
  }

  Future<void> cargarParciales() => cargarEstadisticas(inicial: true);

  Future<void> cargarEstadisticas({bool inicial = false}) async {
    if (!mounted) return;
    setState(() => cargando = true);
    try {
      if (await AuthService.obtenerDocenteIdInt() != widget.docenteId) {
        throw StateError('La sesión cambió.');
      }
      final resumen = await LocalStorage.obtenerResumenAsistenciaGrupo(
        docenteId: widget.docenteId, grupoDocenteId: widget.grupoDocenteId,
        plantel: widget.plantel, semestre: widget.semestre, grupo: widget.grupo,
        turno: widget.turno, modalidad: widget.modalidad, materiaClave: widget.materiaClave,
        parcial: inicial ? null : parcialSeleccionado,
      );
      if (!mounted) return;
      setState(() {
        alumnos = resumen.alumnos;
        parcialesDisponibles = resumen.parcialesDisponibles;
        parcialSeleccionado = resumen.parcial;
        _alumnoDeslizado = null;
        if (alumnos.isEmpty) {
          _busqueda = '';
          _busquedaController.clear();
        }
        totalSesiones = resumen.totalSesiones;
        totalAlumnos = alumnos.length;
        totalFaltas = resumen.totalFaltas;
        promedioAsistencia = resumen.promedio;
        cargando = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        alumnos = [];
        totalSesiones = 0;
        totalAlumnos = 0;
        totalFaltas = 0;
        promedioAsistencia = 0;
        cargando = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('No fue posible consultar las estadísticas')));
    }
  }

  Future<void> _eliminarAlumno(AlumnoResumenAsistencia alumno) async {
    if (_eliminando || cargando) return;
    _busquedaFocus.unfocus();
    setState(() => _alumnoDeslizado = null);
    final confirmar = await mostrarDialogoEliminacion(context,
      titulo: 'Eliminar alumno', principal: alumno.nombre,
      secundario: '${widget.semestre}° ${widget.grupo}', detalle: widget.materiaNombre,
      aviso: 'Se eliminarán todos sus registros de esta asignación.',
      escribirEliminar: false, icono: Icons.person_remove_outlined);
    if (!mounted || confirmar != true || _eliminando) return;
    setState(() => _eliminando = true);
    try {
      if (await AuthService.obtenerDocenteIdInt() != widget.docenteId) {
        throw StateError('La sesión cambió.');
      }
      if (widget.grupoDocenteId != null) {
        await LocalStorage.eliminarAlumnoDelGrupo(docenteId: widget.docenteId,
          grupoDocenteId: widget.grupoDocenteId!, curp: alumno.curp);
      } else {
        await LocalStorage.eliminarAlumnoDeHistorial(docenteId: widget.docenteId,
          plantel: widget.plantel, semestre: widget.semestre, grupo: widget.grupo,
          turno: widget.turno, modalidad: widget.modalidad,
          materiaClave: widget.materiaClave, curp: alumno.curp);
      }
      await cargarEstadisticas();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Alumno eliminado')));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No fue posible eliminar al alumno')));
    } finally {
      if (mounted) setState(() { _eliminando = false; cargando = false; });
    }
  }

  Color _colorPorcentaje(double porcentaje) {
    if (porcentaje >= 80) return const Color(0xFF1E8E3E);
    if (porcentaje >= 60) return const Color(0xFFB26A00);
    return const Color(0xFFD93025);
  }

  Future<void> _abrirReporteGrupo() async {
    if (cargando || totalSesiones == 0 || alumnos.isEmpty) return;

    final datos = ReporteGrupoData(
      plantel: widget.plantel,
      semestre: widget.semestre,
      grupo: widget.grupo,
      turno: TurnoHelper.nombreTurno(widget.turno),
      modalidad: TurnoHelper.nombreModalidad(widget.modalidad),
      materiaNombre: widget.materiaNombre,
      parcial: parcialSeleccionado,
      totalSesiones: totalSesiones,
      promedioAsistencia: promedioAsistencia,
      totalFaltas: totalFaltas,
      alumnos: alumnos
          .map(
            (alumno) => ReporteGrupoAlumno(
              nombre: alumno.nombre,
              asistencias: alumno.asistencias,
              justificadas: alumno.justificadas,
              faltas: alumno.faltas,
              porcentaje: alumno.porcentaje,
            ),
          )
          .toList(),
    );

    final nombreArchivo = ReportePdfService.nombreArchivoGrupo(datos);

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ReportePdfPreviewPage(
          titulo: 'Vista previa del reporte',
          nombreArchivo: nombreArchivo,
          buildPdf: (_) => ReportePdfService.generarReporteGrupo(datos),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visibles = alumnos.where((a) => a.nombre.toUpperCase().contains(_busqueda)).toList();
    final media = MediaQuery.of(context);
    final tecladoVisible = media.viewInsets.bottom > 0;
    final espacioConTeclado = media.size.height - media.viewInsets.bottom -
        media.padding.top - kToolbarHeight;

    return Scaffold(
      appBar: AppBar(title: const Text('Estadísticas')),
      body: Column(
        children: [
          if (!tecladoVisible) Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF01152E), Color(0xFF17325C)],
                ),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _identidadGrupo(),
                  const SizedBox(height: 12),
                  const Divider(height: 1, color: Colors.white24),
                  const SizedBox(height: 12),
                  _indicadoresGrupo(),
                  if (totalSesiones > 0) ...[
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: cargando || _eliminando || alumnos.isEmpty
                            ? null
                            : _abrirReporteGrupo,
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFE3C076),
                          foregroundColor: const Color(0xFF01152E),
                          disabledBackgroundColor:
                              const Color(0xFFE3C076).withValues(alpha: 0.45),
                          disabledForegroundColor:
                              const Color(0xFF01152E).withValues(alpha: 0.60),
                          minimumSize: const Size.fromHeight(46),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          textStyle: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                        icon: const Icon(Icons.picture_as_pdf_outlined),
                        label: const Text('Reporte PDF'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ) else if (espacioConTeclado >= 220)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFF01152E),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _identidadGrupo(compacto: true),
                    if (espacioConTeclado >= 280) ...[
                      const SizedBox(height: 10),
                      _indicadoresGrupo(compacto: true),
                    ],
                  ],
                ),
              ),
            ) else
              const SizedBox(height: 8),
          if (alumnos.isNotEmpty)
            Padding(key: const ValueKey('buscar-alumno'), padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: TextField(
                controller: _busquedaController,
                focusNode: _busquedaFocus,
                textInputAction: TextInputAction.search,
                onChanged: (v) => setState(() {
                  _busqueda = v.trim().toUpperCase();
                  _alumnoDeslizado = null;
                }),
                decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: 'Buscar alumno',
                  suffixIcon: _busqueda.isEmpty ? null : IconButton(
                    tooltip: 'Limpiar búsqueda', icon: const Icon(Icons.close),
                    onPressed: () {
                      _busquedaController.clear();
                      setState(() {
                        _busqueda = '';
                        _alumnoDeslizado = null;
                      });
                      _busquedaFocus.requestFocus();
                    },
                  ),
                  isDense: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(14))),
              )),
          if (cargando)
            const Expanded(child: Center(child: CircularProgressIndicator()))
          else
            Expanded(
              child: alumnos.isEmpty
                  ? const Center(child: Text('Aún no hay alumnos registrados'))
                  : visibles.isEmpty
                  ? const Center(child: Text('Sin coincidencias'))
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      itemCount: visibles.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (_, index) {
                        final a = visibles[index];
                        final color = _colorPorcentaje(a.porcentaje);

                        return _TarjetaAlumnoDeslizable(
                          key: ValueKey(a.curp),
                          abierta: _alumnoDeslizado == a.curp,
                          habilitada: !_eliminando,
                          alCambiar: (abierta) => setState(() {
                            if (abierta) {
                              _alumnoDeslizado = a.curp;
                            } else if (_alumnoDeslizado == a.curp) {
                              _alumnoDeslizado = null;
                            }
                          }),
                          alEliminar: () => _eliminarAlumno(a),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: _eliminando ? null : () async {
                              if (_alumnoDeslizado == a.curp) {
                                setState(() => _alumnoDeslizado = null);
                                return;
                              }
                              if (_alumnoDeslizado != null) {
                                setState(() => _alumnoDeslizado = null);
                              }
                              _busquedaFocus.unfocus();
                              await Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => DetalleAlumnoEstadisticaPage(
                                    grupoDocenteId: widget.grupoDocenteId,
                                    docenteIdEsperado: widget.docenteId,
                                    curp: a.curp,
                                    nombre: a.nombre,
                                    matricula: a.matricula,
                                    plantel: widget.plantel,
                                    semestre: widget.semestre,
                                    grupo: widget.grupo,
                                    turno: widget.turno,
                                    modalidad: widget.modalidad,
                                    materiaClave: widget.materiaClave,
                                    materiaNombre: widget.materiaNombre,
                                    parcial: parcialSeleccionado,
                                  ),
                                ),
                              );
                              if (!mounted) return;
                              await cargarEstadisticas();
                            },
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: const Color(0xFFE5E7EB),
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.04),
                                    blurRadius: 8,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: Row(
                                children: [
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          a.nombre,
                                          style: const TextStyle(
                                            color: Color(0xFF01152E),
                                            fontWeight: FontWeight.bold,
                                            fontSize: 14,
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 6,
                                          children: [
                                            _chip(
                                              'Asist: ${a.asistencias}',
                                              const Color(0xFFEAF7EE),
                                              const Color(0xFF1E8E3E),
                                            ),
                                            _chip(
                                              'Just: ${a.justificadas}',
                                              const Color(0xFFFFF8E8),
                                              const Color(0xFF8A6B20),
                                            ),
                                            _chip(
                                              'Falt: ${a.faltas}',
                                              const Color(0xFFFFF1F0),
                                              const Color(0xFFD93025),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  if (totalSesiones > 0)
                                    Text('${a.porcentaje.toStringAsFixed(0)}%',
                                      style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 23)),
                                  if (totalSesiones == 0)
                                    const Icon(Icons.chevron_right, color: Color(0xFF94A3B8)),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
        ],
      ),
    );
  }

  Widget _identidadGrupo({bool compacto = false}) {
    return LayoutBuilder(
      builder: (context, constraints) => Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.60),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  '${widget.semestre}° ${widget.grupo}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: const Color(0xFFE3C076),
                    fontWeight: FontWeight.w800,
                    fontSize: compacto ? 22 : 27,
                  ),
                ),
                if (!compacto) ...[
                  const SizedBox(height: 5),
                  Text(
                    '${widget.plantel} · ${TurnoHelper.nombreTurno(widget.turno)} · ${TurnoHelper.nombreModalidad(widget.modalidad)}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xFFD1D9E3),
                      fontSize: 12,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Tooltip(
              message: widget.materiaNombre,
              child: Text(
                widget.materiaNombre,
                textAlign: TextAlign.right,
                maxLines: compacto ? 1 : 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: compacto ? 14 : 16,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _indicadoresGrupo({bool compacto = false}) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const espacio = 6.0;
        final escala = MediaQuery.textScalerOf(context).scale(12) / 12;
        final columnas = constraints.maxWidth >= 264 * escala ? 4 : 2;
        final ancho = (constraints.maxWidth - espacio * (columnas - 1) - 0.5) / columnas;
        return Wrap(
          spacing: espacio,
          runSpacing: espacio,
          children: [
            SizedBox(width: ancho, child: _selectorParcial(compacto: compacto, ancho: ancho)),
            SizedBox(
              width: ancho,
              child: _indicador('Promedio', '${promedioAsistencia.toStringAsFixed(0)}%',
                compacto: compacto, destacado: true),
            ),
            SizedBox(width: ancho, child: _indicador('Alumnos', '$totalAlumnos', compacto: compacto)),
            SizedBox(width: ancho, child: _indicador('Sesiones', '$totalSesiones', compacto: compacto)),
          ],
        );
      },
    );
  }

  Widget _selectorParcial({required bool compacto, required double ancho}) {
    return PopupMenuButton<int>(
      tooltip: 'Seleccionar parcial',
      position: PopupMenuPosition.under,
      constraints: BoxConstraints.tightFor(width: ancho),
      menuPadding: const EdgeInsets.symmetric(vertical: 4),
      enabled: !cargando && !_eliminando && parcialesDisponibles.isNotEmpty,
      initialValue: parcialSeleccionado,
      color: const Color(0xFF17325C),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      itemBuilder: (_) => parcialesDisponibles.map((p) => PopupMenuItem<int>(
        value: p,
        padding: const EdgeInsets.symmetric(horizontal: 5),
        height: 44,
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('$p', style: TextStyle(
                  color: p == parcialSeleccionado ? const Color(0xFFE3C076) : Colors.white,
                  fontWeight: FontWeight.w700, fontSize: 18)),
                if (p == parcialSeleccionado) ...[
                  const SizedBox(width: 4),
                  const Icon(Icons.check_rounded, color: Color(0xFFE3C076), size: 16),
                ],
              ],
            ),
          ),
        ),
      )).toList(),
      onSelected: (value) async {
        if (!mounted || cargando || _eliminando || value == parcialSeleccionado) return;
        _busquedaFocus.unfocus();
        setState(() {
          parcialSeleccionado = value;
          _alumnoDeslizado = null;
        });
        await cargarEstadisticas();
      },
      child: _indicador('Parcial', '$parcialSeleccionado', compacto: compacto, selector: true),
    );
  }

  Widget _indicador(String label, String value, {
    required bool compacto,
    bool destacado = false,
    bool selector = false,
  }) {
    const dorado = Color(0xFFE3C076);
    final color = destacado || selector ? dorado : Colors.white;
    return Container(
      height: compacto ? 48 : 62,
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 5),
      decoration: BoxDecoration(
        color: selector ? dorado.withValues(alpha: 0.13) : Colors.white.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: selector ? dorado.withValues(alpha: 0.65) : Colors.white12),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(value, style: TextStyle(
                    color: color, fontSize: compacto ? 17 : 22, fontWeight: FontWeight.w800)),
                  if (selector) const Icon(Icons.expand_more, color: dorado, size: 17),
                ],
              ),
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label, style: TextStyle(
              color: selector ? dorado : const Color(0xFFD1D9E3),
              fontSize: 11, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  Widget _chip(String text, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: fg),
      ),
    );
  }
}

/// Revela una acción sin retirar la tarjeta ni borrar datos mediante el gesto.
class _TarjetaAlumnoDeslizable extends StatefulWidget {
  final bool abierta;
  final bool habilitada;
  final ValueChanged<bool> alCambiar;
  final VoidCallback alEliminar;
  final Widget child;

  const _TarjetaAlumnoDeslizable({
    super.key,
    required this.abierta,
    required this.habilitada,
    required this.alCambiar,
    required this.alEliminar,
    required this.child,
  });

  @override
  State<_TarjetaAlumnoDeslizable> createState() => _TarjetaAlumnoDeslizableState();
}

class _TarjetaAlumnoDeslizableState extends State<_TarjetaAlumnoDeslizable> {
  static const double _anchoAccion = 72;
  double? _arrastre;

  @override
  Widget build(BuildContext context) {
    final distancia = _arrastre ?? (widget.abierta ? -_anchoAccion : 0.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Stack(
        children: [
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            width: _anchoAccion,
            child: ExcludeSemantics(
              excluding: !widget.abierta,
              child: Center(
                child: IconButton.filled(
                  tooltip: 'Eliminar alumno',
                  onPressed: widget.habilitada && widget.abierta && _arrastre == null
                      ? widget.alEliminar
                      : null,
                  style: IconButton.styleFrom(
                    backgroundColor: const Color(0xFFB42318),
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: const Color(0xFFB42318),
                    disabledForegroundColor: Colors.white,
                    minimumSize: const Size(48, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.person_remove_outlined, size: 24),
                ),
              ),
            ),
          ),
          AnimatedContainer(
            duration: _arrastre == null ? const Duration(milliseconds: 180) : Duration.zero,
            curve: Curves.easeOutCubic,
            transform: Matrix4.translationValues(distancia, 0, 0),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onLongPress: widget.habilitada
                  ? () => widget.alCambiar(!widget.abierta)
                  : null,
              onHorizontalDragStart: widget.habilitada
                  ? (_) {
                      setState(() => _arrastre = widget.abierta ? -_anchoAccion : 0.0);
                    }
                  : null,
              onHorizontalDragUpdate: widget.habilitada
                  ? (d) {
                      setState(() {
                        _arrastre = ((_arrastre ?? distancia) + d.delta.dx)
                            .clamp(-_anchoAccion, 0.0)
                            .toDouble();
                      });
                    }
                  : null,
              onHorizontalDragEnd: widget.habilitada
                  ? (d) {
                      final velocidad = d.primaryVelocity ?? 0;
                      final abrir = velocidad.abs() > 350
                          ? velocidad < 0
                          : (_arrastre ?? distancia).abs() >= _anchoAccion / 2;
                      setState(() => _arrastre = null);
                      widget.alCambiar(abrir);
                    }
                  : null,
              onHorizontalDragCancel: widget.habilitada
                  ? () {
                      setState(() => _arrastre = null);
                    }
                  : null,
              child: widget.child,
            ),
          ),
        ],
      ),
    );
  }
}

