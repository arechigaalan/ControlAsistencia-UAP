import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

class AuthService {
  static const _storage = FlutterSecureStorage();

  static const String _docenteIdKey = 'docente_id';
  static const String _usuarioKey = 'usuario';
  static const String _nombreDocenteKey = 'nombre_docente';
  static const String _sessionVersionKey = 'session_version';

  static const String _currentSessionVersion = 'sinmes_web_v1';

  static final Uri _loginUri = Uri.https(
    'sinmes.uap.uaz.edu.mx',
    '/app/',
  );

  static const Duration _requestTimeout = Duration(seconds: 15);
  static const int _maxResponseBytes = 16 * 1024;

  static Future<bool> tieneSesionActiva() async {
    final docenteId = await obtenerDocenteIdInt();
    final usuario = (await obtenerUsuario())?.trim() ?? '';
    final nombre = (await obtenerNombreDocente())?.trim() ?? '';
    final version = await _storage.read(key: _sessionVersionKey);

    final sesionValida =
        docenteId > 0 &&
        usuario.isNotEmpty &&
        nombre.isNotEmpty &&
        version == _currentSessionVersion;

    if (!sesionValida) {
      await cerrarSesion();
    }

    return sesionValida;
  }

  static Future<String?> obtenerDocenteId() {
    return _storage.read(key: _docenteIdKey);
  }

  static Future<int> obtenerDocenteIdInt() async {
    final id = await obtenerDocenteId();
    return int.tryParse(id ?? '') ?? 0;
  }

  static Future<String?> obtenerUsuario() {
    return _storage.read(key: _usuarioKey);
  }

  static Future<String?> obtenerNombreDocente() {
    return _storage.read(key: _nombreDocenteKey);
  }

  static Future<void> guardarSesion({
    required int docenteId,
    required String usuario,
    required String nombreDocente,
  }) async {
    if (docenteId <= 0 ||
        usuario.trim().isEmpty ||
        nombreDocente.trim().isEmpty) {
      throw const FormatException('Datos de sesión inválidos.');
    }

    // La versión funciona como indicador de que todas las escrituras terminaron.
    await cerrarSesion();
    await _storage.write(
      key: _docenteIdKey,
      value: docenteId.toString(),
    );
    await _storage.write(
      key: _usuarioKey,
      value: usuario.trim(),
    );
    await _storage.write(
      key: _nombreDocenteKey,
      value: nombreDocente.trim(),
    );
    await _storage.write(
      key: _sessionVersionKey,
      value: _currentSessionVersion,
    );
  }

  static Future<void> cerrarSesion() async {
    // Se elimina primero la versión para invalidar inmediatamente la sesión.
    await _storage.delete(key: _sessionVersionKey);
    await _storage.delete(key: _docenteIdKey);
    await _storage.delete(key: _usuarioKey);
    await _storage.delete(key: _nombreDocenteKey);
  }

  static Future<LoginResult> login({
    required String usuario,
    required String password,
  }) async {
    final usuarioLimpio = usuario.trim();

    if (usuarioLimpio.isEmpty || password.isEmpty) {
      return LoginResult.error('Ingresa usuario y contraseña.');
    }

    // El protocolo del servidor concatena ambos valores mediante "::".
    // Se evita un usuario ambiguo; la contraseña se conserva exactamente.
    if (usuarioLimpio.contains('::')) {
      return LoginResult.error('El usuario contiene caracteres no válidos.');
    }

    final client = http.Client();

    try {
      final request = http.Request('POST', _loginUri)
        ..followRedirects = false
        ..maxRedirects = 0
        ..headers.addAll(const {
          'Accept': 'application/json, text/plain;q=0.9',
          'Cache-Control': 'no-store',
          'Pragma': 'no-cache',
        })
        ..bodyFields = {
          'api': 'Y2hlY2tMb2dpbg==',
          'usu': '$usuarioLimpio::$password',
          'sid': 'saa',
        };

      final streamedResponse = await client
          .send(request)
          .timeout(_requestTimeout);

      if (streamedResponse.isRedirect ||
          (streamedResponse.statusCode >= 300 &&
              streamedResponse.statusCode < 400)) {
        return LoginResult.error(
          'No fue posible establecer una conexión segura con el sistema.',
        );
      }

      if (streamedResponse.statusCode == 401 ||
          streamedResponse.statusCode == 403) {
        await _descartarRespuesta(streamedResponse);
        return LoginResult.error('Usuario o contraseña incorrectos.');
      }

      if (streamedResponse.statusCode != 200) {
        await _descartarRespuesta(streamedResponse);
        return LoginResult.error(
          'El sistema no está disponible en este momento.',
        );
      }

      final body = await _leerRespuestaLimitada(streamedResponse);

      if (body == '-1') {
        return LoginResult.error('Usuario o contraseña incorrectos.');
      }

      final dynamic decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) {
        return LoginResult.error('El sistema devolvió una respuesta inválida.');
      }

      final id = decoded['id'];
      final login = decoded['login'];
      final nombre = decoded['nom'];

      if (id is! int ||
          id <= 0 ||
          login is! String ||
          login.trim().isEmpty ||
          nombre is! String ||
          nombre.trim().isEmpty) {
        return LoginResult.error('El sistema devolvió una respuesta inválida.');
      }

      await guardarSesion(
        docenteId: id,
        usuario: login,
        nombreDocente: nombre,
      );

      return LoginResult.ok(
        docenteId: id,
        usuario: login.trim(),
        nombreDocente: nombre.trim(),
      );
    } on TimeoutException {
      return LoginResult.error(
        'La conexión tardó demasiado. Intenta nuevamente.',
      );
    } on FormatException {
      return LoginResult.error('El sistema devolvió una respuesta inválida.');
    } on http.ClientException {
      return LoginResult.error(
        'No fue posible conectarse con el sistema.',
      );
    } catch (_) {
      return LoginResult.error(
        'No fue posible iniciar sesión en este momento.',
      );
    } finally {
      client.close();
    }
  }

  static Future<String> _leerRespuestaLimitada(
    http.StreamedResponse response,
  ) async {
    final contentLength = response.contentLength;
    if (contentLength != null && contentLength > _maxResponseBytes) {
      throw const FormatException('Respuesta demasiado grande.');
    }

    final bytes = <int>[];

    await for (final chunk in response.stream.timeout(_requestTimeout)) {
      if (bytes.length + chunk.length > _maxResponseBytes) {
        throw const FormatException('Respuesta demasiado grande.');
      }
      bytes.addAll(chunk);
    }

    return utf8.decode(bytes, allowMalformed: false).trim();
  }

  static Future<void> _descartarRespuesta(
    http.StreamedResponse response,
  ) async {
    try {
      await response.stream.drain<void>().timeout(_requestTimeout);
    } catch (_) {
      // No se conserva ni se muestra el cuerpo de una respuesta de error.
    }
  }
}

class LoginResult {
  final bool success;
  final String? message;
  final int? docenteId;
  final String? usuario;
  final String? nombreDocente;

  const LoginResult._({
    required this.success,
    this.message,
    this.docenteId,
    this.usuario,
    this.nombreDocente,
  });

  factory LoginResult.ok({
    required int docenteId,
    required String usuario,
    required String nombreDocente,
  }) {
    return LoginResult._(
      success: true,
      docenteId: docenteId,
      usuario: usuario,
      nombreDocente: nombreDocente,
    );
  }

  factory LoginResult.error(String message) {
    return LoginResult._(
      success: false,
      message: message,
    );
  }
}
