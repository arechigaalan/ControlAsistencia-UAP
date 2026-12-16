import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/registro_asistencia.dart';
import '../models/resumen_asistencia_grupo.dart';
import '../services/auth_service.dart';
import '../services/local_storage.dart';
import '../services/turno_helper.dart';
import '../services/utils_fechas.dart';
import '../widgets/dialogo_eliminacion.dart';

class DetalleSesionPage extends StatefulWidget {
  final int docenteId;
  final String sessionId;
  final String fechaClase;
  final String tituloSesion;
  final int parcial;

  const DetalleSesionPage({super.key, required this.docenteId,
    required this.sessionId, required this.fechaClase, required this.tituloSesion,
    required this.parcial});

  @override
  State<DetalleSesionPage> createState() => _DetalleSesionPageState();
}

class _DetalleSesionPageState extends State<DetalleSesionPage> {
  static const azul = Color(0xFF01152E);
  static const dorado = Color(0xFFE3C076);
  static const verde = Color(0xFF1E8E3E);
  static const rojo = Color(0xFFB42318);
  static const ocre = Color(0xFF8A6B20);
  List<RegistroAsistencia> registros = [];
  RegistroAsistencia? referencia;
  String hora = '';
  String? _abierta;
  bool cargando = true;
  bool _guardando = false;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    cargarRegistros();
  }

  String _fecha(String fecha) {
    final d = DateTime.tryParse(fecha);
    return d == null ? fecha : DateFormat('dd/MM/yyyy').format(d);
  }

  Future<void> cargarRegistros() async {
    try {
      if (widget.docenteId <= 0 || await AuthService.obtenerDocenteIdInt() != widget.docenteId) {
        throw StateError('La sesión del docente cambió.');
      }
      final lista = (await LocalStorage.obtenerRegistrosPorSesion(widget.sessionId,
        docenteId: widget.docenteId)).where(esRegistroValido).toList()
        ..sort((a, b) => a.fechaHoraEscaneo.compareTo(b.fechaHoraEscaneo));
      final ref = lista.isEmpty ? null : lista.first;
      final datos = await LocalStorage.obtenerSesionPorId(widget.sessionId);
      final fechaHora = datos != null && datos.docenteId == widget.docenteId
          ? datos.fechaCreacion : ref?.fechaHoraEscaneo ?? '';
      final resultado = <RegistroAsistencia>[];
      if (ref != null) {
        final grupoId = ref.grupoDocenteId > 0 ? ref.grupoDocenteId :
            (datos != null && datos.docenteId == widget.docenteId && datos.grupoDocenteId > 0
              ? datos.grupoDocenteId : 0);
        final resumen = await LocalStorage.obtenerResumenAsistenciaGrupo(
          docenteId: widget.docenteId,
          grupoDocenteId: grupoId > 0 ? grupoId : null,
          plantel: ref.plantel, semestre: ref.semestre, grupo: ref.grupo,
          turno: ref.turno, modalidad: ref.modalidad, materiaClave: ref.materiaClave,
          parcial: ref.parcial);
        final coincidencias = resumen.sesiones.where((s) => s.sessionId == widget.sessionId);
        if (coincidencias.isNotEmpty) {
          final sesion = coincidencias.first;
          for (final alumno in resumen.alumnos) {
            final r = sesion.registrosPorCurp[alumno.curp];
            // Usa el nombre e identificador actuales del padrón y conserva
            // la hora del registro original. Las faltas no se guardan.
            resultado.add(RegistroAsistencia(
              idRegistro: r?.idRegistro ?? 'falta_${widget.sessionId}_${alumno.curp}',
              sessionId: widget.sessionId, plantel: ref.plantel,
              nombre: alumno.nombre, matricula: alumno.matricula,
              semestre: ref.semestre, grupo: ref.grupo, turno: ref.turno,
              modalidad: ref.modalidad, curp: alumno.curp,
              materiaClave: ref.materiaClave, materiaNombre: ref.materiaNombre,
              tipoRegistro: sesion.estado(alumno.curp).toLowerCase(),
              fechaClase: ref.fechaClase, fechaHoraEscaneo: r?.fechaHoraEscaneo ?? '',
              codigo: r?.codigo ?? 'FALTA_CALCULADA', parcial: ref.parcial,
              docenteId: widget.docenteId, grupoDocenteId: grupoId));
          }
        }
      }
      resultado.sort((a, b) => a.nombre.compareTo(b.nombre));
      if (!mounted) return;
      setState(() {
        registros = resultado;
        referencia = ref;
        hora = fechaHora.length >= 16 ? fechaHora.substring(11, 16) : '';
        _abierta = null;
        cargando = false;
        _error = false;
      });
    } catch (_) {
      if (mounted) setState(() { cargando = false; _error = true; });
    }
  }

  Future<void> _justificar(RegistroAsistencia falta) async {
    if (_guardando || falta.tipoRegistro != 'falta') return;
    setState(() { _guardando = true; _abierta = null; });
    try {
      final aceptar = await mostrarDialogoConfirmacion(context,
        titulo: 'Justificar falta', principal: falta.nombre,
        secundario: '${falta.semestre}° ${falta.grupo}', detalle: _fecha(falta.fechaClase),
        aviso: 'La falta se marcará como justificada.', accion: 'Justificar',
        icono: Icons.assignment_turned_in_outlined);
      if (!mounted || aceptar != true) return;
      if (await AuthService.obtenerDocenteIdInt() != widget.docenteId) throw StateError('La sesión cambió.');
      final actuales = await LocalStorage.obtenerRegistrosPorSesion(widget.sessionId, docenteId: widget.docenteId);
      if (actuales.any((r) => esRegistroValido(r) && normalizarCurp(r.curp) == normalizarCurp(falta.curp))) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('El alumno ya tiene registro en esta sesión')));
        await cargarRegistros();
        return;
      }
      if (!actuales.any(esRegistroValido)) throw StateError('La sesión ya no está disponible.');
      await LocalStorage.guardarRegistro(RegistroAsistencia(
        idRegistro: '${DateTime.now().microsecondsSinceEpoch}_${falta.curp}', sessionId: widget.sessionId,
        plantel: falta.plantel, nombre: falta.nombre, matricula: falta.matricula,
        semestre: falta.semestre, grupo: falta.grupo, turno: falta.turno, modalidad: falta.modalidad,
        curp: falta.curp, materiaClave: falta.materiaClave, materiaNombre: falta.materiaNombre,
        tipoRegistro: 'justificada', fechaClase: falta.fechaClase, fechaHoraEscaneo: UtilsFechas.fechaHora(DateTime.now()),
        codigo: 'JUSTIFICACION_MANUAL', parcial: falta.parcial, docenteId: widget.docenteId,
        grupoDocenteId: falta.grupoDocenteId));
      await cargarRegistros();
      if (mounted && !_error) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Falta justificada correctamente')));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No fue posible justificar la falta')));
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  int _total(String estado) => registros.where((r) => r.tipoRegistro.toLowerCase() == estado).length;

  Widget _indicador(String titulo, int cantidad, Color color) => Expanded(child: Container(
    height: 62, padding: const EdgeInsets.all(5),
    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.white12)),
    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      Expanded(child: FittedBox(fit: BoxFit.scaleDown, child: Text('$cantidad', style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 22)))),
      FittedBox(fit: BoxFit.scaleDown, child: Text(titulo, style: const TextStyle(color: Color(0xFFD1D9E3), fontSize: 11, fontWeight: FontWeight.w600))),
    ]),
  ));

  Widget _encabezado() {
    final r = referencia;
    final datosSesion = Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 10,
      runSpacing: 4,
      children: [
        Text(_fecha(r?.fechaClase ?? widget.fechaClase),
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
        if (hora.isNotEmpty)
          Text(hora, style: const TextStyle(color: Color(0xFFD1D9E3))),
        Text('Parcial ${r?.parcial ?? widget.parcial}',
          style: const TextStyle(color: dorado, fontWeight: FontWeight.w600)),
      ],
    );
    return Padding(padding: const EdgeInsets.fromLTRB(16, 14, 16, 10), child: Container(
      width: double.infinity, padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(gradient: const LinearGradient(colors: [azul, Color(0xFF17325C)]), borderRadius: BorderRadius.circular(18)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (r != null) ...[
          LayoutBuilder(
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
                        '${r.semestre}° ${r.grupo}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: dorado, fontSize: 25, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        '${r.plantel} · ${TurnoHelper.nombreTurno(r.turno)} · ${TurnoHelper.nombreModalidad(r.modalidad)}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Color(0xFFD1D9E3), fontSize: 12),
                      ),
                      const SizedBox(height: 8),
                      datosSesion,
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Tooltip(
                    message: r.materiaNombre,
                    child: Text(
                      r.materiaNombre,
                      textAlign: TextAlign.right,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ] else ...[
          Center(child: Text(widget.tituloSesion, textAlign: TextAlign.center,
            style: const TextStyle(color: dorado, fontWeight: FontWeight.w700))),
          const SizedBox(height: 8),
          Center(child: datosSesion),
        ],
        const SizedBox(height: 12),
        Row(children: [
          _indicador('Asistencias', _total('asistencia'), const Color(0xFF86E3A2)),
          const SizedBox(width: 6), _indicador('Justificadas', _total('justificada'), dorado),
          const SizedBox(width: 6), _indicador('Faltas', _total('falta'), const Color(0xFFFF9E98)),
        ]),
      ]),
    ));
  }

  Widget _tarjeta(RegistroAsistencia r) {
    final estado = r.tipoRegistro.toLowerCase();
    final falta = estado == 'falta';
    final justificada = estado == 'justificada';
    final color = falta ? rojo : justificada ? ocre : verde;
    final etiqueta = falta ? 'Falta' : justificada ? 'Justificada' : 'Asistencia';
    final tarjeta = Container(padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE5E7EB))),
      child: Row(children: [
        Container(width: 42, height: 42, decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
          child: Icon(falta ? Icons.close : justificada ? Icons.assignment_turned_in_outlined : Icons.check, color: color)),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(r.nombre, style: const TextStyle(color: azul, fontSize: 14, fontWeight: FontWeight.w700)),
          if (estado == 'asistencia' && r.fechaHoraEscaneo.length >= 16)
            Text(r.fechaHoraEscaneo.substring(11, 16), style: const TextStyle(color: Color(0xFF5B6573), fontSize: 12)),
        ])),
        const SizedBox(width: 8),
        Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(999)),
          child: Text(etiqueta, style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 12))),
      ]));
    if (!falta) return tarjeta;
    return _TarjetaJustificableDeslizable(key: ValueKey(r.curp), abierta: _abierta == r.curp,
      habilitada: !_guardando, alCambiar: (abierta) => setState(() {
        if (abierta) { _abierta = r.curp; } else if (_abierta == r.curp) { _abierta = null; }
      }), alJustificar: () => _justificar(r), child: GestureDetector(
        onTap: () { if (_abierta == r.curp) setState(() => _abierta = null); }, child: tarjeta));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Detalle de sesión')),
    body: cargando ? const Center(child: CircularProgressIndicator()) : _error
      ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('No fue posible consultar la sesión'),
          TextButton.icon(onPressed: cargarRegistros, icon: const Icon(Icons.refresh), label: const Text('Reintentar')),
        ]))
      : Column(children: [
        _encabezado(),
        Expanded(child: registros.isEmpty ? const Center(child: Text('No hay registros en esta sesión'))
          : ListView.separated(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            itemCount: registros.length, separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (_, i) => _tarjeta(registros[i]))),
      ]),
  );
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
  static const double _anchoAccion = 116;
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
