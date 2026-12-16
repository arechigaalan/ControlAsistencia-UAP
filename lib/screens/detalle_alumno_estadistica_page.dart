import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/registro_asistencia.dart';
import '../models/resumen_asistencia_grupo.dart';
import '../services/local_storage.dart';
import '../services/auth_service.dart';
import '../services/utils_fechas.dart';
import '../widgets/dialogo_eliminacion.dart';

class DetalleAlumnoEstadisticaPage extends StatefulWidget {
  final int? grupoDocenteId;
  final int? docenteIdEsperado;
  final String curp;
  final String nombre;
  final String matricula;
  final String plantel;
  final String semestre;
  final String grupo;
  final String turno;
  final String modalidad;
  final String materiaClave;
  final String materiaNombre;
  final int parcial;

  const DetalleAlumnoEstadisticaPage({
    super.key,
    this.grupoDocenteId,
    this.docenteIdEsperado,
    required this.curp,
    required this.nombre,
    required this.matricula,
    required this.plantel,
    required this.semestre,
    required this.grupo,
    required this.turno,
    required this.modalidad,
    required this.materiaClave,
    required this.materiaNombre,
    required this.parcial,
  });

  @override
  State<DetalleAlumnoEstadisticaPage> createState() =>
      _DetalleAlumnoEstadisticaPageState();
}

class _DetalleAlumnoEstadisticaPageState
    extends State<DetalleAlumnoEstadisticaPage> {
  bool cargando = true;
  bool _error = false;
  int docenteId = 0;
  bool guardandoJustificacion = false;
  List<_DetalleDia> detalles = [];
  int totalSesiones = 0;
  int totalAsistencias = 0;
  int totalJustificadas = 0;
  int totalFaltas = 0;
  double porcentajeAsistencia = 0;
  String? _detalleDeslizado;

  @override
  void initState() {
    super.initState();
    cargar();
  }

  Future<void> cargar() async {
    try {
      docenteId = await AuthService.obtenerDocenteIdInt();
      if (docenteId <= 0 || (widget.docenteIdEsperado != null &&
          docenteId != widget.docenteIdEsperado)) {
        if (mounted) Navigator.of(context).pop();
        return;
      }
      final resumen = await LocalStorage.obtenerResumenAsistenciaGrupo(
        docenteId: docenteId, grupoDocenteId: widget.grupoDocenteId,
        plantel: widget.plantel, semestre: widget.semestre, grupo: widget.grupo,
        turno: widget.turno, modalidad: widget.modalidad, materiaClave: widget.materiaClave,
        parcial: widget.parcial,
      );
      final lista = resumen.sesiones.reversed.map((s) => _DetalleDia(
        sessionId: s.sessionId, fechaClase: s.referencia.fechaClase,
        horaSesion: _hora(s.referencia.fechaHoraEscaneo),
        estado: s.estado(widget.curp), referencia: s.referencia,
      )).toList();

      final asistencias = lista.where((d) => d.estado == 'Asistencia').length;
      final justificadas = lista.where((d) => d.estado == 'Justificada').length;
      final faltas = lista.where((d) => d.estado == 'Falta').length;
      final total = lista.length;
      final porcentaje =
          total == 0 ? 0.0 : ((asistencias + justificadas) / total) * 100;

      if (!mounted) return;

      setState(() {
        detalles = lista;
        _detalleDeslizado = null;
        totalSesiones = total;
        totalAsistencias = asistencias;
        totalJustificadas = justificadas;
        totalFaltas = faltas;
        porcentajeAsistencia = porcentaje;
        cargando = false;
        _error = false;
      });
    } catch (_) {
      if (mounted) setState(() { cargando = false; _error = true; });
    }
  }

  String _fechaVisible(String fecha) {
    try {
      return DateFormat('dd/MM/yyyy').format(DateTime.parse(fecha));
    } catch (_) {
      return fecha;
    }
  }

  String _hora(String fechaHora) {
    if (fechaHora.length >= 16) return fechaHora.substring(11, 16);
    return '—';
  }

  String _generarIdRegistro() {
    return DateTime.now().microsecondsSinceEpoch.toString();
  }

  Color _colorEstado(String estado) {
    if (estado == 'Asistencia') return const Color(0xFF1E8E3E);
    if (estado == 'Justificada') return const Color(0xFFA6894B);
    return const Color(0xFFD93025);
  }

  IconData _iconoEstado(String estado) {
    if (estado == 'Falta') return Icons.close;
    return Icons.check;
  }

  Future<void> _justificarFalta(_DetalleDia detalle) async {
    if (guardandoJustificacion) return;

    setState(() => _detalleDeslizado = null);

    final confirmar = await mostrarDialogoConfirmacion(context,
      titulo: 'Justificar falta', principal: widget.nombre,
      secundario: '${widget.semestre}° ${widget.grupo}',
      detalle: _fechaVisible(detalle.fechaClase),
      aviso: 'La falta se marcará como justificada.',
      accion: 'Justificar', icono: Icons.assignment_turned_in_outlined);

    if (!mounted || confirmar != true || guardandoJustificacion) return;

    setState(() {
      guardandoJustificacion = true;
    });

    try {
      if (await AuthService.obtenerDocenteIdInt() != docenteId) {
        throw StateError('La sesión cambió.');
      }
      final registrosSesion = await LocalStorage.obtenerRegistrosPorSesion(
        detalle.sessionId,
        docenteId: docenteId,
      );

      if (!registrosSesion.any(esRegistroValido)) {
        throw StateError('La sesión ya no está disponible.');
      }
      final yaTieneRegistro = registrosSesion.any((r) => esRegistroValido(r) &&
          normalizarCurp(r.curp) == normalizarCurp(widget.curp));

      if (yaTieneRegistro) {
        if (!mounted) return;
        setState(() {
          guardandoJustificacion = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('El alumno ya tiene registro en esta sesión'),
          ),
        );
        await cargar();
        return;
      }

      final ahora = DateTime.now();
      final referencia = detalle.referencia;

      final registro = RegistroAsistencia(
        idRegistro: _generarIdRegistro(),
        sessionId: detalle.sessionId,
        plantel: referencia.plantel,
        nombre: widget.nombre,
        matricula: widget.matricula,
        semestre: referencia.semestre,
        grupo: referencia.grupo,
        turno: referencia.turno,
        modalidad: referencia.modalidad,
        curp: widget.curp,
        materiaClave: referencia.materiaClave,
        materiaNombre: referencia.materiaNombre,
        tipoRegistro: 'justificada',
        fechaClase: referencia.fechaClase,
        fechaHoraEscaneo: UtilsFechas.fechaHora(ahora),
        codigo: 'JUSTIFICACION_MANUAL',
        parcial: referencia.parcial,
        docenteId: docenteId,
        grupoDocenteId: widget.grupoDocenteId ?? referencia.grupoDocenteId,
      );

      await LocalStorage.guardarRegistro(registro);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Falta justificada correctamente')),
      );

      await cargar();

    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('No fue posible justificar la falta')));
      }
    } finally {
      if (mounted) setState(() => guardandoJustificacion = false);
    }
  }

  Widget _resumenAlumno(String label, String value) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white24),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: const TextStyle(
                color: Color(0xFFE3C076),
                fontWeight: FontWeight.bold,
                fontSize: 15,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 10,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (cargando) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (_error) {
      return Scaffold(appBar: AppBar(title: const Text('Detalle del alumno')),
        body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('No fue posible consultar las asistencias'),
          TextButton(onPressed: cargar, child: const Text('Reintentar')),
        ])));
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Detalle del alumno'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [
                    Color(0xFF01152E),
                    Color(0xFF17325C),
                  ],
                ),
                borderRadius: BorderRadius.circular(18),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.12),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.nombre,
                    style: const TextStyle(
                      color: Color(0xFFE3C076),
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Matrícula/Aspirante: ${widget.matricula}',
                    style: const TextStyle(color: Colors.white70),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${widget.semestre}° ${widget.grupo} | ${widget.materiaNombre} | Parcial ${widget.parcial}',
                    style: const TextStyle(color: Colors.white),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _resumenAlumno('Sesiones', '$totalSesiones'),
                      const SizedBox(width: 8),
                      _resumenAlumno(
                        'Asis',
                        '$totalAsistencias',
                      ),
                      const SizedBox(width: 8),
                      _resumenAlumno('Just', '$totalJustificadas'),
                      const SizedBox(width: 8),
                      _resumenAlumno('Falt', '$totalFaltas'),
                      const SizedBox(width: 8),
                      _resumenAlumno(
                        '%',
                        '${porcentajeAsistencia.toStringAsFixed(0)}%',
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: detalles.isEmpty
                ? const Center(
                    child: Text('No hay sesiones para este parcial'),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    itemCount: detalles.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, index) {
                      final d = detalles[index];
                      final color = _colorEstado(d.estado);
                      final esFalta = d.estado == 'Falta';

                      final tarjeta = Container(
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
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: color.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(_iconoEstado(d.estado), color: color),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _fechaVisible(d.fechaClase),
                                    style: const TextStyle(
                                      color: Color(0xFF01152E),
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Hora de sesión: ${d.horaSesion}',
                                    style: const TextStyle(
                                      color: Color(0xFF5B6573),
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: color.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                d.estado,
                                style: TextStyle(
                                  color: color,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );

                      if (!esFalta) {
                        return tarjeta;
                      }

                      return _TarjetaJustificableDeslizable(
                        key: ValueKey(d.sessionId),
                        abierta: _detalleDeslizado == d.sessionId,
                        habilitada: !guardandoJustificacion,
                        alCambiar: (abierta) => setState(() {
                          if (abierta) {
                            _detalleDeslizado = d.sessionId;
                          } else if (_detalleDeslizado == d.sessionId) {
                            _detalleDeslizado = null;
                          }
                        }),
                        alJustificar: () => _justificarFalta(d),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: guardandoJustificacion
                              ? null
                              : () {
                                  if (_detalleDeslizado == d.sessionId) {
                                    setState(() => _detalleDeslizado = null);
                                  }
                                },
                          child: tarjeta,
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}


class _TarjetaJustificableDeslizable extends StatefulWidget {
  final bool abierta;
  final bool habilitada;
  final ValueChanged<bool> alCambiar;
  final VoidCallback alJustificar;
  final Widget child;

  const _TarjetaJustificableDeslizable({
    super.key,
    required this.abierta,
    required this.habilitada,
    required this.alCambiar,
    required this.alJustificar,
    required this.child,
  });

  @override
  State<_TarjetaJustificableDeslizable> createState() =>
      _TarjetaJustificableDeslizableState();
}

class _TarjetaJustificableDeslizableState
    extends State<_TarjetaJustificableDeslizable> {
  static const double _anchoAccion = 108;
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
                child: FilledButton.icon(
                  onPressed: widget.habilitada && widget.abierta && _arrastre == null
                      ? widget.alJustificar
                      : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFE3C076),
                    foregroundColor: const Color(0xFF01152E),
                    disabledBackgroundColor: const Color(0xFFE3C076),
                    disabledForegroundColor: const Color(0xFF01152E),
                    minimumSize: const Size(88, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    textStyle: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                  icon: const Icon(Icons.assignment_turned_in_outlined, size: 16),
                  label: const Text('Justificar'),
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

class _DetalleDia {
  final String sessionId;
  final String fechaClase;
  final String horaSesion;
  final String estado;
  final RegistroAsistencia referencia;

  _DetalleDia({
    required this.sessionId,
    required this.fechaClase,
    required this.horaSesion,
    required this.estado,
    required this.referencia,
  });
}
