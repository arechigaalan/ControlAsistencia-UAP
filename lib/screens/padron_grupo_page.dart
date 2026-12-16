import 'package:flutter/material.dart';

import '../models/grupo_docente.dart';
import '../models/padron_alumno.dart';
import '../services/auth_service.dart';
import '../services/local_storage.dart';
import '../widgets/dialogo_eliminacion.dart';

class PadronGrupoPage extends StatefulWidget {
  final GrupoDocente grupo;
  const PadronGrupoPage({super.key, required this.grupo});

  @override
  State<PadronGrupoPage> createState() => _PadronGrupoPageState();
}

class _PadronGrupoPageState extends State<PadronGrupoPage> {
  static const azul = Color(0xFF01152E);
  static const dorado = Color(0xFFE3C076);
  List<PadronAlumno> _alumnos = [];
  String _busqueda = '';
  bool _cargando = true, _ocupado = false, _error = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _verificarDocente() async {
    if (widget.grupo.id == null || widget.grupo.docenteId <= 0 ||
        await AuthService.obtenerDocenteIdInt() != widget.grupo.docenteId) {
      throw StateError('La sesión cambió.');
    }
  }

  Future<void> _cargar() async {
    if (!mounted) return;
    setState(() { _cargando = true; _error = false; });
    try {
      await _verificarDocente();
      final datos = await LocalStorage.obtenerPadronGrupoMateria(
        docenteId: widget.grupo.docenteId, grupoDocenteId: widget.grupo.id!);
      if (!mounted) return;
      setState(() { _alumnos = datos; _cargando = false; });
    } catch (_) {
      if (mounted) setState(() { _error = true; _cargando = false; _alumnos = []; });
    }
  }

  Future<void> _eliminar(PadronAlumno alumno) async {
    if (_ocupado) return;
    final grupo = widget.grupo;
    final confirmar = await mostrarDialogoEliminacion(context,
      titulo: 'Eliminar alumno', principal: alumno.alumno?.nombre ?? alumno.curp,
      secundario: '${grupo.semestre}° ${grupo.grupo}', detalle: grupo.materiaNombre,
      aviso: 'Se eliminarán todos sus registros de esta asignación.',
      escribirEliminar: false, icono: Icons.person_remove_outlined);
    if (!mounted || confirmar != true || _ocupado) return;
    setState(() => _ocupado = true);
    try {
      await _verificarDocente();
      await LocalStorage.eliminarAlumnoDelGrupo(docenteId: grupo.docenteId,
        grupoDocenteId: grupo.id!, curp: alumno.curp);
      await _cargar();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Alumno eliminado')));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No fue posible eliminar al alumno')));
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final grupo = widget.grupo;
    final visibles = _alumnos.where((a) => (a.alumno?.nombre ?? '').toUpperCase().contains(_busqueda)).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Padrón de alumnos')),
      body: _cargando ? const Center(child: CircularProgressIndicator()) : _error ? Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('No fue posible cargar el padrón'),
          TextButton(onPressed: _cargar, child: const Text('Reintentar')),
        ])) : Column(children: [
          Container(width: double.infinity, margin: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            padding: const EdgeInsets.all(18), decoration: BoxDecoration(color: azul, borderRadius: BorderRadius.circular(20)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${grupo.semestre}° ${grupo.grupo}', style: const TextStyle(color: dorado, fontSize: 26, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(grupo.materiaNombre, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700)),
              Text('Plantel ${grupo.plantel} · ${grupo.turno}', style: const TextStyle(color: Color(0xFFD1D9E3), fontSize: 13)),
              const Divider(color: Color(0x44FFFFFF), height: 24),
              Row(children: [const Icon(Icons.groups_outlined, color: dorado), const SizedBox(width: 8),
                Text('${_alumnos.length} alumnos registrados', style: const TextStyle(color: Colors.white))]),
            ])),
          if (_alumnos.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(onChanged: (v) => setState(() => _busqueda = v.trim().toUpperCase()),
              decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: 'Buscar alumno',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14))))),
          Expanded(child: visibles.isEmpty ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.groups_outlined, color: Color(0xFF5B6573), size: 44), const SizedBox(height: 8),
            Text(_alumnos.isEmpty ? 'Aún no hay alumnos registrados' : 'Sin coincidencias'),
          ])) : ListView.separated(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            itemCount: visibles.length, separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final alumno = visibles[i];
              return ListTile(contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                leading: const CircleAvatar(backgroundColor: Color(0xFFEDF1F6), child: Icon(Icons.person_outline, color: azul)),
                title: Text(alumno.alumno?.nombre ?? alumno.curp, style: const TextStyle(fontWeight: FontWeight.w600)),
                trailing: IconButton(tooltip: 'Eliminar alumno', icon: const Icon(Icons.delete_outline, color: Color(0xFFB42318)),
                  onPressed: _ocupado ? null : () => _eliminar(alumno)));
            })),
        ]),
    );
  }
}
