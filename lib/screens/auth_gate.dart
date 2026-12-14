import 'dart:async';

import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import 'login_page.dart';
import 'home_page.dart';

class AuthGate extends StatefulWidget {
  final bool mostrarAnimacionInicial;
  const AuthGate({super.key, this.mostrarAnimacionInicial = true});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  bool cargando = true;
  bool autenticado = false;
  bool mostrarBienvenida = false;
  bool error = false;
  bool _precargaIniciada = false;
  bool _primerFrameDiferido = false;

  static const _logo = AssetImage('assets/icon/icon.png');

  @override
  void initState() {
    super.initState();
    verificarSesion();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!widget.mostrarAnimacionInicial || _precargaIniciada) return;
    _precargaIniciada = true;
    // Conserva el arranque nativo hasta que el logo pueda pintarse en Flutter.
    WidgetsBinding.instance.deferFirstFrame();
    _primerFrameDiferido = true;
    unawaited(
      precacheImage(_logo, context, onError: (_, _) {}).whenComplete(
        _permitirPrimerFrame,
      ),
    );
  }

  void _permitirPrimerFrame() {
    if (!_primerFrameDiferido) return;
    _primerFrameDiferido = false;
    WidgetsBinding.instance.allowFirstFrame();
  }

  @override
  void dispose() {
    _permitirPrimerFrame();
    super.dispose();
  }

  Future<void> _esperarApertura() async {
    if (!widget.mostrarAnimacionInicial) return;
    await WidgetsBinding.instance.waitUntilFirstFrameRasterized;
    await Future<void>.delayed(const Duration(milliseconds: 2500));
  }

  Future<void> verificarSesion() async {
    final espera = _esperarApertura();
    try {
      final tieneSesion = await AuthService.tieneSesionActiva();
      await espera;
      if (!mounted) return;
      setState(() {
        autenticado = tieneSesion;
        cargando = false;
        error = false;
      });
    } catch (_) {
      await espera;
      if (!mounted) return;
      setState(() { cargando = false; error = true; });
    }
  }

  void marcarAutenticado() {
    setState(() {
      autenticado = true;
      mostrarBienvenida = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (error) {
      return Scaffold(body: Center(child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('No fue posible comprobar tu sesión.', textAlign: TextAlign.center),
          const SizedBox(height: 16),
          FilledButton(onPressed: () {
            setState(() { error = false; cargando = true; });
            verificarSesion();
          }, child: const Text('Reintentar')),
        ]),
      )));
    }
    if (cargando) {
      return widget.mostrarAnimacionInicial
          ? const _AperturaInstitucional()
          : const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!autenticado) {
      return LoginPage(onLoginCorrecto: marcarAutenticado);
    }
    return HomePage(mostrarBienvenida: mostrarBienvenida);
  }
}

class _AperturaInstitucional extends StatefulWidget {
  const _AperturaInstitucional();

  @override
  State<_AperturaInstitucional> createState() =>
      _AperturaInstitucionalState();
}

class _AperturaInstitucionalState extends State<_AperturaInstitucional> {
  static const _azul = Color(0xFF01152E);
  static const _dorado = Color(0xFFE3C076);
  bool _animar = false;

  @override
  void initState() {
    super.initState();
    // El primer fotograma debe coincidir con la pantalla nativa.
    unawaited(
      WidgetsBinding.instance.waitUntilFirstFrameRasterized.then((_) {
        if (!mounted) return;
        setState(() => _animar = true);
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final reducir = MediaQuery.disableAnimationsOf(context);
    return Scaffold(
      backgroundColor: _azul,
      body: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: _animar ? 1 : 0),
        duration: Duration(milliseconds: reducir ? 0 : 1900),
        curve: Curves.easeOutCubic,
        builder: (context, valor, child) {
          return Stack(
            fit: StackFit.expand,
            children: [
              Opacity(
                opacity: valor,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: Alignment(0, -0.35),
                      radius: 1.05,
                      colors: [Color(0xFF21466C), _azul],
                    ),
                  ),
                ),
              ),
              SafeArea(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 16,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Siempre visible: 120 dp al inicio, igual que Android.
                        Container(
                          width: 120 + 24 * valor,
                          height: 120 + 24 * valor,
                          padding: EdgeInsets.all(12 * valor),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(32),
                            color: Colors.white.withValues(alpha: 0.08 * valor),
                            boxShadow: [
                              BoxShadow(
                                color: _dorado.withValues(alpha: 0.13 * valor),
                                blurRadius: 34 * valor,
                              ),
                            ],
                          ),
                          foregroundDecoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(32),
                            border: Border.all(
                              color: _dorado.withValues(alpha: 0.6 * valor),
                            ),
                          ),
                          child: Image(
                            image: _AuthGateState._logo,
                            fit: BoxFit.contain,
                            errorBuilder: (context, error, stackTrace) =>
                                const Icon(
                                  Icons.qr_code_scanner,
                                  color: _dorado,
                                  size: 82,
                                ),
                          ),
                        ),
                        // Al revelar el texto, el logo sube de manera continua.
                        ClipRect(
                          child: Align(
                            alignment: Alignment.topCenter,
                            heightFactor: valor,
                            child: Opacity(
                              opacity: valor,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const SizedBox(height: 24),
                                  const Text(
                                    'ASISTENCIA UAP',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 27,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 1.8,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  const Text(
                                    'Unidad Académica de Preparatoria',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: _dorado,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  const Text(
                                    'Universidad Autónoma de Zacatecas',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: Colors.white70,
                                      fontSize: 12,
                                    ),
                                  ),
                                  const SizedBox(height: 32),
                                  SizedBox(
                                    width: 150,
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: LinearProgressIndicator(
                                        value: valor,
                                        minHeight: 3,
                                        color: _dorado,
                                        backgroundColor: Colors.white12,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
