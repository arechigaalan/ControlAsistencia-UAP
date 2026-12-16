import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../widgets/dialogo_eliminacion.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../models/materia.dart';
import '../models/grupo_docente.dart';
import '../services/grupo_academico_catalogo.dart';
import '../models/registro_asistencia.dart';
import '../models/session_data.dart';
import '../services/local_storage.dart';
import '../services/auth_service.dart';
import '../services/qr_identidad.dart';
import '../services/sonido_service.dart';
import '../services/turno_helper.dart';
import '../services/utils_fechas.dart';
import '../widgets/lista_registros_sesion.dart';
import '../widgets/overlay_estado.dart';

class ScannerPage extends StatefulWidget {
  final String tipoRegistro;
  final DateTime fechaClase;

  const ScannerPage({
    super.key,
    required this.tipoRegistro,
    required this.fechaClase,
  });

  @override
  State<ScannerPage> createState() => _ScannerPageState();
}

class _ScannerPageState extends State<ScannerPage> {
  SessionData? sesion;
  bool cargando = true;
  bool mostrandoGuardado = false;
  bool modoHorizontalExperimental = false;
  int docenteId = 0;

  int? parcial;
  Materia? materiaSeleccionada;
  GrupoDocente? grupoSeleccionado;

  int capturados = 0;
  String ultimoCodigo = '';
  List<RegistroAsistencia> registrosSesion = [];

  String grupoSesion = '';
  String turnoSesion = '';
  String modalidadSesion = '';
  String plantelSesion = '';
  String horaSesion = '';
  String materiaSesion = '';

  EstadoEscaneo estado = EstadoEscaneo.ninguno;
  String mensaje = '';
  String detalleOverlay = '';

  Timer? overlayTimer;
  Timer? cooldown;
  bool puedeEscanear = true;
  bool procesandoEscaneo = false;
  bool operacionManual = false;

  static const Duration tiempoCooldownEscaneo = Duration(milliseconds: 1200);

  Color bordeFeedbackColor = Colors.transparent;

  final MobileScannerController scannerController = MobileScannerController(
    detectionSpeed: DetectionSpeed.normal,
    facing: CameraFacing.back,
  );

  @override
  void initState() {
    super.initState();
    _configurarOrientacion();
    initSesion();
  }

  Future<void> _configurarOrientacion() async {
    final experimental = await LocalStorage.obtenerModoHorizontalExperimental();

    if (experimental) {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
      ]);
    }

    if (!mounted) return;

    setState(() {
      modoHorizontalExperimental = experimental;
    });
  }

  Future<void> marcarAsistenciaATodos() async {
    if (procesandoEscaneo || operacionManual) return;
    operacionManual = true;
    try {
      await _marcarAsistenciaATodosInterno();
    } finally {
      operacionManual = false;
    }
  }

  Future<void> _marcarAsistenciaATodosInterno() async {
  if (sesion == null || parcial == null) return;

  String plantelReferencia;
  String semestreReferencia;
  String grupoReferencia;
  String turnoReferencia;
  String modalidadReferencia;

  final asignacion = grupoSeleccionado;
  if (asignacion != null) {
    plantelReferencia = _plantelDeGrupo(asignacion);
    semestreReferencia = asignacion.semestre;
    grupoReferencia = asignacion.grupo;
    turnoReferencia = _turnoDeGrupo(asignacion);
    modalidadReferencia = _modalidadDeGrupo(asignacion);
  } else if (registrosSesion.isNotEmpty) {
    final referencia = registrosSesion.first;

    plantelReferencia = referencia.plantel;
    semestreReferencia = referencia.semestre;
    grupoReferencia = referencia.grupo;
    turnoReferencia = referencia.turno;
    modalidadReferencia = referencia.modalidad;
  } else {
    final grupoSeleccionado = await seleccionarGrupoParaAsistenciaMasiva();

    if (grupoSeleccionado == null) return;

    plantelReferencia = (grupoSeleccionado['plantel'] ?? '').toString();
    semestreReferencia = (grupoSeleccionado['semestre'] ?? '').toString();
    grupoReferencia = (grupoSeleccionado['grupo'] ?? '').toString();
    turnoReferencia = (grupoSeleccionado['turno'] ?? '').toString();
    modalidadReferencia = (grupoSeleccionado['modalidad'] ?? '').toString();

    setState(() {
      plantelSesion = plantelReferencia;
      grupoSesion = TurnoHelper.grupoCompleto(
        semestre: semestreReferencia,
        grupo: grupoReferencia,
      );
      turnoSesion = TurnoHelper.nombreTurno(turnoReferencia);
      modalidadSesion = TurnoHelper.nombreModalidad(modalidadReferencia);
    });
  }

  final alumnos = await LocalStorage.obtenerAlumnosBasePorGrupo(
    docenteId: docenteId,
    plantel: plantelReferencia,
    semestre: semestreReferencia,
    grupo: grupoReferencia,
    turno: turnoReferencia,
    modalidad: modalidadReferencia,
    materiaClave: asignacion?.materiaClave,
  );

  if (!mounted) return;

  if (alumnos.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('No hay alumnos conocidos para este grupo.'),
      ),
    );
    return;
  }

  final registrados = registrosSesion.map((r) => r.curp).toSet();

  final pendientes = alumnos.where((a) {
    final curp = (a['curp'] ?? '').toString();
    return curp.isNotEmpty && registrados.add(curp);
  }).toList();

  if (pendientes.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Todos los alumnos conocidos ya están registrados.'),
      ),
    );
    return;
  }

  final confirmar = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
      ),
      title: const Text(
        'Marcar asistencia a todos',
        style: TextStyle(
          fontWeight: FontWeight.bold,
          color: Color(0xFF01152E),
        ),
      ),
      content: Text(
        'Se registrará asistencia para ${pendientes.length} alumnos '
        'que aún no están en esta sesión.\n\n'
        '¿Deseas continuar?',
        style: const TextStyle(
          color: Color(0xFF5B6573),
          fontSize: 15,
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          style: _secondaryDialogButtonStyle(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          style: _primaryDialogButtonStyle(),
          child: const Text('Continuar'),
        ),
      ],
    ),
  );

  if (confirmar != true) return;

  final ahora = DateTime.now();
  final nuevos = <RegistroAsistencia>[];

  for (final alumno in pendientes) {
    final registro = RegistroAsistencia(
      idRegistro:
          '${DateTime.now().microsecondsSinceEpoch}_${alumno['curp']}',
      sessionId: sesion!.sessionId,
      plantel: (alumno['plantel'] ?? '').toString(),
      nombre: (alumno['nombre'] ?? '').toString(),
      matricula: (alumno['matricula'] ?? '').toString(),
      semestre: (alumno['semestre'] ?? '').toString(),
      grupo: (alumno['grupo'] ?? '').toString(),
      turno: (alumno['turno'] ?? '').toString(),
      modalidad: (alumno['modalidad'] ?? '').toString(),
      curp: (alumno['curp'] ?? '').toString(),
      materiaClave: sesion!.materiaClave,
      materiaNombre: sesion!.materiaNombre,
      tipoRegistro: 'asistencia',
      fechaClase: UtilsFechas.fechaClase(widget.fechaClase),
      fechaHoraEscaneo: UtilsFechas.fechaHora(ahora),
      codigo: 'ASISTENCIA_MANUAL_TODOS',
      parcial: parcial!,
      docenteId: docenteId,
      grupoDocenteId: sesion?.grupoDocenteId ?? 0,
    );

    await LocalStorage.guardarRegistro(registro);
    nuevos.add(registro);
  }

  final actualizados = await LocalStorage.obtenerRegistrosPorSesion(
    sesion!.sessionId,
    docenteId: docenteId,
  );

  if (!mounted) return;

  setState(() {
    registrosSesion = actualizados.reversed.toList();
    capturados = registrosSesion.length;
  });

  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        'Se registraron ${nuevos.length} asistencias.',
      ),
    ),
  );
}

  Future<void> _alternarModoHorizontalExperimental() async {
    final nuevoValor = !modoHorizontalExperimental;

    await LocalStorage.guardarModoHorizontalExperimental(nuevoValor);

    if (nuevoValor) {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
      ]);
    }

    if (!mounted) return;

    setState(() {
      modoHorizontalExperimental = nuevoValor;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          nuevoValor
              ? 'Vista horizontal experimental activada'
              : 'Vista horizontal desactivada',
        ),
      ),
    );
  }

  @override
  void dispose() {
    overlayTimer?.cancel();
    cooldown?.cancel();
    scannerController.dispose();

    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);

    super.dispose();
  }

  Widget _headerChip(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFE3C076),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Color(0xFF01152E),
          fontWeight: FontWeight.bold,
          fontSize: 12,
        ),
      ),
    );
  }

  ButtonStyle _secondaryDialogButtonStyle() {
    return FilledButton.styleFrom(
      backgroundColor: const Color(0xFF01152E),
      foregroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      minimumSize: const Size(110, 48),
      textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
    );
  }

  ButtonStyle _primaryDialogButtonStyle() {
    return FilledButton.styleFrom(
      backgroundColor: const Color(0xFFE3C076),
      foregroundColor: const Color(0xFF01152E),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      minimumSize: const Size(110, 48),
      textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
    );
  }

  bool _grupoValido(GrupoDocente g) => g.id != null &&
      GrupoAcademicoCatalogo.turnos(g.plantel, g.modalidad).contains(g.turno);

  Materia _materiaDeGrupo(GrupoDocente g) => Materia(
    clave: g.materiaClave, nombre: g.materiaNombre, semestre: g.semestre, plan: g.plan,
  );

  String _plantelDeGrupo(GrupoDocente g) => 'Plantel ${g.plantel}';
  String _turnoDeGrupo(GrupoDocente g) =>
      g.turno == 'Matutino' ? '1' : g.turno == 'Vespertino' ? '2' : '4';
  String _modalidadDeGrupo(GrupoDocente g) =>
      g.modalidad == GrupoAcademicoCatalogo.escolarizado ? 'E' : 'S';

  bool _mismaAsignacionAcademica(GrupoDocente a, GrupoDocente b) =>
      a.plantel == b.plantel && a.semestre == b.semestre && a.grupo == b.grupo &&
      a.turno == b.turno && a.modalidad == b.modalidad;

  void _mostrarContextoGrupo(GrupoDocente g) {
    grupoSesion = '${g.semestre}° ${g.grupo}';
    plantelSesion = _plantelDeGrupo(g);
    turnoSesion = g.turno;
    modalidadSesion = g.modalidad;
  }

  Future<GrupoDocente?> seleccionarGrupoSesion(List<GrupoDocente> grupos, {bool cambiarMateria = false}) async {
    if (!mounted || grupos.isEmpty) return null;
    return showModalBottomSheet<GrupoDocente>(
      context: context, isScrollControlled: true, useSafeArea: true, showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => FractionallySizedBox(heightFactor: 0.82,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 14), child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(cambiarMateria ? 'Cambiar materia' : '¿A qué grupo pasarás asistencia?',
                style: const TextStyle(fontSize: 20, color: Color(0xFF01152E), fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Text(cambiarMateria ? 'Selecciona otra materia del mismo grupo.' : 'Elige la asignación que corresponde a esta clase.',
                style: const TextStyle(color: Color(0xFF5B6573), fontSize: 14)),
            ],
          )),
          Expanded(child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
            itemCount: grupos.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (_, i) {
              final g = grupos[i];
              return Card(
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16),
                  side: const BorderSide(color: Color(0xFFE1E5EB))),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => Navigator.of(ctx).pop(g),
                  child: Padding(padding: const EdgeInsets.all(14), child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center, children: [
                      Container(width: 62, height: 56, alignment: Alignment.center,
                        decoration: BoxDecoration(color: const Color(0xFF01152E), borderRadius: BorderRadius.circular(12)),
                        child: Padding(padding: const EdgeInsets.all(5), child: FittedBox(fit: BoxFit.scaleDown,
                          child: Text('${g.semestre}° ${g.grupo}', style: const TextStyle(color: Color(0xFFE3C076), fontSize: 18, fontWeight: FontWeight.bold)))),
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Plantel ${g.plantel}', style: const TextStyle(color: Color(0xFF01152E), fontWeight: FontWeight.w800, fontSize: 15)),
                        const SizedBox(height: 4),
                        Text(g.materiaNombre, style: const TextStyle(color: Color(0xFF01152E), fontWeight: FontWeight.w600, fontSize: 14)),
                        const SizedBox(height: 4),
                        Text('${g.turno} · ${g.modalidad}', style: const TextStyle(color: Color(0xFF5B6573), fontSize: 12)),
                      ])),
                      const Icon(Icons.chevron_right, color: Color(0xFF5B6573)),
                    ],
                  )),
                ),
              );
            },
          )),
        ]),
      ),
    );
  }

  Future<Materia?> _materiaDesdeSesion(SessionData sesionActual) async {
    final materias = await LocalStorage.obtenerMateriasParaEscaner(docenteId);

    for (final materia in materias) {
      if (materia.clave == sesionActual.materiaClave) {
        return materia;
      }
    }

    return Materia(
      clave: sesionActual.materiaClave,
      nombre: sesionActual.materiaNombre,
      semestre: '',
      plan: '',
    );
  }

  Future<Materia?> seleccionarMateriaSesion() async {
    final materias = await LocalStorage.obtenerMateriasParaEscaner(docenteId);

    if (!mounted) return null;

    if (materias.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Primero configura tus grupos'),
        ),
      );
      Navigator.of(context).pop();
      return null;
    }

    return showModalBottomSheet<Materia>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: FractionallySizedBox(
            heightFactor: 0.85,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE5E7EB),
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    '¿A qué materia pertenece esta sesión?',
                    style: TextStyle(
                      color: Color(0xFF01152E),
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Selecciona una de tus materias configuradas.',
                    style: TextStyle(color: Color(0xFF5B6573), fontSize: 14),
                  ),
                  const SizedBox(height: 14),
                  Expanded(
                    child: ListView.separated(
                      itemCount: materias.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, index) {
                        final materia = materias[index];

                        return Card(
                          child: ListTile(
                            leading: const CircleAvatar(
                              backgroundColor: Color(0xFFFFF8E8),
                              child: Icon(
                                Icons.menu_book,
                                color: Color(0xFF01152E),
                              ),
                            ),
                            title: Text(
                              materia.nombre,
                              style: const TextStyle(
                                color: Color(0xFF01152E),
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            subtitle: Text(
                              '${materia.semestre}° semestre · Plan ${materia.plan}',
                              style: const TextStyle(color: Color(0xFF5B6573)),
                            ),
                            onTap: () => Navigator.of(sheetContext).pop(materia),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<int?> seleccionarParcialSesion() async {
    if (!mounted) return null;

    return showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: FractionallySizedBox(
            heightFactor: 0.85,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE5E7EB),
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    '¿A qué parcial pertenece esta sesión?',
                    style: TextStyle(
                      color: Color(0xFF01152E),
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Selecciona el parcial que corresponde a esta clase.',
                    style: TextStyle(color: Color(0xFF5B6573), fontSize: 14),
                  ),
                  const SizedBox(height: 14),
                  Expanded(
                    child: ListView.separated(
                      itemCount: 5,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, index) {
                        final numero = index + 1;

                        return Card(
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: const Color(0xFFFFF8E8),
                              child: Text(
                                '$numero',
                                style: const TextStyle(
                                  color: Color(0xFF01152E),
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            title: Text(
                              'Parcial $numero',
                              style: const TextStyle(
                                color: Color(0xFF01152E),
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            trailing: parcial == numero
                                ? const Icon(
                                    Icons.check_circle,
                                    color: Color(0xFFE3C076),
                                  )
                                : null,
                            onTap: () => Navigator.of(sheetContext).pop(numero),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

Future<void> _crearNuevaSesion() async {
  final nueva = crearSesion(
    tipoRegistro: widget.tipoRegistro,
    fechaClase: widget.fechaClase,
    parcial: parcial ?? 1,
    materia: materiaSeleccionada!,
  );

  await LocalStorage.guardarSesion(nueva);
  await LocalStorage.guardarUltimoCodigo('', docenteId: docenteId);

  if (!mounted) return;

  setState(() {
    sesion = nueva;
    ultimoCodigo = '';
    capturados = 0;
    registrosSesion = [];
    _mostrarContextoGrupo(grupoSeleccionado!);
    horaSesion = _obtenerHoraSesion(nueva.fechaCreacion);
    materiaSesion = nueva.materiaNombre;
    cargando = false;
  });
}

Future<void> initSesion() async {
  try {
    docenteId = await AuthService.obtenerDocenteIdInt();
    if (docenteId <= 0) {
      if (mounted) Navigator.of(context).pop();
      return;
    }
    final gruposDocente = (await LocalStorage.obtenerGruposDocente(docenteId)).where(_grupoValido).toList();
    final sesionGuardada = await LocalStorage.obtenerSesion(docenteId: docenteId);
    GrupoDocente? grupoAnterior;
    if (sesionGuardada != null && sesionGuardada.grupoDocenteId > 0) {
      for (final g in gruposDocente) {
        if (g.id == sesionGuardada.grupoDocenteId && g.materiaClave == sesionGuardada.materiaClave) {
          grupoAnterior = g;
          break;
        }
      }
    }

    if (sesionGuardada != null) {
      final lista = await LocalStorage.obtenerRegistrosPorSesion(
        sesionGuardada.sessionId,
        docenteId: docenteId,
      );

      // Si la sesión existe pero no tiene registros, se elimina y no se pregunta.
      if (lista.isEmpty) {
        await LocalStorage.eliminarSesionPorId(sesionGuardada.sessionId);
        await LocalStorage.guardarUltimoCodigo('', docenteId: docenteId);
      } else {
        final fechaActual = UtilsFechas.fechaClase(widget.fechaClase);
        final esMismoDia = sesionGuardada.fechaClase == fechaActual;

        // Solo se ofrece continuar una sesión si pertenece al mismo día.
        // Si es de un día anterior, se conserva en el historial y se crea
        // directamente una sesión nueva.
        if (esMismoDia && grupoAnterior != null) {
          final grupoContinuacion = grupoAnterior;
          final ultimo = await LocalStorage.obtenerUltimoCodigo(docenteId: docenteId);
          final primero = lista.first;

          grupoSesion = TurnoHelper.grupoCompleto(
            semestre: primero.semestre,
            grupo: primero.grupo,
          );

          turnoSesion = TurnoHelper.nombreTurno(primero.turno);
          modalidadSesion = TurnoHelper.nombreModalidad(primero.modalidad);
          plantelSesion = primero.plantel;

          if (!mounted) return;

          final decision = await dialogoSesion(grupoContinuacion);

          if (!mounted) return;

          if (decision == 'continuar') {
            final listaInvertida = lista.reversed.toList();
            final materia = await _materiaDesdeSesion(sesionGuardada);

            if (!mounted) return;

            setState(() {
              sesion = sesionGuardada;
              grupoSeleccionado = grupoContinuacion;
              parcial = sesionGuardada.parcial;
              materiaSeleccionada = materia;
              ultimoCodigo = ultimo;
              capturados = lista.length;
              registrosSesion = listaInvertida;

              grupoSesion = TurnoHelper.grupoCompleto(
                semestre: primero.semestre,
                grupo: primero.grupo,
              );

              turnoSesion = TurnoHelper.nombreTurno(primero.turno);
              modalidadSesion = TurnoHelper.nombreModalidad(primero.modalidad);
              plantelSesion = primero.plantel;
              horaSesion = _obtenerHoraSesion(sesionGuardada.fechaCreacion);
              materiaSesion = sesionGuardada.materiaNombre;
              _mostrarContextoGrupo(grupoContinuacion);
              cargando = false;
            });

            return;
          }
        }
      }
    }

    if (!mounted) return;
    if (gruposDocente.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Configura al menos un grupo con un turno válido en Mis grupos.'),
      ));
      Navigator.of(context).pop();
      return;
    }
    // Una sola asignación puede seleccionarse automáticamente; dos grupos
    // de la misma materia siempre se muestran como opciones independientes.
    final elegido = gruposDocente.length == 1 ? gruposDocente.first
        : await seleccionarGrupoSesion(gruposDocente);
    if (!mounted) return;
    if (elegido == null) {
      Navigator.of(context).pop();
      return;
    }
    grupoSeleccionado = elegido;
    materiaSeleccionada = _materiaDeGrupo(elegido);
    materiaSesion = elegido.materiaNombre;

    final parcialElegido = await seleccionarParcialSesion();

    if (parcialElegido == null) {
      if (!mounted) return;
      Navigator.of(context).pop();
      return;
    }

    parcial = parcialElegido;

    await _crearNuevaSesion();
  } catch (_) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('No fue posible iniciar la sesión')),
    );

    Navigator.of(context).pop();
  }
}

Future<void> cambiarMateriaSesion() async {
    if (procesandoEscaneo || operacionManual) return;
    operacionManual = true;
    try {
      await _cambiarMateriaSesionInterno();
    } finally {
      operacionManual = false;
    }
  }

  Future<void> _cambiarMateriaSesionInterno() async {
  if (sesion == null) return;

  GrupoDocente? nuevoGrupo;
  Materia? nuevaMateria;
  final actual = grupoSeleccionado;
  if (actual != null) {
    final opciones = (await LocalStorage.obtenerGruposDocente(docenteId))
        .where((g) => _grupoValido(g) && _mismaAsignacionAcademica(g, actual) && g.id != actual.id).toList();
    if (!mounted) return;
    if (opciones.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No tienes otra materia configurada para este grupo.')));
      return;
    }
    nuevoGrupo = await seleccionarGrupoSesion(opciones, cambiarMateria: true);
    if (nuevoGrupo != null) nuevaMateria = _materiaDeGrupo(nuevoGrupo);
  } else {
    nuevaMateria = await seleccionarMateriaSesion();
  }
  final materiaElegida = nuevaMateria;
  if (materiaElegida == null) return;

  if (materiaElegida.clave == sesion!.materiaClave) return;

  if (!mounted) return;

  if (registrosSesion.isNotEmpty) {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
        ),
        title: const Text(
          'Cambiar materia',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: Color(0xFF01152E),
          ),
        ),
        content: const Text(
          'Esta sesión ya tiene registros. Si cambias la materia, todos los '
          'registros de esta sesión se actualizarán a la nueva materia.',
          style: TextStyle(color: Color(0xFF5B6573), fontSize: 15),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            style: _secondaryDialogButtonStyle(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: _primaryDialogButtonStyle(),
            child: const Text('Continuar'),
          ),
        ],
      ),
    );

    if (confirmar != true) return;
  }

  final sesionActual = sesion!;

  final sesionActualizada = SessionData(
    sessionId: sesionActual.sessionId,
    fechaCreacion: sesionActual.fechaCreacion,
    activa: sesionActual.activa,
    tipoRegistro: sesionActual.tipoRegistro,
    fechaClase: sesionActual.fechaClase,
    parcial: sesionActual.parcial,
    materiaClave: materiaElegida.clave,
    materiaNombre: materiaElegida.nombre,
    docenteId: docenteId,
    grupoDocenteId: nuevoGrupo?.id ?? sesionActual.grupoDocenteId,
  );

  await LocalStorage.actualizarMateriaSesionYRegistros(
    sessionId: sesionActual.sessionId,
    materiaClave: materiaElegida.clave,
    materiaNombre: materiaElegida.nombre,
    docenteId: docenteId,
    grupoDocenteId: sesionActualizada.grupoDocenteId,
  );

  final registrosActualizados = await LocalStorage.obtenerRegistrosPorSesion(
    sesionActual.sessionId,
    docenteId: docenteId,
  );

  if (!mounted) return;

  setState(() {
    sesion = sesionActualizada;
    if (nuevoGrupo != null) grupoSeleccionado = nuevoGrupo;
    materiaSeleccionada = materiaElegida;
    materiaSesion = materiaElegida.nombre;
    registrosSesion = registrosActualizados.reversed.toList();
    capturados = registrosSesion.length;
  });

  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text('Materia cambiada a ${materiaElegida.nombre}')),
  );
}

  Future<void> cambiarParcialSesion() async {
    if (procesandoEscaneo || operacionManual) return;
    operacionManual = true;
    try {
      await _cambiarParcialSesionInterno();
    } finally {
      operacionManual = false;
    }
  }

  Future<void> _cambiarParcialSesionInterno() async {
    if (sesion == null) return;

    materiaSeleccionada ??= await _materiaDesdeSesion(sesion!);

    if (!mounted) return;

    if (registrosSesion.isNotEmpty) {
      final confirmar = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          title: const Text(
            'Cambiar parcial',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: Color(0xFF01152E),
            ),
          ),
          content: const Text(
            'Esta sesión ya tiene registros. Si cambias el parcial, todos los '
            'registros de esta sesión se actualizarán al nuevo parcial.',
            style: TextStyle(color: Color(0xFF5B6573), fontSize: 15),
          ),
          actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              style: _secondaryDialogButtonStyle(),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: _primaryDialogButtonStyle(),
              child: const Text('Continuar'),
            ),
          ],
        ),
      );

      if (confirmar != true) return;
    }

    final nuevoParcial = await seleccionarParcialSesion();

    if (nuevoParcial == null || nuevoParcial == parcial) return;

    final sesionActual = sesion!;

    final sesionActualizada = SessionData(
      sessionId: sesionActual.sessionId,
      fechaCreacion: sesionActual.fechaCreacion,
      activa: sesionActual.activa,
      tipoRegistro: sesionActual.tipoRegistro,
      fechaClase: sesionActual.fechaClase,
      parcial: nuevoParcial,
      materiaClave: sesionActual.materiaClave,
      materiaNombre: sesionActual.materiaNombre,
      docenteId: docenteId,
      grupoDocenteId: sesionActual.grupoDocenteId,
    );

    await LocalStorage.actualizarParcialSesionYRegistros(
      sessionId: sesionActual.sessionId,
      parcial: nuevoParcial,
    );

    final registrosActualizados = await LocalStorage.obtenerRegistrosPorSesion(
      sesionActual.sessionId,
      docenteId: docenteId,
    );

    if (!mounted) return;

    setState(() {
      parcial = nuevoParcial;
      sesion = sesionActualizada;
      registrosSesion = registrosActualizados.reversed.toList();
      capturados = registrosSesion.length;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Parcial cambiado a $nuevoParcial')),
    );
  }

  Future<String?> dialogoSesion(GrupoDocente grupo) {
    const azul = Color(0xFF01152E);
    const dorado = Color(0xFFE3C076);
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
        title: const Text(
          '¿Continuar sesión?',
          textAlign: TextAlign.center,
          style: TextStyle(fontWeight: FontWeight.bold, color: azul, fontSize: 21),
        ),
        contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
              decoration: BoxDecoration(
                color: azul,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.groups_rounded, color: dorado, size: 30),
                  const SizedBox(height: 8),
                  Text(
                    '${grupo.semestre}° ${grupo.grupo}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: dorado, fontSize: 30, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    grupo.materiaNombre,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Plantel ${grupo.plantel} · ${grupo.turno}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ],
              ),
            ),
          ],
        ),
        actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        actions: [
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop('nueva'),
                  style: FilledButton.styleFrom(
                    backgroundColor: azul,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    minimumSize: const Size(0, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
                  ),
                  child: const Text('Nueva sesión', textAlign: TextAlign.center),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop('continuar'),
                  style: FilledButton.styleFrom(
                    backgroundColor: dorado,
                    foregroundColor: azul,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    minimumSize: const Size(0, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
                  ),
                  child: const Text('Continuar', textAlign: TextAlign.center),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<bool> confirmarSalida() async {
    final asignacion = grupoSeleccionado;
    final grupo = asignacion == null
        ? grupoSesion
        : '${asignacion.semestre}° ${asignacion.grupo}';
    final materia = asignacion?.materiaNombre ?? sesion?.materiaNombre ?? materiaSesion;
    final total = registrosSesion.length;
    final resumen = total == 1 ? '1 registro' : '$total registros';

    final salir = await mostrarDialogoConfirmacion(
      context,
      titulo: 'Guardar sesión',
      principal: grupo.isEmpty ? 'Sesión de clase' : grupo,
      secundario: materia.isEmpty ? null : materia,
      detalle: resumen,
      aviso: 'Se cerrará la pantalla de captura.',
      accion: 'Guardar',
      icono: Icons.save_outlined,
    );

    return salir ?? false;
  }

  Future<void> intentarSalir() async {
    if (procesandoEscaneo || operacionManual) return;
    operacionManual = true;
    try {
      await _intentarSalirInterno();
    } finally {
      operacionManual = false;
    }
  }

  Future<void> _intentarSalirInterno() async {
  // Si no hay registros, salir directamente sin preguntar.
  if (registrosSesion.isEmpty) {
    if (sesion != null) {
      await LocalStorage.eliminarSesionPorId(sesion!.sessionId);
      await LocalStorage.guardarUltimoCodigo('', docenteId: docenteId);
    }

    if (!mounted) return;

    Navigator.of(context).pop();
    return;
  }

  final salir = await confirmarSalida();

  if (!mounted) return;

  if (salir) {
    setState(() {
      mostrandoGuardado = true;
    });

    await Future.delayed(const Duration(milliseconds: 1700));

    if (!mounted) return;

    Navigator.of(context).pop();
  }
}

  SessionData crearSesion({
    required String tipoRegistro,
    required DateTime fechaClase,
    required int parcial,
    required Materia materia,
  }) {
    final now = DateTime.now();

    return SessionData(
      sessionId:
          '${tipoRegistro}_${docenteId}_g${grupoSeleccionado!.id}_p${parcial}_${now.microsecondsSinceEpoch}',
      fechaCreacion: UtilsFechas.fechaHora(now),
      activa: true,
      tipoRegistro: tipoRegistro,
      fechaClase: UtilsFechas.fechaClase(fechaClase),
      parcial: parcial,
      materiaClave: materia.clave,
      materiaNombre: materia.nombre,
      docenteId: docenteId,
      grupoDocenteId: grupoSeleccionado!.id!,
    );
  }

  String generarIdRegistro() {
    return '${docenteId}_${DateTime.now().microsecondsSinceEpoch}';
  }

  String _obtenerHoraSesion(String fechaCreacion) {
    try {
      final dt = DateFormat('yyyy-MM-dd HH:mm:ss').parse(fechaCreacion);
      return DateFormat('HH:mm').format(dt);
    } catch (_) {
      if (fechaCreacion.length >= 16) {
        return fechaCreacion.substring(11, 16);
      }
      return '';
    }
  }

  void mostrarOverlay(
    EstadoEscaneo nuevoEstado,
    String nuevoMensaje, {
    String detalle = '',
  }) {
    overlayTimer?.cancel();

    if (!mounted) return;

    setState(() {
      estado = nuevoEstado;
      mensaje = nuevoMensaje;
      detalleOverlay = detalle;
    });

    overlayTimer = Timer(const Duration(milliseconds: 1500), () {
      if (!mounted) return;

      setState(() {
        estado = EstadoEscaneo.ninguno;
        mensaje = '';
        detalleOverlay = '';
      });
    });
  }

  void activarBordeFeedback(Color color) {
    if (!mounted) return;

    setState(() {
      bordeFeedbackColor = color;
    });

    Future.delayed(const Duration(milliseconds: 450), () {
      if (!mounted) return;

      setState(() {
        bordeFeedbackColor = Colors.transparent;
      });
    });
  }

  Future<void> eliminarRegistroSesion(RegistroAsistencia registro) async {
    final messenger = ScaffoldMessenger.of(context);

    final confirmacion = await mostrarDialogoEliminacion(context,
      titulo: 'Eliminar registro', principal: registro.nombre,
      secundario: registro.materiaNombre, aviso: 'Se eliminará el registro de esta sesión.',
      escribirEliminar: false);

    if (!mounted || confirmacion != true) return;

    await LocalStorage.eliminarRegistroPorId(registro.idRegistro, docenteId: docenteId);

    if (!mounted) return;

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;

      setState(() {
        registrosSesion.removeWhere((r) => r.idRegistro == registro.idRegistro);
        capturados = registrosSesion.length;
        ultimoCodigo = registrosSesion.isNotEmpty
            ? registrosSesion.first.codigo
            : '';

        if (registrosSesion.isNotEmpty) {
          final ref = registrosSesion.first;
          grupoSesion = TurnoHelper.grupoCompleto(
            semestre: ref.semestre,
            grupo: ref.grupo,
          );
          turnoSesion = TurnoHelper.nombreTurno(ref.turno);
          modalidadSesion = TurnoHelper.nombreModalidad(ref.modalidad);
          plantelSesion = ref.plantel;
        } else if (grupoSeleccionado != null) {
          _mostrarContextoGrupo(grupoSeleccionado!);
        } else {
          grupoSesion = '';
          turnoSesion = '';
          modalidadSesion = '';
          plantelSesion = '';
        }
      });

      await LocalStorage.guardarUltimoCodigo(ultimoCodigo, docenteId: docenteId);

      if (!mounted) return;

      messenger.showSnackBar(
        const SnackBar(content: Text('Registro eliminado')),
      );
    });
  }

  Future<Map<String, dynamic>?> seleccionarGrupoParaAsistenciaMasiva() async {
    final grupos = await LocalStorage.obtenerGruposConocidos(docenteId: docenteId);

    if (!mounted) return null;

    if (grupos.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No hay grupos conocidos. Escanea al menos un alumno primero.',
          ),
        ),
      );
      return null;
    }

    return showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: FractionallySizedBox(
            heightFactor: 0.85,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE5E7EB),
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Selecciona el grupo',
                    style: TextStyle(
                      color: Color(0xFF01152E),
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Elige el grupo al que se le registrará asistencia.',
                    style: TextStyle(color: Color(0xFF5B6573), fontSize: 14),
                  ),
                  const SizedBox(height: 14),
                  Expanded(
                    child: ListView.separated(
                      itemCount: grupos.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, index) {
                        final g = grupos[index];

                        final plantel = (g['plantel'] ?? '').toString();
                        final semestre = (g['semestre'] ?? '').toString();
                        final grupo = (g['grupo'] ?? '').toString();
                        final turno = (g['turno'] ?? '').toString();
                        final modalidad = (g['modalidad'] ?? '').toString();

                        return Card(
                          child: ListTile(
                            leading: const CircleAvatar(
                              backgroundColor: Color(0xFFFFF8E8),
                              child: Icon(
                                Icons.groups,
                                color: Color(0xFF01152E),
                              ),
                            ),
                            title: Text(
                              TurnoHelper.grupoCompleto(
                                semestre: semestre,
                                grupo: grupo,
                              ),
                              style: const TextStyle(
                                color: Color(0xFF01152E),
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            subtitle: Text(
                              '$plantel · ${TurnoHelper.nombreTurno(turno)} · '
                              '${TurnoHelper.nombreModalidad(modalidad)}',
                              style: const TextStyle(color: Color(0xFF5B6573)),
                            ),
                            onTap: () => Navigator.of(sheetContext).pop(g),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> procesar(String codigo) async {
    if (!mounted || ModalRoute.of(context)?.isCurrent != true ||
        !puedeEscanear ||
        procesandoEscaneo ||
        operacionManual ||
        sesion == null ||
        parcial == null) {
      return;
    }
    puedeEscanear = false;
    procesandoEscaneo = true;
    cooldown?.cancel();
    final inicioEscaneo = DateTime.now();
    try {
      await _procesarCodigo(codigo);
    } catch (_) {
      if (mounted) {
        activarBordeFeedback(Colors.red);
        mostrarOverlay(EstadoEscaneo.error, 'No fue posible guardar el registro');
      }
    } finally {
      procesandoEscaneo = false;
      if (mounted) {
        final transcurrido = DateTime.now().difference(inicioEscaneo);
        final restante = tiempoCooldownEscaneo - transcurrido;
        cooldown = Timer(restante.isNegative ? Duration.zero : restante, () {
          if (mounted) puedeEscanear = true;
        });
      }
    }
  }

  Future<void> _procesarCodigo(String codigo) async {
    final asignacion = grupoSeleccionado;
    if (asignacion == null || asignacion.id == null) {
      mostrarOverlay(EstadoEscaneo.error, 'Selecciona un grupo antes de escanear');
      return;
    }

    final identidad = parsearQrIdentidad(codigo);
    if (identidad == null) {
      activarBordeFeedback(Colors.red);
      mostrarOverlay(EstadoEscaneo.error, 'QR inválido', detalle: 'Revisa la identidad del alumno');
      await Future.wait([SonidoService.sonidoError(), SonidoService.vibrar()]);
      return;
    }
    final matricula = identidad.identificador;
    final nombre = identidad.nombre;
    final curp = identidad.curp;

    final yaExisteEnSesion = registrosSesion.any((r) => r.curp.trim().toUpperCase() == curp);

    if (yaExisteEnSesion) {
      activarBordeFeedback(Colors.orange);
      mostrarOverlay(EstadoEscaneo.duplicado, 'Alumno ya registrado');
      await Future.wait([SonidoService.sonidoError(), SonidoService.vibrar()]);
      return;
    }

    final ahora = DateTime.now();

    final registro = RegistroAsistencia(
      idRegistro: generarIdRegistro(),
      sessionId: sesion!.sessionId,
      plantel: _plantelDeGrupo(asignacion),
      nombre: nombre,
      matricula: matricula,
      semestre: asignacion.semestre,
      grupo: asignacion.grupo,
      turno: _turnoDeGrupo(asignacion),
      modalidad: _modalidadDeGrupo(asignacion),
      curp: curp,
      materiaClave: sesion!.materiaClave,
      materiaNombre: sesion!.materiaNombre,
      tipoRegistro: widget.tipoRegistro,
      fechaClase: UtilsFechas.fechaClase(widget.fechaClase),
      fechaHoraEscaneo: UtilsFechas.fechaHora(ahora),
      codigo: codigo,
      parcial: parcial!,
      docenteId: docenteId,
      grupoDocenteId: asignacion.id!,
    );

    await LocalStorage.guardarRegistro(registro);
    await LocalStorage.guardarUltimoCodigo(codigo, docenteId: docenteId);

    if (!mounted) return;

    setState(() {
      capturados += 1;
      ultimoCodigo = codigo;
      registrosSesion.insert(0, registro);

      _mostrarContextoGrupo(asignacion);
    });

    activarBordeFeedback(Colors.green);

    mostrarOverlay(EstadoEscaneo.exito, 'Escaneado con éxito', detalle: nombre);

    await Future.wait([SonidoService.sonidoExito(), SonidoService.vibrar()]);
  }

  Widget _bannerSesion() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF01152E), Color(0xFF17325C)],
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
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    plantelSesion.isEmpty ? '—' : plantelSesion,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFFE3C076),
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: cambiarParcialSesion,
                  child: _headerChip('Parcial ${parcial ?? '-'}'),
                ),
              ],
            ),
            const SizedBox(height: 7),
            Text(
              '${grupoSesion.isEmpty ? '—' : grupoSesion} | '
              '${turnoSesion.isEmpty ? '—' : turnoSesion} | '
              '${modalidadSesion.isEmpty ? '—' : modalidadSesion}',
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.2,
              ),
            ),
            const SizedBox(height: 7),
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: cambiarMateriaSesion,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(
                  materiaSesion.isEmpty ? 'Materia: —' : 'Materia: $materiaSesion',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFFE3C076),
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${UtilsFechas.fechaHumana(widget.fechaClase)} - '
                    '${horaSesion.isEmpty ? '—' : horaSesion}',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '$capturados alumnos',
                  style: const TextStyle(
                    color: Color(0xFFE3C076),
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _scannerPanel(String scannerOrientationKey) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: bordeFeedbackColor, width: 6),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Stack(
            fit: StackFit.expand,
            children: [
              MobileScanner(
                key: ValueKey('scanner_$scannerOrientationKey'),
                controller: scannerController,
                onDetect: (capture) async {
                  if (!puedeEscanear) return;
                  if (capture.barcodes.isEmpty) return;

                  final code = capture.barcodes.first.rawValue?.trim();

                  if (code != null && code.isNotEmpty) {
                    await procesar(code);
                  }
                },
              ),
              Positioned(
                top: 12,
                right: 12,
                child: FloatingActionButton.small(
                  heroTag: 'switchCamera_$scannerOrientationKey',
                  backgroundColor: const Color(0xFF01152E),
                  foregroundColor: const Color(0xFFE3C076),
                  onPressed: () async {
                    await scannerController.switchCamera();
                  },
                  child: const Icon(Icons.cameraswitch),
                ),
              ),
              OverlayEstado(
                estado: estado,
                mensaje: mensaje,
                detalle: detalleOverlay,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _listaPanel({
    EdgeInsetsGeometry padding = const EdgeInsets.fromLTRB(16, 10, 16, 10),
  }) {
    return Padding(
      padding: padding,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ListaRegistrosSesion(
          registrosSesion: registrosSesion,
          onEliminar: eliminarRegistroSesion,
        ),
      ),
    );
  }

  Widget _contenidoNormal(String scannerOrientationKey) {
    return Column(
      children: [
        _bannerSesion(),
        Expanded(
          flex: 2,
          child: _scannerPanel(scannerOrientationKey),
        ),
        Expanded(
          flex: 3,
          child: _listaPanel(),
        ),
      ],
    );
  }

  Widget _contenidoTabletHorizontal(String scannerOrientationKey) {
    return Row(
      children: [
        Expanded(
          flex: 1,
          child: Column(
            children: [
              _bannerSesion(),
              Expanded(
                child: _scannerPanel(scannerOrientationKey),
              ),
              const SizedBox(height: 10),
            ],
          ),
        ),
        Expanded(
          flex: 1,
          child: _listaPanel(
            padding: const EdgeInsets.fromLTRB(0, 14, 16, 10),
          ),
        ),
      ],
    );
  }

  Widget _overlayGuardado() {
    if (!mostrandoGuardado) return const SizedBox.shrink();

    final total = registrosSesion.length;
    final resumen = total == 1 ? '1 registro guardado' : '$total registros guardados';
    return Container(
      color: Colors.black.withValues(alpha: 0.35),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(20),
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.0, end: 1.0),
        duration: const Duration(milliseconds: 1600),
        builder: (context, t, _) {
          final entrada = (t / 0.23).clamp(0.0, 1.0).toDouble();
          final escala = 0.72 + 0.28 * Curves.easeOutBack.transform(entrada);
          final sello = ((t - 0.10) / 0.32).clamp(0.0, 1.0).toDouble();
          final destello = ((t - 0.19) / 0.48).clamp(0.0, 1.0).toDouble();
          final texto = ((t - 0.20) / 0.22).clamp(0.0, 1.0).toDouble();
          return Opacity(
            opacity: entrada,
            child: Transform.translate(
              offset: Offset(0, 20 * (1 - entrada)),
              child: Transform.scale(
                scale: escala,
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 300),
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Color(0xFF01152E), Color(0xFF17325C)]),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: const Color(0xFFE3C076).withValues(alpha: 0.55)),
                    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.24), blurRadius: 20, offset: const Offset(0, 8))],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 112, height: 100,
                        child: Stack(alignment: Alignment.center, children: [
                          if (destello > 0 && destello < 1)
                            Opacity(
                              opacity: (1 - destello),
                              child: Container(width: 54 + 46 * destello, height: 54 + 46 * destello,
                                decoration: BoxDecoration(shape: BoxShape.circle,
                                  border: Border.all(color: const Color(0xFFE3C076), width: 2))),
                            ),
                          if (destello > 0 && destello < 1)
                            for (var i = 0; i < 8; i++)
                              Transform.translate(
                                offset: Offset(math.cos(i * math.pi / 4) * (28 + 22 * destello),
                                  math.sin(i * math.pi / 4) * (28 + 17 * destello)),
                                child: Opacity(opacity: 1 - destello,
                                  child: Icon(Icons.auto_awesome, size: 8 + 5 * (1 - destello), color: const Color(0xFFE3C076))),
                              ),
                          Transform.scale(
                            scale: Curves.easeOutBack.transform(sello),
                            child: const CircleAvatar(radius: 29, backgroundColor: Color(0xFFE3C076),
                              child: Icon(Icons.check_rounded, color: Color(0xFF01152E), size: 38)),
                          ),
                        ]),
                      ),
                      Opacity(opacity: texto, child: Transform.translate(
                        offset: Offset(0, 8 * (1 - texto)),
                        child: Column(children: [
                          const Text('Sesión guardada', textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 4),
                          Text(resumen, textAlign: TextAlign.center,
                            style: const TextStyle(color: Color(0xFFD1D9E3), fontSize: 13)),
                        ]),
                      )),
                      const SizedBox(height: 16),
                      ClipRRect(borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(value: ((t - 0.35) / 0.65).clamp(0.0, 1.0).toDouble(),
                          minHeight: 3, backgroundColor: Colors.white12, color: const Color(0xFFE3C076))),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (cargando) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final media = MediaQuery.of(context);
    final size = media.size;

    final esTablet = size.shortestSide >= 600;
    final esHorizontal = size.width > size.height;
    final scannerOrientationKey = esHorizontal ? 'landscape' : 'portrait';

    final usarLayoutTabletHorizontal =
        modoHorizontalExperimental && esTablet && esHorizontal;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        await intentarSalir();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Registro de asistencia'),
          leadingWidth: 120,
          leading: Padding(
            padding: const EdgeInsets.only(left: 6),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: intentarSalir,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.start,
                children: const [
                  Icon(Icons.check, size: 24, color: Color(0xFFE3C076)),
                  SizedBox(width: 6),
                  Text(
                    'Guardar',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFFE3C076),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            IconButton(
              tooltip: 'Marcar asistencia a todos',
              icon: const Icon(
                Icons.group_add,
                color: Color(0xFFE3C076),
              ),
              onPressed: marcarAsistenciaATodos,
            ),
            IconButton(
              tooltip: modoHorizontalExperimental
                  ? 'Desactivar vista horizontal experimental'
                  : 'Activar vista horizontal experimental',
              icon: Icon(
                modoHorizontalExperimental
                    ? Icons.screen_rotation
                    : Icons.stay_current_portrait,
                color: const Color(0xFFE3C076),
              ),
              onPressed: _alternarModoHorizontalExperimental,
            ),
          ],
        ),
        body: Stack(
          children: [
            usarLayoutTabletHorizontal
                ? _contenidoTabletHorizontal(scannerOrientationKey)
                : _contenidoNormal(scannerOrientationKey),
            _overlayGuardado(),
          ],
        ),
      ),
    );
  }
}
