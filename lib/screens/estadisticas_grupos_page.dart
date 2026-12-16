import 'package:flutter/material.dart';
import '../widgets/dialogo_eliminacion.dart';

import '../models/materia.dart';
import '../models/grupo_docente.dart';
import '../services/local_storage.dart';
import '../services/auth_service.dart';
import '../services/materias_service.dart';
import '../services/turno_helper.dart';
import 'detalle_estadisticas_grupo_page.dart';

class EstadisticasGruposPage extends StatefulWidget {
  const EstadisticasGruposPage({super.key});

  @override
  State<EstadisticasGruposPage> createState() =>
      _EstadisticasGruposPageState();
}

class _EstadisticasGruposPageState extends State<EstadisticasGruposPage> {
  bool cargando = true;
  List<_GrupoResumen> grupos = [];
  int docenteId = 0;

  @override
  void initState() {
    super.initState();
    cargarGrupos();
  }

  String _claveGrupo(String plantel, String semestre, String grupo,
      String turno, String modalidad, String materia) =>
      [plantel.replaceFirst(RegExp(r'^Plantel '), ''), semestre, grupo,
        turno == '1' ? 'Matutino' : turno == '2' ? 'Vespertino' : turno == '4' ? 'Sabatino' : turno,
        modalidad == 'E' ? 'Escolarizado' : modalidad == 'S' ? 'Semiescolarizado' : modalidad,
        materia].join('|');

  String _claveConfigurado(GrupoDocente g) => _claveGrupo(g.plantel, g.semestre,
      g.grupo, g.turno, g.modalidad, g.materiaClave);

  Future<void> cargarGrupos() async {
    docenteId = await AuthService.obtenerDocenteIdInt();
    final resultados = await Future.wait([
      LocalStorage.obtenerGruposDetectados(docenteId: docenteId),
      MateriasService.obtenerCatalogo(),
    ]);

    final rows = resultados[0] as List<Map<String, dynamic>>;
    final catalogo = resultados[1] as List<Materia>;
    final materiasPorClave = {
      for (final materia in catalogo) materia.clave: materia,
    };

    final configurados = await LocalStorage.obtenerGruposDocente(docenteId, soloActivos: false);
    final porClave = {for (final g in configurados) _claveConfigurado(g): g};
    final conteos = <int, int>{};
    for (final g in configurados) {
      if (!g.activo || g.id == null) continue;
      final padron = await LocalStorage.obtenerPadronGrupoMateria(
        docenteId: docenteId, grupoDocenteId: g.id!);
      conteos[g.id!] = padron.length;
    }
    final clavesVistas = <String>{};
    final lista = rows.map((row) {
      final materiaClave = (row['materia_clave'] ?? '').toString();
      final materiaCatalogo = materiasPorClave[materiaClave];

      final clave = _claveGrupo('${row['plantel'] ?? ''}', '${row['semestre'] ?? ''}',
        '${row['grupo'] ?? ''}', '${row['turno'] ?? ''}', '${row['modalidad'] ?? ''}', materiaClave);
      clavesVistas.add(clave);
      final configurado = porClave[clave];
      return _GrupoResumen(
        grupoDocenteId: configurado?.id,
        plantel: (row['plantel'] ?? '').toString(),
        semestre: (row['semestre'] ?? '').toString(),
        grupo: (row['grupo'] ?? '').toString(),
        turno: (row['turno'] ?? '').toString(),
        modalidad: (row['modalidad'] ?? '').toString(),
        materiaClave: materiaClave,
        materiaNombre: (row['materia_nombre'] ?? '').toString(),
        materiaPlan: materiaCatalogo?.plan ?? '',
        totalAlumnos: conteos[configurado?.id] ?? (row['total_alumnos'] is int
            ? row['total_alumnos'] as int
            : int.tryParse((row['total_alumnos'] ?? '0').toString()) ?? 0),
      );
    }).toList();
    // El padrón sigue disponible incluso si se borraron todas sus asistencias.
    for (final g in configurados) {
      final total = conteos[g.id] ?? 0;
      if (!g.activo || total == 0 || !clavesVistas.add(_claveConfigurado(g))) continue;
      lista.add(_GrupoResumen(grupoDocenteId: g.id, plantel: 'Plantel ${g.plantel}',
        semestre: g.semestre, grupo: g.grupo,
        turno: g.turno == 'Matutino' ? '1' : g.turno == 'Vespertino' ? '2' : '4',
        modalidad: g.modalidad == 'Escolarizado' ? 'E' : 'S',
        materiaClave: g.materiaClave, materiaNombre: g.materiaNombre,
        materiaPlan: g.plan, totalAlumnos: total));
    }
    lista.sort((a, b) {
      final comparacion = a.plantel.compareTo(b.plantel);
      if (comparacion != 0) return comparacion;
      final semestre = a.semestre.compareTo(b.semestre);
      if (semestre != 0) return semestre;
      final grupo = a.grupo.compareTo(b.grupo);
      return grupo != 0 ? grupo : a.materiaNombre.compareTo(b.materiaNombre);
    });

    if (!mounted) return;

    setState(() {
      grupos = lista;
      cargando = false;
    });
  }

  Future<void> mostrarAccionesGrupo(_GrupoResumen g) async {
    final opcion = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        final detalleMateria = g.materiaPlan.isEmpty
            ? g.materiaNombre
            : '${g.materiaNombre} · Plan ${g.materiaPlan}';

        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.edit, color: Color(0xFF01152E)),
                title: const Text(
                  'Cambiar materia',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(detalleMateria),
                onTap: () => Navigator.of(sheetContext).pop('materia'),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.delete_outline, color: Colors.red),
                title: const Text(
                  'Eliminar grupo',
                  style: TextStyle(
                    color: Colors.red,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                onTap: () => Navigator.of(sheetContext).pop('eliminar'),
              ),
            ],
          ),
        );
      },
    );

    if (!mounted || opcion == null) return;

    if (opcion == 'materia') {
      await cambiarMateriaGrupo(g);
      return;
    }

    if (opcion == 'eliminar') {
      await eliminarGrupo(g);
    }
  }

  Future<Materia?> seleccionarNuevaMateria(_GrupoResumen g) async {
    final catalogo = await MateriasService.obtenerCatalogo();
    if (!mounted) return null;

    var materias = catalogo
        .where((materia) => materia.semestre.trim() == g.semestre.trim())
        .toList();

    // Si por algún dato heredado no hubiera coincidencias de semestre,
    // se muestra el catálogo completo para no bloquear la corrección.
    if (materias.isEmpty) {
      materias = List<Materia>.from(catalogo);
    }

    materias.sort((a, b) {
      final cmpPlan = a.plan.compareTo(b.plan);
      if (cmpPlan != 0) return cmpPlan;

      final cmpNombre = a.nombre.compareTo(b.nombre);
      if (cmpNombre != 0) return cmpNombre;

      return a.clave.compareTo(b.clave);
    });

    return showModalBottomSheet<Materia>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _SelectorMateriaGrupo(
        materias: materias,
        materiaClaveActual: g.materiaClave,
        semestreGrupo: g.semestre,
        grupo: g.grupo,
      ),
    );
  }

  Future<void> cambiarMateriaGrupo(_GrupoResumen g) async {
    final nuevaMateria = await seleccionarNuevaMateria(g);
    if (!mounted || nuevaMateria == null) return;

    if (nuevaMateria.clave == g.materiaClave) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('El grupo ya pertenece a esa materia')),
      );
      return;
    }

    final confirmar = await mostrarDialogoConfirmacion(context,
      titulo: 'Cambiar materia', principal: '${g.semestre}° ${g.grupo}',
      secundario: '${g.materiaNombre} → ${nuevaMateria.nombre}',
      detalle: 'Plan ${nuevaMateria.plan}',
      aviso: 'Se actualizarán las sesiones y registros existentes; quedarán pendientes de sincronización.',
      accion: 'Cambiar', icono: Icons.edit_outlined);
    if (!mounted || confirmar != true) return;

    try {
      final actualizados = await LocalStorage.actualizarMateriaGrupo(
        docenteId: docenteId,
        plantel: g.plantel,
        semestre: g.semestre,
        grupo: g.grupo,
        turno: g.turno,
        modalidad: g.modalidad,
        materiaClaveActual: g.materiaClave,
        materiaClaveNueva: nuevaMateria.clave,
        materiaNombreNueva: nuevaMateria.nombre,
      );

      final materiasDocente = await LocalStorage.obtenerMateriasDocente(docenteId: docenteId);
      final yaSeleccionada = materiasDocente.any(
        (materia) => materia.clave == nuevaMateria.clave,
      );

      if (!yaSeleccionada) {
        await LocalStorage.guardarMateriasDocente([
          ...materiasDocente,
          nuevaMateria,
        ], docenteId: docenteId);
      }

      if (!mounted) return;

      await cargarGrupos();
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            actualizados == 1
                ? 'Materia actualizada en 1 registro'
                : 'Materia actualizada en $actualizados registros',
          ),
        ),
      );
    } on StateError catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message.toString())),
      );
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No fue posible cambiar la materia del grupo'),
        ),
      );
    }
  }

  Future<void> eliminarGrupo(_GrupoResumen g) async {
    final confirmar = await mostrarDialogoEliminacion(context,
      titulo: 'Eliminar grupo', principal: '${g.semestre}° ${g.grupo}',
      secundario: g.materiaNombre, detalle: g.plantel,
      aviso: 'Se eliminarán todos los registros y el padrón de esta asignación.');
    if (!mounted || confirmar != true) return;

    await LocalStorage.eliminarGrupoMateria(
      docenteId: docenteId,
      plantel: g.plantel,
      semestre: g.semestre,
      grupo: g.grupo,
      turno: g.turno,
      modalidad: g.modalidad,
      materiaClave: g.materiaClave,
    );

    if (!mounted) return;

    await cargarGrupos();

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Grupo eliminado correctamente')),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (cargando) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (grupos.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Estadísticas por grupo')),
        body: const Center(child: Text('Aún no hay alumnos registrados')),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Estadísticas por grupo')),
      body: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: grupos.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (_, index) {
          final g = grupos[index];
          final materiaTexto = g.materiaPlan.isEmpty
              ? g.materiaNombre
              : '${g.materiaNombre} · Plan ${g.materiaPlan}';

          return Card(
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onLongPress: () => mostrarAccionesGrupo(g),
              onTap: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => DetalleEstadisticasGrupoPage(
                      docenteId: docenteId,
                      grupoDocenteId: g.grupoDocenteId,
                      plantel: g.plantel,
                      semestre: g.semestre,
                      grupo: g.grupo,
                      turno: g.turno,
                      modalidad: g.modalidad,
                      materiaClave: g.materiaClave,
                      materiaNombre: g.materiaNombre,
                    ),
                  ),
                );
                if (mounted) await cargarGrupos();
              },
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF8E8),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(Icons.groups, color: Color(0xFF01152E)),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            g.plantel,
                            style: const TextStyle(
                              color: Color(0xFF01152E),
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${g.semestre}° ${g.grupo} | '
                            '${TurnoHelper.nombreTurno(g.turno)} | '
                            '${TurnoHelper.nombreModalidad(g.modalidad)}',
                            style: const TextStyle(
                              color: Color(0xFF5B6573),
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Materia: $materiaTexto',
                            style: const TextStyle(
                              color: Color(0xFF01152E),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Alumnos registrados: ${g.totalAlumnos}',
                            style: const TextStyle(
                              color: Color(0xFF5B6573),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right, color: Color(0xFF01152E)),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SelectorMateriaGrupo extends StatefulWidget {
  final List<Materia> materias;
  final String materiaClaveActual;
  final String semestreGrupo;
  final String grupo;

  const _SelectorMateriaGrupo({
    required this.materias,
    required this.materiaClaveActual,
    required this.semestreGrupo,
    required this.grupo,
  });

  @override
  State<_SelectorMateriaGrupo> createState() => _SelectorMateriaGrupoState();
}

class _SelectorMateriaGrupoState extends State<_SelectorMateriaGrupo> {
  final TextEditingController busquedaController = TextEditingController();
  String busqueda = '';

  @override
  void dispose() {
    busquedaController.dispose();
    super.dispose();
  }

  List<Materia> get materiasFiltradas {
    final q = busqueda.trim().toUpperCase();
    if (q.isEmpty) return widget.materias;

    return widget.materias.where((materia) {
      return materia.nombre.toUpperCase().contains(q) ||
          materia.clave.toUpperCase().contains(q) ||
          materia.plan.toUpperCase().contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final filtradas = materiasFiltradas;
    final teclado = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: teclado),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.84,
        minChildSize: 0.55,
        maxChildSize: 0.96,
        builder: (context, scrollController) {
          return Material(
            color: Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.black26,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Seleccionar nueva materia',
                        style: TextStyle(
                          color: Color(0xFF01152E),
                          fontWeight: FontWeight.bold,
                          fontSize: 20,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${widget.semestreGrupo}° ${widget.grupo}',
                        style: const TextStyle(color: Color(0xFF5B6573)),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: busquedaController,
                        autofocus: false,
                        onChanged: (value) => setState(() => busqueda = value),
                        decoration: InputDecoration(
                          hintText: 'Buscar por materia, plan o clave',
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: busqueda.isEmpty
                              ? null
                              : IconButton(
                                  onPressed: () {
                                    busquedaController.clear();
                                    setState(() => busqueda = '');
                                  },
                                  icon: const Icon(Icons.close),
                                ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: filtradas.isEmpty
                      ? const Center(
                          child: Text('No se encontraron materias'),
                        )
                      : ListView.separated(
                          controller: scrollController,
                          padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                          itemCount: filtradas.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 8),
                          itemBuilder: (_, index) {
                            final materia = filtradas[index];
                            final actual =
                                materia.clave == widget.materiaClaveActual;

                            return Card(
                              child: ListTile(
                                leading: CircleAvatar(
                                  backgroundColor: const Color(0xFFFFF8E8),
                                  foregroundColor: const Color(0xFF01152E),
                                  child: Text(materia.plan),
                                ),
                                title: Text(
                                  materia.nombre,
                                  style: const TextStyle(
                                    color: Color(0xFF01152E),
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                subtitle: Text(
                                  '${materia.semestre}° semestre · '
                                  'Plan ${materia.plan} · '
                                  'Clave ${materia.clave}',
                                ),
                                trailing: actual
                                    ? const Icon(
                                        Icons.check_circle,
                                        color: Color(0xFFE3C076),
                                      )
                                    : const Icon(Icons.chevron_right),
                                onTap: actual
                                    ? null
                                    : () => Navigator.of(context).pop(materia),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _GrupoResumen {
  final int? grupoDocenteId;
  final String plantel;
  final String semestre;
  final String grupo;
  final String turno;
  final String modalidad;
  final String materiaClave;
  final String materiaNombre;
  final String materiaPlan;
  final int totalAlumnos;

  _GrupoResumen({
    this.grupoDocenteId,
    required this.plantel,
    required this.semestre,
    required this.grupo,
    required this.turno,
    required this.modalidad,
    required this.materiaClave,
    required this.materiaNombre,
    required this.materiaPlan,
    required this.totalAlumnos,
  });
}
