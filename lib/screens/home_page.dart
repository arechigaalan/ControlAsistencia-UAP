import 'package:flutter/material.dart';
import '../services/local_storage.dart';
import '../services/grupo_academico_catalogo.dart';
import 'configurar_grupos_page.dart';
import 'estadisticas_grupos_page.dart';
import 'scanner_page.dart';
import 'ver_asistencias_page.dart';
import '../services/auth_service.dart';
import 'auth_gate.dart';

class HomePage extends StatefulWidget {
  final bool mostrarBienvenida;

  const HomePage({
    super.key,
    this.mostrarBienvenida = false,
  });

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int totalSesiones = 0;
  int totalRegistros = 0;
  bool revisadoConfig = false;
  String primerNombreDocente = '';
  int docenteId = 0;
  bool _borrandoDatos = false;
  bool _hayDatosParaBorrar = false;

  @override
  void initState() {
    super.initState();
    iniciar();
  }

  Future<void> iniciar() async {
    docenteId = await AuthService.obtenerDocenteIdInt();
    await cargarNombreDocente();
    await cargarResumen();
    if (!mounted) return;
    await _mostrarBienvenidaSiCorresponde();
    if (!mounted) return;
    await _recuperarRegistrosHistoricos();
    if (!mounted) return;
    await cargarResumen();
    if (mounted) setState(() => revisadoConfig = true);
  }

  Future<void> _recuperarRegistrosHistoricos() async {
    if (docenteId <= 0) return;

    // Primero solo se reparan asociaciones inequívocas: si dentro de una
    // sesión existe un único docente conocido, sus registros con id 0
    // pertenecen a esa misma sesión y pueden recuperarse sin preguntar.
    await LocalStorage.repararRegistrosLegadoPorSesion();

    final pendientes = await LocalStorage.contarRegistrosSinDocente();
    if (pendientes == 0 || !mounted) return;

    final confirmar = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
        ),
        title: const Text('Recuperar asistencias anteriores'),
        content: Text(
          'Se encontraron $pendientes registros de asistencia creados por una '
          'versión anterior que no guardó el identificador del docente.\n\n'
          'Si estos registros pertenecen a tu cuenta, podemos asociarlos ahora '
          'sin borrar ni modificar la información de asistencia.\n\n'
          '¿Deseas asociarlos a este usuario?',
        ),
        actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF01152E),
              foregroundColor: Colors.white,
            ),
            child: const Text('Ahora no'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFE3C076),
              foregroundColor: const Color(0xFF01152E),
            ),
            child: const Text('Sí, recuperar'),
          ),
        ],
      ),
    );

    if (confirmar != true) return;

    final recuperados = await LocalStorage.asignarRegistrosSinDocente(
      docenteId: docenteId,
    );

    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            recuperados == 1
                ? 'Se recuperó 1 registro de asistencia.'
                : 'Se recuperaron $recuperados registros de asistencia.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> cargarNombreDocente() async {
    final nombreCompleto = await AuthService.obtenerNombreDocente();

    if (!mounted) return;

    setState(() {
      primerNombreDocente = _extraerPrimerNombre(nombreCompleto ?? '');
    });
  }

  String _extraerPrimerNombre(String nombreCompleto) {
    final partes = nombreCompleto
        .trim()
        .split(RegExp(r'\s+'))
        .where((parte) => parte.isNotEmpty)
        .toList();

    if (partes.isEmpty) return '';

    // SINMES entrega normalmente:
    // APELLIDO_PATERNO APELLIDO_MATERNO NOMBRE(S).
    final indiceNombre = partes.length >= 3 ? 2 : partes.length - 1;

    return _capitalizar(partes[indiceNombre]);
  }

  String _capitalizar(String texto) {
    final limpio = texto.trim().toLowerCase();

    if (limpio.isEmpty) return '';

    return '${limpio[0].toUpperCase()}${limpio.substring(1)}';
  }

  Future<void> _mostrarBienvenidaSiCorresponde() async {
    if (!widget.mostrarBienvenida) return;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    await showGeneralDialog<void>(
        context: context,
        barrierDismissible: false,
        barrierLabel: 'Bienvenida',
        barrierColor: Colors.black.withValues(alpha: 0.45),
        transitionDuration: const Duration(milliseconds: 260),
        pageBuilder: (dialogContext, animation, secondaryAnimation) {
          return _BienvenidaDialog(
            nombre: primerNombreDocente,
          );
        },
        transitionBuilder: (context, animation, secondaryAnimation, child) {
          final curva = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutBack,
            reverseCurve: Curves.easeIn,
          );

          return FadeTransition(
            opacity: animation,
            child: ScaleTransition(
              scale: Tween<double>(
                begin: 0.88,
                end: 1,
              ).animate(curva),
              child: child,
            ),
          );
        },
      );
  }

  Future<void> cargarResumen() async {
    final sesiones = await LocalStorage.contarSesiones(docenteId: docenteId);
    final registros = await LocalStorage.contarRegistros(docenteId: docenteId);
    final hayDatos = await LocalStorage.tieneDatosParaBorrar(docenteId: docenteId);
    if (!mounted) return;
    setState(() {
      totalSesiones = sesiones;
      totalRegistros = registros;
      _hayDatosParaBorrar = hayDatos;
    });
  }

  Future<bool> _tieneGruposValidos() async {
    final grupos = await LocalStorage.obtenerGruposDocente(docenteId);
    return grupos.any((g) => GrupoAcademicoCatalogo.turnos(g.plantel, g.modalidad).contains(g.turno));
  }

  Future<void> irAsistencia() async {
    if (!revisadoConfig || docenteId <= 0 || _borrandoDatos) return;
    if (!await _tieneGruposValidos()) {
      if (!mounted) return;
      await Navigator.push(context, MaterialPageRoute(builder: (_) => const ConfigurarGruposPage()));
      if (!mounted) return;
      await cargarResumen();
      if (!mounted || !await _tieneGruposValidos()) return;
    }
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            ScannerPage(tipoRegistro: 'asistencia', fechaClase: DateTime.now()),
      ),
    );
    await cargarResumen();
  }

  Future<void> irVerAsistencias() async {
    if (!revisadoConfig || _borrandoDatos) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const VerAsistenciasPage()),
    );
    await cargarResumen();
  }

  Future<void> irEstadisticas() async {
    if (!revisadoConfig || _borrandoDatos) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const EstadisticasGruposPage()),
    );
    await cargarResumen();
  }

  void mostrarSincronizacionNoDisponible() {
    if (!mounted) return;

    final messenger = ScaffoldMessenger.of(context);

    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text(
            'Esta función aún no está disponible.',
            textAlign: TextAlign.center,
          ),
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 3),
        ),
      );
  }

  Future<void> abrirConfiguracion() async {
    if (!revisadoConfig || _borrandoDatos) return;
    final opcion = await showModalBottomSheet<String>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFE5E7EB),
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Configuración',
                style: TextStyle(
                  color: Color(0xFF01152E),
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                ),
              ),
              const SizedBox(height: 12),
              ListTile(
                leading: const Icon(
                  Icons.menu_book,
                  color: Color(0xFF01152E),
                ),
                title: const Text('Mis grupos'),
                onTap: () => Navigator.of(sheetContext).pop('grupos'),
              ),
              ListTile(
                  leading: const Icon(
                    Icons.logout,
                    color: Color(0xFFD93025),
                  ),
                  title: const Text('Cerrar sesión'),
                  onTap: () => Navigator.of(sheetContext).pop('logout'),
                ),
            ],
          ),
        ),
      ),
    );

    if (!mounted || opcion == null) return;

    if (opcion == 'grupos') {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => const ConfigurarGruposPage(),
        ),
      );

      if (!mounted) return;

      await cargarResumen();
      return;
    }

    if (opcion != 'logout') return;

    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
        ),
        title: const Text('Cerrar sesión'),
        content: const Text('¿Deseas cerrar la sesión actual?'),
        actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
        actionsOverflowDirection: VerticalDirection.down,
        actionsOverflowButtonSpacing: 10,
        actions: [
          OverflowBar(
            spacing: 10,
            overflowSpacing: 10,
            alignment: MainAxisAlignment.end,
            children: [
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF01152E),
                  foregroundColor: Colors.white,
                  minimumSize: const Size(110, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFE3C076),
                  foregroundColor: const Color(0xFF01152E),
                  minimumSize: const Size(110, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Text('Aceptar'),
              ),
            ],
          ),
        ],
      ),
    );

    if (!mounted || confirmar != true) return;

    await AuthService.cerrarSesion();

    if (!mounted) return;

    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => const AuthGate(mostrarAnimacionInicial: false),
      ),
      (route) => false,
    );
  }

  Future<void> borrarRegistros() async {
    if (!revisadoConfig || docenteId <= 0 || _borrandoDatos || !_hayDatosParaBorrar) return;
    String textoConfirmacion = '';
    bool habilitarBoton = false;
    final confirmacion = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              scrollable: true,
              insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
              ),
              title: const Text(
                'Borrar registros',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF01152E),
                ),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Se eliminarán todas tus asistencias, sesiones de clase, grupos y padrones. Tu sesión de acceso permanecerá abierta.\n'
                      'Esta acción no se puede deshacer.\n\n'
                      'Escribe ELIMINAR para continuar.',
                      style: TextStyle(color: Color(0xFF5B6573), fontSize: 15),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      autofocus: true,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => FocusScope.of(dialogContext).unfocus(),
                      onChanged: (value) {
                        textoConfirmacion = value;

                        final nuevoEstado =
                            textoConfirmacion.trim().toUpperCase() == 'ELIMINAR';

                        if (nuevoEstado != habilitarBoton) {
                          setDialogState(() {
                            habilitarBoton = nuevoEstado;
                          });
                        }
                      },
                      decoration: const InputDecoration(
                        labelText: 'Confirmación',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 18),
                  ],
                ),
              ),
              actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
              actions: [Row(children: [
                Expanded(child: FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF01152E),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    minimumSize: const Size(0, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                  ),
                  child: const Text('Cancelar', textAlign: TextAlign.center),
                )),
                const SizedBox(width: 10),
                Expanded(child: FilledButton(
                  onPressed: habilitarBoton
                      ? () => Navigator.of(dialogContext).pop(true)
                      : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFE3C076),
                    foregroundColor: const Color(0xFF01152E),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    minimumSize: const Size(0, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                  ),
                  child: const Text('Eliminar', textAlign: TextAlign.center),
                )),
              ])],
            );
          },
        );
      },
    );
    if (!mounted || confirmacion != true || _borrandoDatos) return;
    setState(() => _borrandoDatos = true);
    try {
      if (await AuthService.obtenerDocenteIdInt() != docenteId) {
        throw StateError('La sesión cambió');
      }
      await LocalStorage.borrarTodosLosRegistros(docenteId: docenteId);
      await cargarResumen();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Se eliminaron tus datos académicos')),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No fue posible completar el borrado'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _borrandoDatos = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final hayRegistros = totalRegistros > 0;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Control de Asistencia'),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: abrirConfiguracion,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF01152E), Color(0xFF17325C)],
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.10),
                    blurRadius: 12,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: Column(
                children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Row(
                        children: [
                          const Icon(
                            Icons.person_outline,
                            color: Color(0xFFE3C076),
                            size: 22,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              primerNombreDocente.isEmpty
                                  ? 'Hola'
                                  : 'Hola, $primerNombreDocente',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    Container(
                      height: 1,
                      color: Colors.white.withValues(alpha: 0.18),
                    ),
                    const SizedBox(height: 16),
                  const Text(
                    'Sesiones registradas',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '$totalSesiones',
                    style: const TextStyle(
                      color: Color(0xFFE3C076),
                      fontSize: 40,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            _HomeActionCard(
              icon: Icons.qr_code_scanner,
              title: 'Tomar asistencia',
              subtitle: 'Registrar una nueva sesión escaneando códigos QR.',
              onTap: irAsistencia,
            ),
            const SizedBox(height: 12),
            _HomeActionCard(
              icon: Icons.list_alt,
              title: 'Ver asistencias',
              subtitle: 'Consultar sesiones anteriores registradas.',
              onTap: hayRegistros ? irVerAsistencias : null,
            ),
            const SizedBox(height: 12),
            _HomeActionCard(
              icon: Icons.bar_chart,
              title: 'Ver estadísticas por grupo',
              subtitle:
                  'Consultar asistencias, faltas y porcentajes por parcial.',
              onTap: hayRegistros ? irEstadisticas : null,
            ),
            const SizedBox(height: 12),
            _HomeActionCard(
                icon: Icons.sync,
                title: 'Sincronizar',
                subtitle: 'Función disponible próximamente.',
                onTap: mostrarSincronizacionNoDisponible,
              ),
            const SizedBox(height: 12),
            _HomeActionCard(
              icon: Icons.delete_forever,
              title: 'Borrar registros',
              subtitle: 'Eliminar asistencias, sesiones y grupos configurados.',
              onTap: revisadoConfig && !_borrandoDatos && _hayDatosParaBorrar
                  ? borrarRegistros : null,
              danger: true,
            ),
          ],
        ),
      ),
    );
  }
}


class _BienvenidaDialog extends StatefulWidget {
  final String nombre;

  const _BienvenidaDialog({
    required this.nombre,
  });

  @override
  State<_BienvenidaDialog> createState() => _BienvenidaDialogState();
}

class _BienvenidaDialogState extends State<_BienvenidaDialog>
    with TickerProviderStateMixin {
  late final AnimationController _entradaController;
  late final AnimationController _movimientoController;
  late final AnimationController _destelloController;
  late final AnimationController _haloController;

  late final Animation<double> _cardOpacity;
  late final Animation<double> _cardScale;
  late final Animation<Offset> _cardSlide;

  late final Animation<double> _logoOpacity;
  late final Animation<double> _logoScale;

  late final Animation<double> _emblemaOpacity;
  late final Animation<double> _emblemaScale;

  late final Animation<double> _tituloOpacity;
  late final Animation<Offset> _tituloSlide;

  late final Animation<double> _subtituloOpacity;
  late final Animation<Offset> _subtituloSlide;

  @override
  void initState() {
    super.initState();

    _entradaController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1750),
    );

    _movimientoController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2500),
    );

    _destelloController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1850),
    );

    _haloController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1350),
    );

    _cardOpacity = CurvedAnimation(
      parent: _entradaController,
      curve: const Interval(0.00, 0.28, curve: Curves.easeOut),
    );

    _cardScale = Tween<double>(
      begin: 0.74,
      end: 1,
    ).animate(
      CurvedAnimation(
        parent: _entradaController,
        curve: const Interval(0.00, 0.56, curve: Curves.easeOutBack),
      ),
    );

    _cardSlide = Tween<Offset>(
      begin: const Offset(0, 0.20),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entradaController,
        curve: const Interval(0.00, 0.52, curve: Curves.easeOutCubic),
      ),
    );

    _logoOpacity = Tween<double>(
      begin: 0,
      end: 0.22,
    ).animate(
      CurvedAnimation(
        parent: _entradaController,
        curve: const Interval(0.12, 0.66, curve: Curves.easeOut),
      ),
    );

    _logoScale = Tween<double>(
      begin: 1.24,
      end: 1,
    ).animate(
      CurvedAnimation(
        parent: _entradaController,
        curve: const Interval(0.10, 0.70, curve: Curves.easeOutCubic),
      ),
    );

    _emblemaOpacity = CurvedAnimation(
      parent: _entradaController,
      curve: const Interval(0.20, 0.56, curve: Curves.easeOut),
    );

    _emblemaScale = Tween<double>(
      begin: 0.42,
      end: 1,
    ).animate(
      CurvedAnimation(
        parent: _entradaController,
        curve: const Interval(0.18, 0.68, curve: Curves.elasticOut),
      ),
    );

    _tituloOpacity = CurvedAnimation(
      parent: _entradaController,
      curve: const Interval(0.48, 0.80, curve: Curves.easeOut),
    );

    _tituloSlide = Tween<Offset>(
      begin: const Offset(0, 0.30),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entradaController,
        curve: const Interval(0.46, 0.82, curve: Curves.easeOutCubic),
      ),
    );

    _subtituloOpacity = CurvedAnimation(
      parent: _entradaController,
      curve: const Interval(0.66, 1.00, curve: Curves.easeOut),
    );

    _subtituloSlide = Tween<Offset>(
      begin: const Offset(0, 0.30),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entradaController,
        curve: const Interval(0.64, 1.00, curve: Curves.easeOutCubic),
      ),
    );

    _entradaController.forward();

    Future<void>.delayed(const Duration(milliseconds: 800), () {
      if (!mounted) return;

      _movimientoController.repeat(reverse: true);
      _haloController.repeat(reverse: true);
      _destelloController.repeat();
    });

    Future<void>.delayed(const Duration(milliseconds: 6200), () {
      if (!mounted) return;
      Navigator.of(context).pop();
    });
  }

  @override
  void dispose() {
    _entradaController.dispose();
    _movimientoController.dispose();
    _destelloController.dispose();
    _haloController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final titulo = widget.nombre.isEmpty
        ? '¡Bienvenido!'
        : '¡Bienvenido, ${widget.nombre}!';

    return PopScope(
      canPop: false,
      child: Center(
        child: Material(
          color: Colors.transparent,
          child: FadeTransition(
            opacity: _cardOpacity,
            child: SlideTransition(
              position: _cardSlide,
              child: ScaleTransition(
                scale: _cardScale,
                child: AnimatedBuilder(
                  animation: _movimientoController,
                  builder: (context, child) {
                    final desplazamientoY =
                        (_movimientoController.value - 0.5) * 13;
                    final giro =
                        (_movimientoController.value - 0.5) * 0.014;

                    return Transform.translate(
                      offset: Offset(0, desplazamientoY),
                      child: Transform.rotate(
                        angle: giro,
                        child: child,
                      ),
                    );
                  },
                  child: Container(
                    width: double.infinity,
                    constraints: const BoxConstraints(maxWidth: 400),
                    margin: const EdgeInsets.symmetric(horizontal: 20),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(30),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.38),
                          blurRadius: 36,
                          offset: const Offset(0, 18),
                        ),
                        BoxShadow(
                          color: const Color(
                            0xFFE3C076,
                          ).withValues(alpha: 0.20),
                          blurRadius: 36,
                          spreadRadius: 3,
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(30),
                      child: Stack(
                        alignment: Alignment.topCenter,
                        children: [
                          Positioned.fill(
                            child: DecoratedBox(
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    Color(0xFF092143),
                                    Color(0xFF01152E),
                                    Color(0xFF000D1C),
                                  ],
                                ),
                              ),
                            ),
                          ),

                          // Águila y logo de fondo con más presencia y movimiento.
                          Positioned.fill(
                            child: AnimatedBuilder(
                              animation: Listenable.merge([
                                _entradaController,
                                _movimientoController,
                                _haloController,
                              ]),
                              builder: (context, child) {
                                final movimientoX =
                                    (_movimientoController.value - 0.5) * 20;
                                final movimientoY =
                                    (_movimientoController.value - 0.5) * 14;
                                final giro =
                                    (_movimientoController.value - 0.5) * 0.045;
                                final respiracion =
                                    1 + (_haloController.value * 0.045);

                                return Opacity(
                                  opacity: _logoOpacity.value,
                                  child: Transform.translate(
                                    offset: Offset(movimientoX, movimientoY),
                                    child: Transform.rotate(
                                      angle: giro,
                                      child: Transform.scale(
                                        scale:
                                            _logoScale.value * respiracion,
                                        child: child,
                                      ),
                                    ),
                                  ),
                                );
                              },
                              child: ShaderMask(
                                blendMode: BlendMode.dstIn,
                                shaderCallback: (rect) {
                                  return const RadialGradient(
                                    center: Alignment.center,
                                    radius: 0.82,
                                    colors: [
                                      Colors.white,
                                      Colors.white,
                                      Colors.transparent,
                                    ],
                                    stops: [0.0, 0.62, 1.0],
                                  ).createShader(rect);
                                },
                                child: Transform.scale(
                                  scale: 1.56,
                                  child: Image.asset(
                                    'assets/icon/icon.png',
                                    fit: BoxFit.cover,
                                    alignment: Alignment.center,
                                  ),
                                ),
                              ),
                            ),
                          ),

                          Positioned(
                            top: 22,
                            left: 24,
                            child: _BrilloPunto(
                              animation: _haloController,
                              size: 7,
                              delay: 0.0,
                            ),
                          ),
                          Positioned(
                            top: 54,
                            right: 30,
                            child: _BrilloPunto(
                              animation: _haloController,
                              size: 5,
                              delay: 0.35,
                            ),
                          ),
                          Positioned(
                            bottom: 38,
                            left: 38,
                            child: _BrilloPunto(
                              animation: _haloController,
                              size: 4,
                              delay: 0.68,
                            ),
                          ),
                          Positioned(
                            bottom: 62,
                            right: 42,
                            child: _BrilloPunto(
                              animation: _haloController,
                              size: 6,
                              delay: 0.82,
                            ),
                          ),

                          // Destello dorado repetido durante la bienvenida.
                          Positioned.fill(
                            child: IgnorePointer(
                              child: AnimatedBuilder(
                                animation: _destelloController,
                                builder: (context, child) {
                                  final ancho =
                                      MediaQuery.sizeOf(context).width;
                                  final desplazamiento =
                                      -ancho +
                                      (_destelloController.value * ancho * 2.5);

                                  return Transform.translate(
                                    offset: Offset(desplazamiento, 0),
                                    child: Transform.rotate(
                                      angle: -0.24,
                                      child: Align(
                                        alignment: Alignment.centerLeft,
                                        child: Container(
                                          width: 84,
                                          decoration: BoxDecoration(
                                            gradient: LinearGradient(
                                              colors: [
                                                Colors.transparent,
                                                const Color(
                                                  0xFFE3C076,
                                                ).withValues(alpha: 0.05),
                                                const Color(
                                                  0xFFF3D58B,
                                                ).withValues(alpha: 0.30),
                                                const Color(
                                                  0xFFE3C076,
                                                ).withValues(alpha: 0.05),
                                                Colors.transparent,
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),

                          Positioned.fill(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(30),
                                border: Border.all(
                                  color: const Color(0xFFE3C076),
                                  width: 1.8,
                                ),
                              ),
                            ),
                          ),

                          SizedBox(
                            width: double.infinity,
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(26, 30, 26, 30),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                FadeTransition(
                                  opacity: _emblemaOpacity,
                                  child: ScaleTransition(
                                    scale: _emblemaScale,
                                    child: AnimatedBuilder(
                                      animation: Listenable.merge([
                                        _movimientoController,
                                        _haloController,
                                      ]),
                                      builder: (context, child) {
                                        final movimiento =
                                            (_movimientoController.value -
                                                    0.5) *
                                                8;
                                        final giro =
                                            (_movimientoController.value -
                                                    0.5) *
                                                0.035;
                                        final escala =
                                            1 + (_haloController.value * 0.05);

                                        return Transform.translate(
                                          offset: Offset(0, movimiento),
                                          child: Transform.rotate(
                                            angle: giro,
                                            child: Transform.scale(
                                              scale: escala,
                                              child: child,
                                            ),
                                          ),
                                        );
                                      },
                                      child: Container(
                                        width: 132,
                                        height: 132,
                                        padding: const EdgeInsets.all(4),
                                        decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(28),
                                          gradient: const LinearGradient(
                                            begin: Alignment.topLeft,
                                            end: Alignment.bottomRight,
                                            colors: [
                                              Color(0xFFF4D98F),
                                              Color(0xFFE3C076),
                                              Color(0xFFB98930),
                                            ],
                                          ),
                                          boxShadow: [
                                            BoxShadow(
                                              color: const Color(
                                                0xFFE3C076,
                                              ).withValues(alpha: 0.46),
                                              blurRadius: 30,
                                              spreadRadius: 3,
                                            ),
                                          ],
                                        ),
                                        child: ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(24),
                                          child: Image.asset(
                                            'assets/icon/icon.png',
                                            fit: BoxFit.cover,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 24),
                                FadeTransition(
                                  opacity: _tituloOpacity,
                                  child: SlideTransition(
                                    position: _tituloSlide,
                                    child: Text(
                                      titulo,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 26,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.1,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                FadeTransition(
                                  opacity: _subtituloOpacity,
                                  child: SlideTransition(
                                    position: _subtituloSlide,
                                    child: Column(
                                      children: [
                                        AnimatedBuilder(
                                          animation: _haloController,
                                          builder: (context, child) {
                                            final ancho =
                                                48 +
                                                (_haloController.value * 24);

                                            return Container(
                                              width: ancho,
                                              height: 2,
                                              decoration: BoxDecoration(
                                                borderRadius:
                                                    BorderRadius.circular(999),
                                                color: const Color(0xFFE3C076),
                                                boxShadow: [
                                                  BoxShadow(
                                                    color: const Color(
                                                      0xFFE3C076,
                                                    ).withValues(alpha: 0.55),
                                                    blurRadius: 10,
                                                  ),
                                                ],
                                              ),
                                            );
                                          },
                                        ),
                                        const SizedBox(height: 13),
                                        const Text(
                                          'Tu sesión se inició correctamente.',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            color: Colors.white70,
                                            fontSize: 15,
                                            height: 1.35,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BrilloPunto extends StatelessWidget {
  final Animation<double> animation;
  final double size;
  final double delay;

  const _BrilloPunto({
    required this.animation,
    required this.size,
    required this.delay,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) {
        final valor = (animation.value + delay) % 1.0;
        final intensidad = 0.22 + (valor * 0.78);

        return Opacity(
          opacity: intensidad,
          child: Transform.scale(
            scale: 0.72 + (valor * 0.52),
            child: child,
          ),
        );
      },
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: const Color(0xFFE3C076),
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: const Color(0xFFE3C076).withValues(alpha: 0.72),
              blurRadius: 11,
              spreadRadius: 1,
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeActionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final bool danger;
  const _HomeActionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.danger = false,
  });
  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: danger
                        ? const Color(0xFFFFF1F0)
                        : const Color(0xFFFFF8E8),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    icon,
                    color: danger
                        ? const Color(0xFFD93025)
                        : const Color(0xFF01152E),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: Color(0xFF01152E),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFF5B6573),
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
      ),
    );
  }
}
