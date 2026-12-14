import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/grupo_docente.dart';
import '../models/materia.dart';
import '../services/auth_service.dart';
import '../services/grupo_academico_catalogo.dart';
import '../services/local_storage.dart';
import '../services/materias_service.dart';

class ConfigurarGruposPage extends StatefulWidget {
  const ConfigurarGruposPage({super.key});

  @override
  State<ConfigurarGruposPage> createState() => _ConfigurarGruposPageState();
}

class _ConfigurarGruposPageState extends State<ConfigurarGruposPage> {
  int _docenteId = 0;
  List<GrupoDocente> _grupos = [];
  List<Materia> _catalogo = [];
  bool _cargando = true;
  bool _ocupado = false;
  String? _error;
  String? _errorCatalogo;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    if (mounted) setState(() { _cargando = true; _error = null; _errorCatalogo = null; });
    try {
      final id = await AuthService.obtenerDocenteIdInt();
      if (id <= 0) throw StateError('No hay una sesión de docente activa.');
      final grupos = await LocalStorage.obtenerGruposDocente(id);
      var catalogo = <Materia>[];
      String? errorCatalogo;
      try {
        catalogo = await MateriasService.obtenerCatalogo();
        if (catalogo.isEmpty) errorCatalogo = 'El catálogo de materias está vacío.';
      } catch (_) {
        errorCatalogo = 'No fue posible cargar el catálogo de materias.';
      }
      if (!mounted) return;
      setState(() {
        _docenteId = id;
        _grupos = grupos;
        _catalogo = catalogo;
        _errorCatalogo = errorCatalogo;
        _cargando = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'No fue posible cargar tus grupos. Verifica tu sesión e intenta nuevamente.';
        _cargando = false;
      });
    }
  }

  bool _mismoGrupo(GrupoDocente a, GrupoDocente b) =>
      a.docenteId == b.docenteId && a.plantel == b.plantel &&
      a.modalidad == b.modalidad && a.turno == b.turno &&
      a.semestre == b.semestre && a.grupo == b.grupo &&
      a.materiaClave == b.materiaClave;

  Future<void> _agregar() async {
    if (_ocupado || _cargando || _error != null || _errorCatalogo != null) return;
    final guardado = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => _FormularioGrupoPage(
        docenteId: _docenteId, catalogo: _catalogo,
        guardar: (grupo) async {
          if (await AuthService.obtenerDocenteIdInt() != _docenteId) {
            return 'La sesión cambió. Vuelve a ingresar.';
          }
          final existentes = await LocalStorage.obtenerGruposDocente(_docenteId);
          if (existentes.any((g) => _mismoGrupo(g, grupo))) {
            return 'Ya tienes configurada esta materia para el mismo grupo.';
          }
          await LocalStorage.guardarGrupoDocente(grupo);
          return null;
        },
      )),
    );
    if (!mounted || guardado != true) return;
    await _cargar();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Grupo guardado correctamente')));
  }

  Future<void> _quitar(GrupoDocente grupo) async {
    if (_ocupado || grupo.id == null) return;
    final confirmar = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        bool habilitado = false;
        return StatefulBuilder(builder: (context, setDialogState) => AlertDialog(
          scrollable: true,
          insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: const Text('Eliminar grupo'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${grupo.materiaNombre} · ${grupo.semestre}° ${grupo.grupo}\n'
                  'Plantel ${grupo.plantel} · ${grupo.turno}'),
              const SizedBox(height: 12),
              const Text('Se retirará esta asignación y se desactivará su padrón. '
                  'Las asistencias anteriores se conservarán.\n\n'
                  'Escribe ELIMINAR para continuar.'),
              const SizedBox(height: 14),
              TextField(
                textCapitalization: TextCapitalization.characters,
                autocorrect: false,
                textInputAction: TextInputAction.done,
                onChanged: (value) => setDialogState(() {
                  habilitado = value.trim().toUpperCase() == 'ELIMINAR';
                }),
                onSubmitted: (_) => FocusScope.of(ctx).unfocus(),
                decoration: const InputDecoration(
                  labelText: 'Confirmación',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
          actions: [Row(children: [
            Expanded(child: FilledButton(
              onPressed: () => Navigator.pop(ctx, false),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF01152E), foregroundColor: Colors.white,
                minimumSize: const Size(0, 48), padding: const EdgeInsets.symmetric(horizontal: 6),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
              child: const Text('Cancelar', textAlign: TextAlign.center),
            )),
            const SizedBox(width: 10),
            Expanded(child: FilledButton(
              onPressed: habilitado ? () => Navigator.pop(ctx, true) : null,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFE3C076), foregroundColor: const Color(0xFF01152E),
                minimumSize: const Size(0, 48), padding: const EdgeInsets.symmetric(horizontal: 6),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              ),
              child: const Text('Eliminar', textAlign: TextAlign.center),
            )),
          ])],
        ));
      },
    );
    if (!mounted || confirmar != true || _ocupado) return;
    setState(() => _ocupado = true);
    try {
      if (await AuthService.obtenerDocenteIdInt() != _docenteId) throw StateError('Sesión modificada');
      await LocalStorage.quitarGrupoDocente(docenteId: _docenteId, grupoDocenteId: grupo.id!);
      if (!mounted) return;
      await _cargar();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Grupo retirado')));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No fue posible quitar el grupo')));
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final puedeAgregar = !_cargando && !_ocupado && _error == null && _errorCatalogo == null;
    return Scaffold(
      appBar: AppBar(title: const Text('Mis grupos')),
      floatingActionButton: puedeAgregar ? FloatingActionButton.extended(
        onPressed: _agregar, icon: const Icon(Icons.add), label: const Text('Agregar grupo'),
      ) : null,
      body: _cargando ? const Center(child: CircularProgressIndicator()) :
        _error != null ? Center(child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(_error!, textAlign: TextAlign.center), const SizedBox(height: 12),
            FilledButton(onPressed: _cargar, child: const Text('Reintentar')),
          ]),
        )) : ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
          children: [
            if (_errorCatalogo != null) Card(child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_errorCatalogo!),
                TextButton(onPressed: _cargar, child: const Text('Reintentar')),
              ]),
            )),
            Text('Configura los grupos y las materias que impartes.', style: Theme.of(context).textTheme.bodyMedium),
            const SizedBox(height: 12),
            if (_grupos.isEmpty) const Padding(
              padding: EdgeInsets.symmetric(vertical: 48, horizontal: 12),
              child: Column(children: [
                Icon(Icons.groups_outlined, size: 52, color: Color(0xFF5B6573)),
                SizedBox(height: 12),
                Text('Aún no tienes grupos configurados', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold)),
                SizedBox(height: 6),
                Text('Agrega un grupo por cada materia que impartes.', textAlign: TextAlign.center),
              ]),
            ),
            for (final grupo in _grupos) Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                leading: const CircleAvatar(child: Icon(Icons.groups_outlined)),
                title: Text(grupo.materiaNombre, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('${grupo.semestre}° ${grupo.grupo} · ${grupo.turno}\nPlantel ${grupo.plantel} · ${grupo.modalidad}\nPlan ${grupo.plan}${GrupoAcademicoCatalogo.turnos(grupo.plantel, grupo.modalidad).contains(grupo.turno) ? '' : '\nTurno no válido: retira y vuelve a configurar este grupo.'}'),
                trailing: IconButton(tooltip: 'Quitar grupo', icon: const Icon(Icons.delete_outline), onPressed: _ocupado ? null : () => _quitar(grupo)),
              ),
            ),
          ],
        ),
    );
  }
}

class _FormularioGrupoPage extends StatefulWidget {
  final int docenteId;
  final List<Materia> catalogo;
  final Future<String?> Function(GrupoDocente) guardar;
  const _FormularioGrupoPage({required this.docenteId, required this.catalogo, required this.guardar});

  @override
  State<_FormularioGrupoPage> createState() => _FormularioGrupoPageState();
}

class _FormularioGrupoPageState extends State<_FormularioGrupoPage> {
  final _grupo = TextEditingController();
  String? _plantel;
  String? _modalidad;
  String? _turno;
  String? _semestre;
  String? _materiaClave;
  bool _guardando = false;
  String? _error;

  String? get _plan => GrupoAcademicoCatalogo.plan(_modalidad, _semestre);
  List<String> get _modalidades => GrupoAcademicoCatalogo.modalidades(_plantel);
  List<String> get _turnos => GrupoAcademicoCatalogo.turnos(_plantel, _modalidad);

  List<Materia> get _materias {
    final plan = _plan;
    if (plan == null) return [];
    final porClave = <String, Materia>{};
    for (final m in widget.catalogo) {
      if (m.plan.trim() == plan && m.semestre.trim() == _semestre && m.clave.isNotEmpty) {
        porClave.putIfAbsent(m.clave, () => m);
      }
    }
    return porClave.values.toList()..sort((a, b) {
      final cmp = a.nombre.compareTo(b.nombre);
      return cmp == 0 ? a.clave.compareTo(b.clave) : cmp;
    });
  }

  Materia? get _materia {
    for (final m in _materias) {
      if (m.clave == _materiaClave) return m;
    }
    return null;
  }

  bool get _valido => !_guardando && _plantel != null &&
      _modalidades.contains(_modalidad) && _turnos.contains(_turno) &&
      GrupoAcademicoCatalogo.semestres.contains(_semestre) &&
      RegExp(r'^[A-Z]{1,3}$').hasMatch(_grupo.text) && _materia != null;

  void _cambiarPlantel(String? valor) {
    setState(() {
      _plantel = valor;
      _modalidad = _modalidades.length == 1 ? _modalidades.first : null;
      _turno = _turnos.length == 1 ? _turnos.first : null;
      _semestre = null;
      _materiaClave = null;
      _error = null;
    });
  }

  void _cambiarModalidad(String? valor) {
    setState(() {
      _modalidad = valor;
      _turno = _turnos.length == 1 ? _turnos.first : null;
      _materiaClave = null;
      _error = null;
    });
  }

  Future<void> _guardar() async {
    if (!_valido) return;
    final materia = _materia!;
    final grupo = GrupoDocente(
      docenteId: widget.docenteId, plantel: _plantel!, modalidad: _modalidad!,
      turno: _turno!, semestre: _semestre!, grupo: _grupo.text,
      materiaClave: materia.clave, materiaNombre: materia.nombre, plan: _plan!,
    );
    setState(() { _guardando = true; _error = null; });
    try {
      final error = await widget.guardar(grupo);
      if (!mounted) return;
      if (error != null) {
        setState(() { _guardando = false; _error = error; });
        return;
      }
      // Permite cerrar la ruta una vez finalizada la escritura.
      setState(() => _guardando = false);
      Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) setState(() { _guardando = false; _error = 'No fue posible guardar el grupo. Intenta nuevamente.'; });
    }
  }

  static const _azul = Color(0xFF01152E);
  static const _dorado = Color(0xFFE3C076);
  static const _gris = Color(0xFF5B6573);

  Future<void> _elegir({required String etiqueta, required String? valor,
      required List<String> opciones, required ValueChanged<String?> cambiar,
      String Function(String)? mostrar}) async {
    FocusScope.of(context).unfocus();
    final elegido = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => FractionallySizedBox(
        heightFactor: opciones.length > 6 ? 0.78 : 0.52,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 12), child: Text(
            'Selecciona ${etiqueta.toLowerCase()}',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: _azul),
          )),
          Expanded(child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            itemCount: opciones.length,
            separatorBuilder: (_, _) => const SizedBox(height: 6),
            itemBuilder: (_, index) {
              final opcion = opciones[index];
              final seleccionado = opcion == valor;
              return Material(
                color: seleccionado ? const Color(0xFFFFF6E3) : const Color(0xFFF5F7FA),
                borderRadius: BorderRadius.circular(14),
                child: ListTile(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  title: Text(mostrar?.call(opcion) ?? opcion,
                    style: const TextStyle(color: _azul, fontWeight: FontWeight.w600)),
                  trailing: Icon(seleccionado ? Icons.check_circle : Icons.chevron_right,
                    color: seleccionado ? const Color(0xFF987432) : _gris),
                  onTap: () => Navigator.of(ctx).pop(opcion),
                ),
              );
            },
          )),
        ]),
      ),
    );
    if (!mounted || elegido == null || _guardando) return;
    cambiar(elegido);
  }

  Widget _selector({required String etiqueta, required IconData icono,
      required String? valor, required List<String> opciones,
      required ValueChanged<String?> cambiar, String? pendiente,
      String Function(String)? mostrar, bool bloquearUnico = false}) {
    final fijo = bloquearUnico && opciones.length == 1;
    final habilitado = !_guardando && opciones.isNotEmpty && !fijo;
    final seleccionado = opciones.contains(valor);
    final texto = valor != null && seleccionado ? (mostrar?.call(valor) ?? valor)
        : opciones.isEmpty ? (pendiente ?? 'Sin opciones disponibles') : 'Seleccionar';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: habilitado || fijo ? Colors.white : const Color(0xFFF4F6F8),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(15),
          side: BorderSide(color: seleccionado ? const Color(0xFFD6DDE6) : const Color(0xFFE5E7EB)),
        ),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
          leading: Container(
            width: 40, height: 40,
            decoration: BoxDecoration(color: const Color(0xFFF1F4F8), borderRadius: BorderRadius.circular(12)),
            child: Icon(icono, color: _azul, size: 21),
          ),
          title: Text(etiqueta, style: const TextStyle(color: _gris, fontSize: 12, fontWeight: FontWeight.w600)),
          subtitle: Padding(padding: const EdgeInsets.only(top: 4), child: Text(texto,
              style: TextStyle(color: seleccionado ? _azul : _gris, fontSize: 15,
                fontWeight: seleccionado ? FontWeight.w600 : FontWeight.w400))),
          trailing: Icon(fijo ? Icons.lock_outline : Icons.keyboard_arrow_down_rounded,
            color: habilitado ? _azul : _gris),
          onTap: habilitado ? () => _elegir(etiqueta: etiqueta, valor: valor, opciones: opciones, cambiar: cambiar, mostrar: mostrar) : null,
        ),
      ),
    );
  }

  Widget _seccion(String numero, String titulo, String detalle) => Padding(
    padding: const EdgeInsets.only(top: 6, bottom: 12),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(width: 30, height: 30, alignment: Alignment.center,
        decoration: BoxDecoration(color: _azul, borderRadius: BorderRadius.circular(10)),
        child: Text(numero, style: const TextStyle(color: _dorado, fontWeight: FontWeight.bold))),
      const SizedBox(width: 10),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(titulo, style: const TextStyle(color: _azul, fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 3),
        Text(detalle, style: const TextStyle(color: _gris, fontSize: 12)),
      ])),
    ]),
  );

  @override
  void dispose() {
    _grupo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final materias = _materias;
    final nombres = {for (final m in materias) m.clave: m.nombre};
    return PopScope(
      canPop: !_guardando,
      child: Scaffold(
        backgroundColor: const Color(0xFFF5F7FA),
        appBar: AppBar(title: const Text('Agregar grupo')),
        body: SafeArea(child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [_azul, Color(0xFF17325C)]),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Row(children: [
                CircleAvatar(radius: 24, backgroundColor: _dorado,
                  child: Icon(Icons.group_add_outlined, color: _azul, size: 26)),
                SizedBox(width: 14),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Nueva asignación', style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.bold)),
                  SizedBox(height: 5),
                  Text('Configura dónde y a qué grupo impartes la materia.', style: TextStyle(color: Colors.white70, fontSize: 13)),
                ])),
              ]),
            ),
            const SizedBox(height: 20),
            _seccion('1', 'Ubicación y horario', 'Selecciona tu plantel, modalidad y turno.'),
            _selector(etiqueta: 'Plantel', icono: Icons.apartment_outlined, valor: _plantel, opciones: GrupoAcademicoCatalogo.planteles, cambiar: _cambiarPlantel),
            _selector(etiqueta: 'Modalidad', icono: Icons.school_outlined, valor: _modalidad, opciones: _modalidades, cambiar: _cambiarModalidad, bloquearUnico: true, pendiente: 'Selecciona primero el plantel'),
            _selector(etiqueta: 'Turno', icono: Icons.schedule_outlined, valor: _turno, opciones: _turnos, cambiar: (v) => setState(() { _turno = v; _error = null; }), bloquearUnico: true, pendiente: 'Selecciona primero la modalidad'),
            const SizedBox(height: 8),
            _seccion('2', 'Grupo', 'Indica el semestre y la clave del grupo.'),
            _selector(etiqueta: 'Semestre', icono: Icons.layers_outlined, valor: _semestre, opciones: _modalidad == null ? [] : GrupoAcademicoCatalogo.semestres, mostrar: (v) => '$v° semestre', pendiente: 'Selecciona primero la modalidad', cambiar: (v) => setState(() { _semestre = v; _materiaClave = null; _error = null; })),
            TextField(
              controller: _grupo, enabled: !_guardando,
              textCapitalization: TextCapitalization.characters,
              autocorrect: false, enableSuggestions: false,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp('[A-Za-z]')),
                LengthLimitingTextInputFormatter(3),
                TextInputFormatter.withFunction((oldValue, newValue) => newValue.copyWith(text: newValue.text.toUpperCase(), composing: TextRange.empty)),
              ],
              decoration: InputDecoration(
                labelText: 'Grupo', hintText: 'Ej. A, AB, ABC',
                helperText: 'De 1 a 3 letras, sin números.',
                prefixIcon: const Icon(Icons.groups_outlined, color: _azul),
                filled: true, fillColor: Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(15)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: const BorderSide(color: Color(0xFFD6DDE6))),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: const BorderSide(color: _azul, width: 1.5)),
              ),
              onChanged: (_) => setState(() => _error = null),
            ),
            const SizedBox(height: 20),
            _seccion('3', 'Materia', 'El plan se determina automáticamente.'),
            if (_plan != null) Align(alignment: Alignment.centerLeft, child: Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(color: const Color(0xFFFFF6E3), borderRadius: BorderRadius.circular(10)),
              child: Text('Plan $_plan', style: const TextStyle(color: _azul, fontWeight: FontWeight.w700)),
            )),
            _selector(etiqueta: 'Materia', icono: Icons.menu_book_outlined, valor: _materiaClave, opciones: materias.map((m) => m.clave).toList(), mostrar: (v) => nombres[v]!, pendiente: _plan == null ? 'Selecciona modalidad y semestre' : 'Catálogo sin materias disponibles', cambiar: (v) => setState(() { _materiaClave = v; _error = null; })),
            if (_plan != null && materias.isEmpty) Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text('El catálogo no contiene materias de $_semestre° semestre del Plan $_plan. Se requiere actualizar el catálogo institucional.', style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
            if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
          ],
        )),
        bottomNavigationBar: SafeArea(child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: _azul, foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(52), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15))),
            onPressed: _valido ? _guardar : null,
            icon: _guardando ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.check_circle_outline),
            label: Text(_guardando ? 'Guardando...' : 'Guardar grupo'),
          ),
        )),
      ),
    );
  }
}
