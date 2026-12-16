import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../models/alumno.dart';
import '../models/grupo_docente.dart';
import '../models/materia.dart';
import '../models/padron_alumno.dart';
import '../models/registro_asistencia.dart';
import '../models/resumen_asistencia_grupo.dart';
import '../models/session_data.dart';
import 'database_service.dart';


class LocalStorage {
  static String _currentSessionKey(int docenteId) =>
      docenteId > 0 ? 'current_session_id_$docenteId' : 'current_session_id';

  static String _ultimoCodigoKey(int docenteId) =>
      docenteId > 0 ? 'ultimo_codigo_$docenteId' : 'ultimo_codigo';

  static String _materiasDocenteKey(int docenteId) =>
      docenteId > 0 ? 'materias_docente_$docenteId' : 'materias_docente';

  static Future<void> guardarSesion(SessionData sesion) async {
    final db = await DatabaseService.database;

    await db.insert(
      'sesiones',
      sesion.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );

    await db.insert('app_state', {
      'key': _currentSessionKey(sesion.docenteId),
      'value': sesion.sessionId,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static Future<SessionData?> obtenerSesion({int docenteId = 0}) async {
    final db = await DatabaseService.database;

    var state = await db.query(
      'app_state',
      where: 'key = ?',
      whereArgs: [_currentSessionKey(docenteId)],
      limit: 1,
    );

    // Compatibilidad: antes de v9 la sesión actual se guardaba con una clave
    // global. Solo se adopta si existen registros de esa sesión del docente.
    if (state.isEmpty && docenteId > 0) {
      final legacy = await db.query(
        'app_state',
        where: 'key = ?',
        whereArgs: ['current_session_id'],
        limit: 1,
      );
      if (legacy.isNotEmpty) {
        final legacyId = (legacy.first['value'] ?? '').toString();
        final propios = await db.rawQuery(
          'SELECT COUNT(*) AS total FROM registros WHERE session_id = ? AND docente_id = ?',
          [legacyId, docenteId],
        );
        final value = propios.first['total'];
        final total = value is int ? value : int.tryParse('$value') ?? 0;
        if (total > 0) {
          await db.insert('app_state', {
            'key': _currentSessionKey(docenteId),
            'value': legacyId,
          }, conflictAlgorithm: ConflictAlgorithm.replace);
          state = legacy;
        }
      }
    }

    if (state.isEmpty) return null;
    final sessionId = (state.first['value'] ?? '').toString();
    if (sessionId.isEmpty) return null;

    final rows = await db.query(
      'sesiones',
      where: 'session_id = ?',
      whereArgs: [sessionId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return SessionData.fromMap(rows.first);
  }


  static Future<void> guardarMateriasDocente(
    List<Materia> materias, {
    int docenteId = 0,
  }) async {
    final db = await DatabaseService.database;
    final value = json.encode(materias.map((m) => m.toMap()).toList());
    await db.insert('app_state', {
      'key': _materiasDocenteKey(docenteId),
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static Future<List<Materia>> obtenerMateriasDocente({int docenteId = 0}) async {
    final db = await DatabaseService.database;
    final key = _materiasDocenteKey(docenteId);
    var rows = await db.query(
      'app_state',
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );

    // Compatibilidad con la selección global usada antes de separar usuarios.
    if (rows.isEmpty && docenteId > 0) {
      final propios = await db.rawQuery(
        'SELECT COUNT(*) AS total FROM registros WHERE docente_id = ?',
        [docenteId],
      );
      final valueTotal = propios.first['total'];
      final totalPropios = valueTotal is int
          ? valueTotal
          : int.tryParse('$valueTotal') ?? 0;

      // La clave global antigua solo se adopta para un docente que ya tiene
      // registros propios en este dispositivo. Así un segundo usuario nuevo
      // no hereda accidentalmente las materias del primero.
      if (totalPropios > 0) {
        final legacy = await db.query(
          'app_state',
          where: 'key = ?',
          whereArgs: ['materias_docente'],
          limit: 1,
        );
        if (legacy.isNotEmpty) {
          final value = (legacy.first['value'] ?? '').toString();
          if (value.isNotEmpty) {
            await db.insert('app_state', {
              'key': key,
              'value': value,
            }, conflictAlgorithm: ConflictAlgorithm.replace);
            rows = legacy;
          }
        }
      }
    }

    if (rows.isEmpty) return [];
    final value = (rows.first['value'] ?? '').toString();
    if (value.isEmpty) return [];
    try {
      final data = json.decode(value) as List<dynamic>;
      return data
          .map((item) => Materia.fromMap(Map<String, dynamic>.from(item as Map)))
          .where((m) => m.clave.isNotEmpty && m.nombre.isNotEmpty)
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<bool> materiasDocenteConfiguradas({int docenteId = 0}) async {
    final materias = await obtenerMateriasDocente(docenteId: docenteId);
    return materias.isNotEmpty;
  }

  static Future<SessionData?> obtenerSesionPorId(String sessionId) async {
    final db = await DatabaseService.database;

    final rows = await db.query(
      'sesiones',
      where: 'session_id = ?',
      whereArgs: [sessionId],
      limit: 1,
    );

    if (rows.isEmpty) return null;
    return SessionData.fromMap(rows.first);
  }

  static Future<void> quitarJustificacionManual({
    required String sessionId,
    required String curp,
  }) async {
    final db = await DatabaseService.database;

    await db.delete(
      'registros',
      where: '''
        session_id = ?
        AND curp = ?
        AND tipo_registro = ?
        AND codigo = ?
      ''',
      whereArgs: [
        sessionId,
        curp,
        'justificada',
        'JUSTIFICACION_MANUAL',
      ],
    );
  }

  static Future<void> guardarUltimoCodigo(String codigo, {int docenteId = 0}) async {
    final db = await DatabaseService.database;

    await db.insert('app_state', {
      'key': _ultimoCodigoKey(docenteId),
      'value': codigo,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static Future<String> obtenerUltimoCodigo({int docenteId = 0}) async {
    final db = await DatabaseService.database;

    final rows = await db.query(
      'app_state',
      where: 'key = ?',
      whereArgs: [_ultimoCodigoKey(docenteId)],
      limit: 1,
    );

    if (rows.isEmpty) return '';
    return (rows.first['value'] ?? '').toString();
  }

  /// La identidad, el padrón y el registro se guardan en una sola transacción.
  static Future<void> guardarRegistro(RegistroAsistencia registro) async {
    final db = await DatabaseService.database;
    final curp = registro.curp.trim().toUpperCase();
    final identificador = registro.matricula.trim();
    await db.transaction((txn) async {
      bool incorporar = false;
      if (registro.grupoDocenteId > 0) {
        final grupos = await txn.query('grupos_docente',
          where: 'id = ? AND docente_id = ?',
          whereArgs: [registro.grupoDocenteId, registro.docenteId], limit: 1);
        if (grupos.isEmpty || registro.docenteId <= 0 || curp.isEmpty) {
          throw StateError('Asignación o identidad inválida.');
        }
        incorporar = grupos.first['activo'] == 1;
      }
      await txn.insert('alumnos', {
        'curp': curp,
        'nombre': registro.nombre,
        'matricula': identificador,
        'identificador': identificador,
        'plantel': registro.plantel,
        'semestre': registro.semestre,
        'grupo': registro.grupo,
        'turno': registro.turno,
        'modalidad': registro.modalidad,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
      // Una credencial antigua de aspirante nunca reemplaza una matrícula.
      await txn.rawUpdate('''UPDATE alumnos SET nombre = ?,
        matricula = CASE WHEN length(?) = 8 OR length(matricula) <> 8
          THEN CASE WHEN ? <> '' THEN ? ELSE matricula END ELSE matricula END,
        identificador = CASE WHEN length(?) = 8 OR length(identificador) <> 8
          THEN CASE WHEN ? <> '' THEN ? ELSE identificador END ELSE identificador END
        WHERE curp = ?''', [registro.nombre, identificador, identificador,
          identificador, identificador, identificador, identificador, curp]);
      await txn.insert('registros', {...registro.toMap(), 'curp': curp},
        conflictAlgorithm: ConflictAlgorithm.replace);
      if (incorporar) {
        await _incorporarPadron(txn, registro.docenteId, registro.grupoDocenteId,
          curp, DateTime.now().toIso8601String());
      }
    });
  }

  static Future<void> _incorporarPadron(DatabaseExecutor db, int docenteId,
      int grupoId, String curp, String fecha) async {
    await db.insert('padron_grupo_materia', {
      'docente_id': docenteId, 'grupo_docente_id': grupoId, 'curp': curp,
      'activo': 1, 'fecha_alta': fecha, 'fecha_baja': null,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
    await db.update('padron_grupo_materia', {
      'activo': 1, 'fecha_baja': null,
    }, where: 'docente_id = ? AND grupo_docente_id = ? AND curp = ? AND activo = 0',
      whereArgs: [docenteId, grupoId, curp]);
  }

  /// Repara registros históricos que quedaron con docente_id = 0 cuando
  /// la sesión contiene al menos un registro con un único docente conocido.
  /// No asigna registros ambiguos ni modifica asistencias que ya tienen dueño.
  static Future<int> repararRegistrosLegadoPorSesion() async {
    final db = await DatabaseService.database;

    return db.transaction((txn) async {
      final sesiones = await txn.rawQuery('''
        SELECT session_id, MIN(docente_id) AS docente_id
        FROM registros
        WHERE docente_id > 0
        GROUP BY session_id
        HAVING COUNT(DISTINCT docente_id) = 1
      ''');

      var actualizados = 0;

      for (final row in sesiones) {
        final sessionId = (row['session_id'] ?? '').toString();
        final valorDocente = row['docente_id'];
        final docenteId = valorDocente is int
            ? valorDocente
            : int.tryParse('$valorDocente') ?? 0;

        if (sessionId.isEmpty || docenteId <= 0) continue;

        actualizados += await txn.update(
          'registros',
          {'docente_id': docenteId},
          where: 'session_id = ? AND docente_id = 0',
          whereArgs: [sessionId],
        );

        await txn.update(
          'sesiones',
          {'docente_id': docenteId},
          where: 'session_id = ? AND (docente_id IS NULL OR docente_id = 0)',
          whereArgs: [sessionId],
        );
      }

      return actualizados;
    });
  }

  static Future<int> contarRegistrosSinDocente() async {
    final db = await DatabaseService.database;
    final result = await db.rawQuery('''
      SELECT COUNT(*) AS total
      FROM registros
      WHERE docente_id IS NULL OR docente_id = 0
    ''');

    final value = result.first['total'];
    return value is int ? value : int.tryParse('$value') ?? 0;
  }

  /// Asociación explícita para registros antiguos cuyo propietario no puede
  /// deducirse de forma segura. Debe llamarse únicamente tras confirmación
  /// del docente autenticado.
  static Future<int> asignarRegistrosSinDocente({required int docenteId}) async {
    if (docenteId <= 0) return 0;

    final db = await DatabaseService.database;

    return db.transaction((txn) async {
      final sesiones = await txn.rawQuery('''
        SELECT DISTINCT session_id
        FROM registros
        WHERE docente_id IS NULL OR docente_id = 0
      ''');

      final actualizados = await txn.update(
        'registros',
        {'docente_id': docenteId},
        where: 'docente_id IS NULL OR docente_id = 0',
      );

      for (final row in sesiones) {
        final sessionId = (row['session_id'] ?? '').toString();
        if (sessionId.isEmpty) continue;

        final propietarios = await txn.rawQuery('''
          SELECT COUNT(DISTINCT docente_id) AS total,
                 MIN(docente_id) AS docente_id
          FROM registros
          WHERE session_id = ? AND docente_id > 0
        ''', [sessionId]);

        final totalValue = propietarios.first['total'];
        final total = totalValue is int
            ? totalValue
            : int.tryParse('$totalValue') ?? 0;
        final ownerValue = propietarios.first['docente_id'];
        final ownerId = ownerValue is int
            ? ownerValue
            : int.tryParse('$ownerValue') ?? 0;

        if (total == 1 && ownerId == docenteId) {
          await txn.update(
            'sesiones',
            {'docente_id': docenteId},
            where: 'session_id = ? AND (docente_id IS NULL OR docente_id = 0)',
            whereArgs: [sessionId],
          );
        }
      }

      return actualizados;
    });
  }

  static Future<List<RegistroAsistencia>> obtenerTodosLosRegistros({required int docenteId}) async {
    final db = await DatabaseService.database;
    final rows = await db.query(
      'registros',
      where: 'docente_id = ?',
      whereArgs: [docenteId],
      orderBy: 'fecha_hora_escaneo ASC',
    );
    return rows.map(RegistroAsistencia.fromMap).toList();
  }

  static Future<List<RegistroAsistencia>> obtenerRegistrosPorSesion(
    String sessionId, {
    int? docenteId,
  }) async {
    final db = await DatabaseService.database;
    final rows = await db.query(
      'registros',
      where: docenteId == null ? 'session_id = ?' : 'session_id = ? AND docente_id = ?',
      whereArgs: docenteId == null ? [sessionId] : [sessionId, docenteId],
      orderBy: 'fecha_hora_escaneo ASC',
    );
    return rows.map(RegistroAsistencia.fromMap).toList();
  }

  static Future<void> eliminarRegistroPorId(String idRegistro, {int? docenteId}) async {
    final db = await DatabaseService.database;
    await db.delete(
      'registros',
      where: docenteId == null ? 'id_registro = ?' : 'id_registro = ? AND docente_id = ?',
      whereArgs: docenteId == null ? [idRegistro] : [idRegistro, docenteId],
    );
  }

  static Future<int> contarRegistros({required int docenteId}) async {
    final db = await DatabaseService.database;
    final result = await db.rawQuery(
      'SELECT COUNT(*) AS total FROM registros WHERE docente_id = ?',
      [docenteId],
    );
    final value = result.first['total'];
    return value is int ? value : int.tryParse('$value') ?? 0;
  }

  static Future<int> contarSesiones({required int docenteId}) async {
    final db = await DatabaseService.database;
    final result = await db.rawQuery(
      'SELECT COUNT(DISTINCT session_id) AS total FROM registros WHERE docente_id = ?',
      [docenteId],
    );
    final value = result.first['total'];
    return value is int ? value : int.tryParse('$value') ?? 0;
  }

  /// Incluye datos académicos que no aparecen en el contador de asistencias.
  static Future<bool> tieneDatosParaBorrar({required int docenteId}) async {
    if (docenteId <= 0) return false;
    final db = await DatabaseService.database;
    final rows = await db.rawQuery('''
      SELECT (
        EXISTS (SELECT 1 FROM registros WHERE docente_id = ?)
        OR EXISTS (SELECT 1 FROM grupos_docente WHERE docente_id = ?)
        OR EXISTS (SELECT 1 FROM padron_grupo_materia WHERE docente_id = ?)
        OR EXISTS (
          SELECT 1 FROM sesiones s
          WHERE s.docente_id = ? OR (
            COALESCE(s.docente_id, 0) = 0 AND (
              s.grupo_docente_id IN (SELECT id FROM grupos_docente WHERE docente_id = ?)
              OR s.session_id IN (SELECT value FROM app_state WHERE key = ?)
            )
          )
        )
      ) AS hay_datos
    ''', [docenteId, docenteId, docenteId, docenteId, docenteId,
      _currentSessionKey(docenteId)]);
    if (rows.first['hay_datos'] == 1) return true;
    // Sin adoptar la configuración global ni considerar el marcador vacío.
    final configuracion = await db.query('app_state',
      columns: ['value'],
      where: 'key = ?', whereArgs: [_materiasDocenteKey(docenteId)], limit: 1);
    if (configuracion.isEmpty) return false;
    final valor = (configuracion.first['value'] ?? '').toString().trim();
    if (valor.isEmpty) return false;
    try {
      final datos = json.decode(valor);
      return datos is List && datos.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Borra los datos académicos del docente, nunca su sesión de autenticación
  /// ni los datos de otros usuarios o el catálogo institucional compartido.
  static Future<void> borrarTodosLosRegistros({required int docenteId}) async {
    if (docenteId <= 0) throw ArgumentError('Docente inválido');
    final db = await DatabaseService.database;
    await db.transaction((txn) async {
      final sesiones = await txn.rawQuery(
        "SELECT session_id FROM sesiones WHERE docente_id = ? "
        "OR (COALESCE(docente_id, 0) = 0 AND ("
        "EXISTS (SELECT 1 FROM registros r WHERE r.session_id = sesiones.session_id AND r.docente_id = ?) "
        "OR grupo_docente_id IN (SELECT id FROM grupos_docente WHERE docente_id = ?) "
        "OR session_id IN (SELECT value FROM app_state WHERE key = ?)))",
        [docenteId, docenteId, docenteId, _currentSessionKey(docenteId)],
      );
      final ids = sesiones.map((r) => (r['session_id'] ?? '').toString()).toSet();
      await txn.delete('registros', where: 'docente_id = ?', whereArgs: [docenteId]);

      // Se conservan sesiones excepcionales que aún tengan registros ajenos
      // o sin propietario: no se elimina información de procedencia incierta.
      for (final id in ids) {
        final eliminadas = await txn.rawDelete(
          'DELETE FROM sesiones WHERE session_id = ? AND NOT EXISTS '
          '(SELECT 1 FROM registros WHERE session_id = ?)', [id, id]);
        if (eliminadas > 0) {
          final legado = await txn.delete('app_state',
            where: 'key = ? AND value = ?', whereArgs: ['current_session_id', id]);
          if (legado > 0) {
            await txn.delete('app_state', where: 'key = ?', whereArgs: ['ultimo_codigo']);
          }
        }
      }
      await txn.delete('padron_grupo_materia', where: 'docente_id = ?', whereArgs: [docenteId]);
      await txn.delete('grupos_docente', where: 'docente_id = ?', whereArgs: [docenteId]);
      await txn.delete('app_state', where: 'key IN (?, ?, ?)', whereArgs: [
        _currentSessionKey(docenteId), _ultimoCodigoKey(docenteId), _materiasDocenteKey(docenteId),
      ]);
      // Una lista vacía evita volver a heredar la selección global antigua.
      await txn.insert('app_state', {
        'key': _materiasDocenteKey(docenteId), 'value': '[]',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await txn.rawDelete('''
        DELETE FROM alumnos
        WHERE NOT EXISTS (SELECT 1 FROM registros r WHERE r.curp = alumnos.curp)
          AND NOT EXISTS (SELECT 1 FROM padron_grupo_materia p WHERE p.curp = alumnos.curp)
      ''');
    });
  }

  static Future<void> guardarCatalogoMaterias(List<Materia> materias) async {
  final db = await DatabaseService.database;
  final batch = db.batch();

  for (final materia in materias) {
    batch.insert(
      'materias',
      materia.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  await batch.commit(noResult: true);
}

static Future<List<Materia>> obtenerCatalogoMaterias() async {
  final db = await DatabaseService.database;

  final rows = await db.query(
    'materias',
    orderBy: 'CAST(semestre AS INTEGER) ASC, plan ASC, nombre ASC',
  );

  return rows.map(Materia.fromMap).toList();
}

static Future<bool> catalogoMateriasExiste() async {
  final db = await DatabaseService.database;

  final result = await db.rawQuery(
    'SELECT COUNT(*) AS total FROM materias',
  );

  final total = (result.first['total'] as int?) ?? 0;
  return total > 0;
}

static Future<void> reemplazarCatalogoMaterias(List<Materia> materias) async {
  final db = await DatabaseService.database;
  final batch = db.batch();

  batch.delete('materias');

  for (final materia in materias) {
    batch.insert(
      'materias',
      materia.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  await batch.commit(noResult: true);
}

static Future<void> guardarModoHorizontalExperimental(bool activo) async {
  final db = await DatabaseService.database;

  await db.insert(
    'app_state',
    {
      'key': 'modo_horizontal_experimental',
      'value': activo ? '1' : '0',
    },
    conflictAlgorithm: ConflictAlgorithm.replace,
  );
}

static Future<bool> obtenerModoHorizontalExperimental() async {
  final db = await DatabaseService.database;

  final rows = await db.query(
    'app_state',
    where: 'key = ?',
    whereArgs: ['modo_horizontal_experimental'],
    limit: 1,
  );

  if (rows.isEmpty) return false;

  return (rows.first['value'] ?? '0').toString() == '1';
}

static Future<void> eliminarSesionPorId(String sessionId) async {
  final db = await DatabaseService.database;

  await db.delete(
    'sesiones',
    where: 'session_id = ?',
    whereArgs: [sessionId],
  );

  await db.delete(
    'app_state',
    where: 'key = ? AND value = ?',
    whereArgs: ['current_session_id', sessionId],
  );
}

static Future<int> obtenerVersionCatalogoMaterias() async {
  final db = await DatabaseService.database;

  final rows = await db.query(
    'app_state',
    where: 'key = ?',
    whereArgs: ['materias_catalogo_version'],
    limit: 1,
  );

  if (rows.isEmpty) return 0;

  return int.tryParse((rows.first['value'] ?? '0').toString()) ?? 0;
}

static Future<void> actualizarMateriaSesionYRegistros({
  required String sessionId,
  required String materiaClave,
  required String materiaNombre,
  int? docenteId,
  int? grupoDocenteId,
}) async {
  final db = await DatabaseService.database;
  await db.transaction((txn) async {
    final anteriores = docenteId == null ? <Map<String, Object?>>[] :
      await txn.query('registros', where: 'session_id = ? AND docente_id = ?',
        whereArgs: [sessionId, docenteId]);
    await txn.update('sesiones', {
      'materia_clave': materiaClave,
      'materia_nombre': materiaNombre,
      'grupo_docente_id': ?grupoDocenteId,
    }, where: docenteId == null ? 'session_id = ?' : 'session_id = ? AND (docente_id = ? OR docente_id = 0)',
       whereArgs: docenteId == null ? [sessionId] : [sessionId, docenteId]);
    await txn.update('registros', {
      'materia_clave': materiaClave,
      'materia_nombre': materiaNombre,
      'grupo_docente_id': ?grupoDocenteId,
      'sincronizado': 0,
      'fecha_sincronizacion': null,
    }, where: docenteId == null ? 'session_id = ?' : 'session_id = ? AND docente_id = ?',
       whereArgs: docenteId == null ? [sessionId] : [sessionId, docenteId]);
    if (docenteId != null && grupoDocenteId != null) {
      await _reconciliarCambioMateria(txn, docenteId, anteriores, grupoDocenteId);
    }
  });
}

static Future<void> actualizarParcialSesionYRegistros({
  required String sessionId,
  required int parcial,
}) async {
  final db = await DatabaseService.database;

  await db.transaction((txn) async {
    await txn.update(
      'sesiones',
      {'parcial': parcial},
      where: 'session_id = ?',
      whereArgs: [sessionId],
    );

    await txn.update(
      'registros',
      {'parcial': parcial},
      where: 'session_id = ?',
      whereArgs: [sessionId],
    );
  });
}

static Future<void> eliminarAsistenciaManual({
  required String sessionId,
  required String curp,
}) async {
  final db = await DatabaseService.database;

  await db.delete(
    'registros',
    where: '''
      session_id = ?
      AND curp = ?
      AND tipo_registro = ?
    ''',
    whereArgs: [
      sessionId,
      curp,
      'asistencia',
    ],
  );
}

static Future<void> eliminarGrupoMateria({
  required int docenteId,
  required String plantel,
  required String semestre,
  required String grupo,
  required String turno,
  required String modalidad,
  required String materiaClave,
}) async {
  final db = await DatabaseService.database;

  await db.transaction((txn) async {
    final sesiones = await txn.rawQuery(
      '''
      SELECT DISTINCT session_id
      FROM registros
      WHERE docente_id = ?
        AND plantel = ?
        AND semestre = ?
        AND grupo = ?
        AND turno = ?
        AND modalidad = ?
        AND materia_clave = ?
      ''',
      [docenteId, plantel, semestre, grupo, turno, modalidad, materiaClave],
    );

    await txn.delete(
      'registros',
      where: '''
        docente_id = ?
        AND plantel = ?
        AND semestre = ?
        AND grupo = ?
        AND turno = ?
        AND modalidad = ?
        AND materia_clave = ?
      ''',
      whereArgs: [
        docenteId,
        plantel,
        semestre,
        grupo,
        turno,
        modalidad,
        materiaClave,
      ],
    );

    for (final row in sesiones) {
      final sessionId = (row['session_id'] ?? '').toString();
      if (sessionId.isEmpty) continue;
      final restantes = await txn.rawQuery(
        'SELECT COUNT(*) AS total FROM registros WHERE session_id = ?',
        [sessionId],
      );
      final value = restantes.first['total'];
      final total = value is int ? value : int.tryParse('$value') ?? 0;
      if (total == 0) {
        await txn.delete('sesiones', where: 'session_id = ?', whereArgs: [sessionId]);
      }
    }

    await txn.rawDelete('''DELETE FROM padron_grupo_materia
      WHERE docente_id = ? AND grupo_docente_id IN (
        SELECT id FROM grupos_docente WHERE docente_id = ? AND plantel = ?
        AND semestre = ? AND grupo = ? AND turno = ? AND modalidad = ? AND materia_clave = ?
      )''', [docenteId, docenteId, plantel.replaceFirst(RegExp(r'^Plantel '), ''),
      semestre, grupo, turno == '1' ? 'Matutino' : turno == '2' ? 'Vespertino' : turno == '4' ? 'Sabatino' : turno,
      modalidad == 'E' ? 'Escolarizado' : modalidad == 'S' ? 'Semiescolarizado' : modalidad, materiaClave]);

    await txn.rawDelete('''
      DELETE FROM alumnos
      WHERE curp NOT IN (SELECT DISTINCT curp FROM registros)
        AND curp NOT IN (SELECT DISTINCT curp FROM padron_grupo_materia)
    ''');
  });
}

static Future<int> actualizarMateriaGrupo({
  required int docenteId,
  required String plantel,
  required String semestre,
  required String grupo,
  required String turno,
  required String modalidad,
  required String materiaClaveActual,
  required String materiaClaveNueva,
  required String materiaNombreNueva,
}) async {
  final db = await DatabaseService.database;

  return db.transaction<int>((txn) async {
    final sesionesRows = await txn.rawQuery(
      '''
      SELECT DISTINCT session_id
      FROM registros
      WHERE docente_id = ?
        AND plantel = ?
        AND semestre = ?
        AND grupo = ?
        AND turno = ?
        AND modalidad = ?
        AND materia_clave = ?
      ''',
      [docenteId, plantel, semestre, grupo, turno, modalidad, materiaClaveActual],
    );

    final sessionIds = sesionesRows
        .map((row) => (row['session_id'] ?? '').toString())
        .where((id) => id.isNotEmpty)
        .toList();

    if (sessionIds.isEmpty) return 0;

    for (final sessionId in sessionIds) {
      final fueraDelGrupo = await txn.rawQuery(
        '''
        SELECT COUNT(*) AS total
        FROM registros
        WHERE session_id = ?
          AND docente_id = ?
          AND NOT (
            plantel = ?
            AND semestre = ?
            AND grupo = ?
            AND turno = ?
            AND modalidad = ?
            AND materia_clave = ?
          )
        ''',
        [sessionId, docenteId, plantel, semestre, grupo, turno, modalidad, materiaClaveActual],
      );

      final value = fueraDelGrupo.first['total'];
      final totalFuera = value is int ? value : int.tryParse('$value') ?? 0;
      if (totalFuera > 0) {
        throw StateError(
          'No se puede cambiar la materia porque una sesión contiene registros de más de un grupo.',
        );
      }
    }

    // El historial puede corregirse a una materia no configurada; no se
    // conserva un vínculo de grupo que contradiga esa corrección.
    final coincidencias = await txn.query('grupos_docente', columns: ['id'],
      where: 'docente_id = ? AND plantel = ? AND semestre = ? AND grupo = ? AND turno = ? AND modalidad = ? AND materia_clave = ? AND activo = 1',
      whereArgs: [docenteId, plantel.replaceFirst(RegExp(r'^Plantel '), ''), semestre, grupo,
        turno == '1' ? 'Matutino' : turno == '2' ? 'Vespertino' : turno == '4' ? 'Sabatino' : turno,
        modalidad == 'E' ? 'Escolarizado' : modalidad == 'S' ? 'Semiescolarizado' : modalidad,
        materiaClaveNueva], limit: 1);
    final nuevoGrupoId = coincidencias.isEmpty ? 0 : (coincidencias.first['id'] as int);

    final anteriores = await txn.query('registros',
      where: 'docente_id = ? AND plantel = ? AND semestre = ? AND grupo = ? AND turno = ? AND modalidad = ? AND materia_clave = ?',
      whereArgs: [docenteId, plantel, semestre, grupo, turno, modalidad, materiaClaveActual]);
    final registrosActualizados = await txn.update(
      'registros',
      {
        'materia_clave': materiaClaveNueva,
        'materia_nombre': materiaNombreNueva,
        'grupo_docente_id': nuevoGrupoId,
        'sincronizado': 0,
        'fecha_sincronizacion': null,
      },
      where: '''
        docente_id = ?
        AND plantel = ?
        AND semestre = ?
        AND grupo = ?
        AND turno = ?
        AND modalidad = ?
        AND materia_clave = ?
      ''',
      whereArgs: [
        docenteId,
        plantel,
        semestre,
        grupo,
        turno,
        modalidad,
        materiaClaveActual,
      ],
    );

    final placeholders = List.filled(sessionIds.length, '?').join(', ');
    await txn.rawUpdate(
      '''
      UPDATE sesiones
      SET materia_clave = ?, materia_nombre = ?, grupo_docente_id = ?
      WHERE session_id IN ($placeholders) AND (docente_id = ? OR docente_id = 0)
      ''',
      [materiaClaveNueva, materiaNombreNueva, nuevoGrupoId, ...sessionIds, docenteId],
    );

    await _reconciliarCambioMateria(txn, docenteId, anteriores, nuevoGrupoId);
    return registrosActualizados;
  });
}

static Future<void> actualizarFechaSesionYRegistros({
  required String sessionId,
  required String fechaClase,
}) async {
  final db = await DatabaseService.database;

  await db.transaction((txn) async {
    await txn.update(
      'sesiones',
      {'fecha_clase': fechaClase},
      where: 'session_id = ?',
      whereArgs: [sessionId],
    );

    final registros = await txn.query(
      'registros',
      where: 'session_id = ?',
      whereArgs: [sessionId],
    );

    for (final r in registros) {
      final fechaHoraActual = (r['fecha_hora_escaneo'] ?? '').toString();

      String nuevaFechaHora = fechaClase;

      if (fechaHoraActual.length >= 16) {
        nuevaFechaHora = '$fechaClase ${fechaHoraActual.substring(11)}';
      }

      await txn.update(
        'registros',
        {
          'fecha_clase': fechaClase,
          'fecha_hora_escaneo': nuevaFechaHora,
        },
        where: 'id_registro = ?',
        whereArgs: [r['id_registro']],
      );
    }
  });
}

static Future<void> guardarVersionCatalogoMaterias(int version) async {
  final db = await DatabaseService.database;

  await db.insert(
    'app_state',
    {
      'key': 'materias_catalogo_version',
      'value': version.toString(),
    },
    conflictAlgorithm: ConflictAlgorithm.replace,
  );
}

static Future<List<Map<String, dynamic>>> obtenerAlumnosBasePorGrupo({
  required int docenteId,
  required String plantel,
  required String semestre,
  required String grupo,
  required String turno,
  required String modalidad,
  String? materiaClave,
}) async {
  final db = await DatabaseService.database;
  if (materiaClave != null && docenteId > 0) {
    final grupos = await db.query('grupos_docente',
      where: 'docente_id = ? AND activo = 1 AND plantel = ? AND semestre = ? AND grupo = ? AND turno = ? AND modalidad = ? AND materia_clave = ?',
      whereArgs: [docenteId, plantel.replaceFirst(RegExp(r'^Plantel '), ''), semestre,
        grupo, turno == '1' ? 'Matutino' : turno == '2' ? 'Vespertino' : turno == '4' ? 'Sabatino' : turno,
        modalidad == 'E' ? 'Escolarizado' : modalidad == 'S' ? 'Semiescolarizado' : modalidad, materiaClave], limit: 1);
    if (grupos.isNotEmpty) {
      final padron = await obtenerPadronGrupoMateria(docenteId: docenteId,
        grupoDocenteId: grupos.first['id'] as int);
      return padron.map((p) => <String, dynamic>{
        'curp': p.curp, 'nombre': p.alumno?.nombre ?? '',
        'matricula': p.alumno?.identificador ?? '', 'plantel': plantel,
        'semestre': semestre, 'grupo': grupo, 'turno': turno, 'modalidad': modalidad,
      }).toList();
    }
  }
  return db.rawQuery(
    '''
    SELECT DISTINCT curp, nombre, matricula, plantel, semestre, grupo, turno, modalidad
    FROM registros
    WHERE docente_id = ?
      AND plantel = ?
      AND semestre = ?
      AND grupo = ?
      AND turno = ?
      AND modalidad = ?
      AND (? IS NULL OR materia_clave = ?)
    ORDER BY nombre ASC
    ''',
    [docenteId, plantel, semestre, grupo, turno, modalidad, materiaClave, materiaClave],
  );
}

  // =========================
  // ESTADÍSTICAS
  // =========================

  /// Lee el padrón y todos los registros de una asignación en la misma
  /// transacción. La pantalla y las exportaciones comparten el resultado.
  static Future<ResumenAsistenciaGrupo> obtenerResumenAsistenciaGrupo({
    required int docenteId, int? grupoDocenteId,
    required String plantel, required String semestre, required String grupo,
    required String turno, required String modalidad, required String materiaClave,
    int? parcial,
  }) async {
    if (docenteId <= 0) throw ArgumentError('Docente inválido');
    final db = await DatabaseService.database;
    return db.transaction((txn) async {
      final padron = <Map<String, dynamic>>[];
      final List<Map<String, Object?>> rows;
      const validos = "LOWER(TRIM(tipo_registro)) IN ('asistencia', 'justificada') "
          "AND TRIM(curp) <> '' AND TRIM(session_id) <> '' AND parcial BETWEEN 1 AND 5";
      if (grupoDocenteId != null && grupoDocenteId > 0) {
        final asignacion = await _grupoPropio(txn, docenteId, grupoDocenteId);
        await _recuperarPadron(txn, asignacion);
        padron.addAll(await txn.rawQuery('''
          SELECT p.curp, a.nombre,
            COALESCE(NULLIF(a.identificador, ''), a.matricula) AS matricula
          FROM padron_grupo_materia p JOIN alumnos a ON a.curp = p.curp
          WHERE p.docente_id = ? AND p.grupo_docente_id = ?
          ${asignacion.activo ? 'AND p.activo = 1' : ''}
          ''', [docenteId, grupoDocenteId]));
        rows = await txn.query('registros',
          where: '($_filtroRegistrosPadron) AND $validos',
          whereArgs: _argsRegistrosPadron(asignacion));
      } else {
        rows = await txn.query('registros', where: '''docente_id = ?
          AND COALESCE(grupo_docente_id, 0) = 0 AND plantel = ? AND semestre = ?
          AND grupo = ? AND turno = ? AND modalidad = ? AND materia_clave = ?
          AND $validos''', whereArgs: [docenteId, plantel, semestre, grupo,
          turno, modalidad, materiaClave]);
      }
      return ResumenAsistenciaGrupo.calcular(
        registros: rows.map(RegistroAsistencia.fromMap).toList(),
        padron: padron, parcial: parcial);
    });
  }

  static Future<List<Map<String, dynamic>>> obtenerGruposDetectados({required int docenteId}) async {
    final db = await DatabaseService.database;
    return db.rawQuery('''
      SELECT plantel, semestre, grupo, turno, modalidad,
             materia_clave, materia_nombre,
             COUNT(DISTINCT curp) AS total_alumnos
      FROM registros
      WHERE docente_id = ?
      GROUP BY plantel, semestre, grupo, turno, modalidad, materia_clave, materia_nombre
      ORDER BY plantel ASC, semestre ASC, grupo ASC, turno ASC, modalidad ASC, materia_nombre ASC
    ''', [docenteId]);
  }

  static Future<List<Map<String, dynamic>>> obtenerAlumnosPorGrupo({
    required int docenteId,
    required String plantel,
    required String semestre,
    required String grupo,
    required String turno,
    required String modalidad,
    required String materiaClave,
  }) async {
    return obtenerAlumnosBasePorGrupo(docenteId: docenteId, plantel: plantel,
      semestre: semestre, grupo: grupo, turno: turno, modalidad: modalidad,
      materiaClave: materiaClave);
  }

static Future<void> eliminarSesionYRegistros(String sessionId) async {
  final db = await DatabaseService.database;

  await db.transaction((txn) async {
    await txn.delete(
      'registros',
      where: 'session_id = ?',
      whereArgs: [sessionId],
    );

    await txn.delete(
      'sesiones',
      where: 'session_id = ?',
      whereArgs: [sessionId],
    );

    await txn.delete(
      'app_state',
      where: 'key = ? AND value = ?',
      whereArgs: ['current_session_id', sessionId],
    );
  });
}


  static Future<List<Map<String, dynamic>>> obtenerGruposConocidos({required int docenteId}) async {
    final db = await DatabaseService.database;
    return db.rawQuery('''
      SELECT DISTINCT plantel, semestre, grupo, turno, modalidad
      FROM registros
      WHERE docente_id = ?
        AND plantel != '' AND semestre != '' AND grupo != ''
        AND turno != '' AND modalidad != ''
      ORDER BY plantel ASC, semestre ASC, grupo ASC, turno ASC, modalidad ASC
    ''', [docenteId]);
  }

  static Future<List<int>> obtenerParcialesPorGrupoMateria({
    required int docenteId,
    required String plantel,
    required String semestre,
    required String grupo,
    required String turno,
    required String modalidad,
    required String materiaClave,
  }) async {
    final db = await DatabaseService.database;

    final rows = await db.rawQuery(
      '''
      SELECT DISTINCT parcial
      FROM registros
      WHERE docente_id = ?
        AND plantel = ?
        AND semestre = ?
        AND grupo = ?
        AND turno = ?
        AND modalidad = ?
        AND materia_clave = ?
      ORDER BY parcial ASC
      ''',
      [docenteId, plantel, semestre, grupo, turno, modalidad, materiaClave],
    );

    return rows
        .map((row) => row['parcial'] is int
            ? row['parcial'] as int
            : int.tryParse((row['parcial'] ?? '').toString()) ?? 0)
        .where((p) => p >= 1 && p <= 5)
        .toList();
  }

  static Future<int> contarSesionesPorGrupoYParcial({
    required int docenteId,
    required String plantel,
    required String semestre,
    required String grupo,
    required String turno,
    required String modalidad,
    required String materiaClave,
    required int parcial,
  }) async {
    final db = await DatabaseService.database;

    final result = await db.rawQuery(
      '''
      SELECT COUNT(DISTINCT session_id) AS total
      FROM registros
      WHERE docente_id = ?
        AND plantel = ?
        AND semestre = ?
        AND grupo = ?
        AND turno = ?
        AND modalidad = ?
        AND materia_clave = ?
        AND parcial = ?
      ''',
      [docenteId, plantel, semestre, grupo, turno, modalidad, materiaClave, parcial],
    );

    return (result.first['total'] as int?) ?? 0;
  }

  static Future<Map<String, Map<String, dynamic>>> obtenerConteoPorAlumno({
    required int docenteId,
    required String plantel,
    required String semestre,
    required String grupo,
    required String turno,
    required String modalidad,
    required String materiaClave,
    required int parcial,
  }) async {
    final db = await DatabaseService.database;

    final rows = await db.rawQuery(
      '''
      SELECT
        curp,
        SUM(CASE WHEN tipo_registro = 'asistencia' THEN 1 ELSE 0 END) AS asistencias,
        SUM(CASE WHEN tipo_registro = 'justificada' THEN 1 ELSE 0 END) AS justificadas,
        COUNT(*) AS total_validas
      FROM registros
      WHERE docente_id = ?
        AND plantel = ?
        AND semestre = ?
        AND grupo = ?
        AND turno = ?
        AND modalidad = ?
        AND materia_clave = ?
        AND parcial = ?
      GROUP BY curp
      ''',
      [docenteId, plantel, semestre, grupo, turno, modalidad, materiaClave, parcial],
    );

    final Map<String, Map<String, dynamic>> resultado = {};

    for (final row in rows) {
      final curp = (row['curp'] ?? '').toString();
      resultado[curp] = row;
    }

    return resultado;
  }

  static Future<List<RegistroAsistencia>>
    obtenerRegistrosPendientesSincronizar() async {
  final db = await DatabaseService.database;

  final rows = await db.query(
    'registros',
    where: 'sincronizado = ?',
    whereArgs: [0],
    orderBy: 'fecha_hora_escaneo ASC',
  );

  return rows.map(RegistroAsistencia.fromMap).toList();
}

static Future<int> contarRegistrosPendientesSincronizar() async {
  final db = await DatabaseService.database;

  final result = await db.rawQuery('''
    SELECT COUNT(*) AS total
    FROM registros
    WHERE sincronizado = 0
  ''');

  return (result.first['total'] as int?) ?? 0;
}

static Future<void> marcarRegistrosComoSincronizados({
  required List<String> idsRegistros,
}) async {
  if (idsRegistros.isEmpty) return;

  final db = await DatabaseService.database;
  final fecha = DateTime.now().toIso8601String();

  final batch = db.batch();

  for (final id in idsRegistros) {
    batch.update(
      'registros',
      {
        'sincronizado': 1,
        'fecha_sincronizacion': fecha,
      },
      where: 'id_registro = ?',
      whereArgs: [id],
    );
  }

  await batch.commit(noResult: true);
}

static Future<int> contarRegistrosSincronizados() async {
  final db = await DatabaseService.database;

  final result = await db.rawQuery('''
    SELECT COUNT(*) AS total
    FROM registros
    WHERE sincronizado = 1
  ''');

  return (result.first['total'] as int?) ?? 0;
}

  // =========================
  // GRUPOS DEL DOCENTE
  // =========================

  static Future<int> guardarGrupoDocente(GrupoDocente grupo) async {
    final db = await DatabaseService.database;
    final ahora = DateTime.now().toIso8601String();

    final existente = await db.query(
      'grupos_docente',
      columns: ['id', 'activo'],
      where: '''
        docente_id = ?
        AND plantel = ?
        AND modalidad = ?
        AND turno = ?
        AND semestre = ?
        AND grupo = ?
        AND materia_clave = ?
      ''',
      whereArgs: [
        grupo.docenteId,
        grupo.plantel,
        grupo.modalidad,
        grupo.turno,
        grupo.semestre,
        grupo.grupo.trim().toUpperCase(),
        grupo.materiaClave,
      ],
      limit: 1,
    );

    if (existente.isNotEmpty) {
      final id = existente.first['id'] as int;
      await db.update(
        'grupos_docente',
        {
          'materia_nombre': grupo.materiaNombre,
          'plan': grupo.plan,
          'activo': 1,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
      return id;
    }

    return db.insert(
      'grupos_docente',
      {
        'docente_id': grupo.docenteId,
        'plantel': grupo.plantel,
        'modalidad': grupo.modalidad,
        'turno': grupo.turno,
        'semestre': grupo.semestre,
        'grupo': grupo.grupo.trim().toUpperCase(),
        'materia_clave': grupo.materiaClave,
        'materia_nombre': grupo.materiaNombre,
        'plan': grupo.plan,
        'activo': 1,
        'fecha_creacion':
            grupo.fechaCreacion.isEmpty ? ahora : grupo.fechaCreacion,
      },
    );
  }

  /// Corrige una asignación sin crear otra ni perder el vínculo del padrón.
  /// No fusiona grupos activos, retirados ni historiales independientes.
  static Future<String?> actualizarGrupoDocente(int grupoId, GrupoDocente nuevo) async {
    final db = await DatabaseService.database;
    return db.transaction<String?>((txn) async {
      final anterior = await _grupoPropio(txn, nuevo.docenteId, grupoId);
      if (!anterior.activo) return 'El grupo ya no está activo.';
      final coincidencias = await txn.query('grupos_docente', columns: ['id'],
        where: '''docente_id = ? AND id <> ? AND plantel = ? AND modalidad = ?
          AND turno = ? AND semestre = ? AND grupo = ? AND materia_clave = ?''',
        whereArgs: [nuevo.docenteId, grupoId, nuevo.plantel, nuevo.modalidad,
          nuevo.turno, nuevo.semestre, nuevo.grupo, nuevo.materiaClave], limit: 1);
      if (coincidencias.isNotEmpty) {
        return 'Ya existe esa asignación, incluso si fue retirada. No se fusionarán los grupos.';
      }
      final args = _argsRegistrosPadron(anterior);
      final plantel = 'Plantel ${nuevo.plantel}';
      final turno = nuevo.turno == 'Matutino' ? '1' : nuevo.turno == 'Vespertino' ? '2' : '4';
      final modalidad = nuevo.modalidad == 'Escolarizado' ? 'E' : 'S';
      final destino = [plantel, nuevo.semestre, nuevo.grupo, turno, modalidad, nuevo.materiaClave];
      // El historial independiente no debe quedar mezclado con la asignación.
      final otroHistorial = await txn.query('registros', columns: ['id_registro'],
        where: '''docente_id = ? AND plantel = ? AND semestre = ? AND grupo = ?
          AND turno = ? AND modalidad = ? AND materia_clave = ?
          AND NOT COALESCE(($_filtroRegistrosPadron), 0)''',
        whereArgs: [nuevo.docenteId, ...destino, ...args], limit: 1);
      if (otroHistorial.isNotEmpty) return 'Ya existen registros de otra asignación con esos datos.';

      // Las sesiones vinculadas incluyen las vacías. Para sesiones antiguas,
      // solo se adopta una sesión si es propia y todos sus registros coinciden.
      final sesiones = await txn.query('sesiones', columns: ['session_id'],
        where: '''docente_id = ? AND (grupo_docente_id = ? OR
          (COALESCE(grupo_docente_id, 0) = 0 AND session_id IN
            (SELECT session_id FROM registros WHERE $_filtroRegistrosPadron)))''',
        whereArgs: [nuevo.docenteId, grupoId, ...args]);
      final ids = sesiones.map((r) => r['session_id'].toString()).toSet();
      final registros = await txn.query('registros', columns: ['session_id'],
        where: _filtroRegistrosPadron, whereArgs: args, distinct: true);
      if (registros.any((r) => !ids.contains(r['session_id'].toString()))) {
        return 'Hay sesiones de historial sin vínculo seguro. No se modificó el grupo.';
      }
      for (final id in ids) {
        final fuera = await txn.query('registros', columns: ['id_registro'],
          where: 'session_id = ? AND NOT COALESCE(($_filtroRegistrosPadron), 0)',
          whereArgs: [id, ...args], limit: 1);
        if (fuera.isNotEmpty) return 'Hay una sesión con registros de otra asignación.';
      }
      await txn.update('grupos_docente', {
        'plantel': nuevo.plantel, 'modalidad': nuevo.modalidad, 'turno': nuevo.turno,
        'semestre': nuevo.semestre, 'grupo': nuevo.grupo, 'materia_clave': nuevo.materiaClave,
        'materia_nombre': nuevo.materiaNombre, 'plan': nuevo.plan,
      }, where: 'id = ? AND docente_id = ?', whereArgs: [grupoId, nuevo.docenteId]);
      await txn.update('registros', {
        'plantel': plantel, 'semestre': nuevo.semestre, 'grupo': nuevo.grupo,
        'turno': turno, 'modalidad': modalidad, 'materia_clave': nuevo.materiaClave,
        'materia_nombre': nuevo.materiaNombre, 'grupo_docente_id': grupoId,
        'sincronizado': 0, 'fecha_sincronizacion': null,
      }, where: _filtroRegistrosPadron, whereArgs: args);
      for (final id in ids) {
        await txn.update('sesiones', {
          'materia_clave': nuevo.materiaClave, 'materia_nombre': nuevo.materiaNombre,
          'grupo_docente_id': grupoId,
        }, where: 'session_id = ? AND docente_id = ?', whereArgs: [id, nuevo.docenteId]);
      }
      // El padrón mantiene sus IDs y la identidad global no se reescribe.
      await txn.delete('app_state', where: 'key = ?', whereArgs: [_ultimoCodigoKey(nuevo.docenteId)]);
      return null;
    });
  }

  static Future<List<GrupoDocente>> obtenerGruposDocente(
    int docenteId, {
    bool soloActivos = true,
  }) async {
    final db = await DatabaseService.database;

    final rows = await db.query(
      'grupos_docente',
      where: soloActivos ? 'docente_id = ? AND activo = 1' : 'docente_id = ?',
      whereArgs: [docenteId],
      orderBy:
          'CAST(semestre AS INTEGER) ASC, plantel ASC, grupo ASC, materia_nombre ASC',
    );

    return rows.map(GrupoDocente.fromMap).toList();
  }

  /// Adaptador temporal para el escáner anterior: únicamente materias de
  /// grupos activos del docente. No copia ni altera la selección heredada.
  static Future<List<Materia>> obtenerMateriasParaEscaner(int docenteId) async {
    if (docenteId <= 0) return [];
    final grupos = await obtenerGruposDocente(docenteId);
    final porClave = <String, Materia>{};
    for (final g in grupos) {
      porClave.putIfAbsent(g.materiaClave, () => Materia(
        clave: g.materiaClave, nombre: g.materiaNombre,
        semestre: g.semestre, plan: g.plan,
      ));
    }
    return porClave.values.toList()..sort((a, b) => a.nombre.compareTo(b.nombre));
  }

  static Future<bool> gruposDocenteConfigurados(int docenteId) async {
    final db = await DatabaseService.database;
    final result = await db.rawQuery(
      '''
      SELECT COUNT(*) AS total
      FROM grupos_docente
      WHERE docente_id = ? AND activo = 1
      ''',
      [docenteId],
    );

    final value = result.first['total'];
    final total = value is int ? value : int.tryParse('$value') ?? 0;
    return total > 0;
  }

  static Future<void> quitarGrupoDocente({
    required int docenteId,
    required int grupoDocenteId,
  }) async {
    final db = await DatabaseService.database;

    await db.transaction((txn) async {
      await txn.update(
        'grupos_docente',
        {'activo': 0},
        where: 'id = ? AND docente_id = ?',
        whereArgs: [grupoDocenteId, docenteId],
      );

      await txn.update(
        'padron_grupo_materia',
        {
          'activo': 0,
          'fecha_baja': DateTime.now().toIso8601String(),
        },
        where: 'grupo_docente_id = ? AND docente_id = ? AND activo = 1',
        whereArgs: [grupoDocenteId, docenteId],
      );
    });
  }

  // =========================
  // IDENTIDAD DEL ALUMNO
  // =========================

  static Future<void> guardarAlumnoIdentidad(Alumno alumno) async {
    final db = await DatabaseService.database;
    final curp = alumno.curp.trim().toUpperCase();
    final identificador = alumno.identificador.trim();

    if (curp.isEmpty) {
      throw ArgumentError('La CURP no puede estar vacía.');
    }

    if (!alumno.identificadorValido) {
      throw ArgumentError(
        'El identificador debe tener 6 caracteres (aspirante) '
        'u 8 caracteres (matrícula).',
      );
    }

    await db.insert(
      'alumnos',
      {
        'curp': curp,
        'nombre': alumno.nombre.trim(),
        'matricula': identificador,
        'identificador': identificador,
        'plantel': '',
        'semestre': '',
        'grupo': '',
        'turno': '',
        'modalidad': '',
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );

    await db.update(
      'alumnos',
      {
        'nombre': alumno.nombre.trim(),
        'matricula': identificador,
        'identificador': identificador,
      },
      where: 'curp = ?',
      whereArgs: [curp],
    );
  }

  static Future<Alumno?> obtenerAlumnoPorCurp(String curp) async {
    final db = await DatabaseService.database;
    final rows = await db.query(
      'alumnos',
      where: 'curp = ?',
      whereArgs: [curp.trim().toUpperCase()],
      limit: 1,
    );

    if (rows.isEmpty) return null;
    return Alumno.fromMap(rows.first);
  }

  // =========================
  // PADRÓN POR MATERIA-GRUPO
  // =========================

  static Future<void> agregarAlumnoAPadron({
    required int docenteId,
    required int grupoDocenteId,
    required String curp,
  }) async {
    final db = await DatabaseService.database;
    final curpNormalizada = curp.trim().toUpperCase();
    final ahora = DateTime.now().toIso8601String();

    final alumno = await db.query(
      'alumnos',
      columns: ['curp'],
      where: 'curp = ?',
      whereArgs: [curpNormalizada],
      limit: 1,
    );

    if (alumno.isEmpty) {
      throw StateError(
        'El alumno debe guardarse por CURP antes de agregarlo al padrón.',
      );
    }

    final grupo = await db.query(
      'grupos_docente',
      columns: ['id'],
      where: 'id = ? AND docente_id = ? AND activo = 1',
      whereArgs: [grupoDocenteId, docenteId],
      limit: 1,
    );

    if (grupo.isEmpty) {
      throw StateError('El grupo no pertenece al docente o está inactivo.');
    }

    final existente = await db.query(
      'padron_grupo_materia',
      columns: ['id'],
      where: 'docente_id = ? AND grupo_docente_id = ? AND curp = ?',
      whereArgs: [docenteId, grupoDocenteId, curpNormalizada],
      limit: 1,
    );

    if (existente.isNotEmpty) {
      await db.update(
        'padron_grupo_materia',
        {
          'activo': 1,
          'fecha_alta': ahora,
          'fecha_baja': null,
        },
        where: 'id = ?',
        whereArgs: [existente.first['id']],
      );
      return;
    }

    await db.insert(
      'padron_grupo_materia',
      {
        'docente_id': docenteId,
        'grupo_docente_id': grupoDocenteId,
        'curp': curpNormalizada,
        'activo': 1,
        'fecha_alta': ahora,
        'fecha_baja': null,
      },
    );
  }

  static const _filtroRegistrosPadron = """docente_id = ? AND (
    grupo_docente_id = ? OR (COALESCE(grupo_docente_id, 0) = 0
      AND plantel = ? AND semestre = ? AND grupo = ? AND turno = ?
      AND modalidad = ? AND materia_clave = ?))""";

  static List<Object?> _argsRegistrosPadron(GrupoDocente grupo) => [
    grupo.docenteId, grupo.id, 'Plantel ${grupo.plantel}', grupo.semestre,
    grupo.grupo, grupo.turno == 'Matutino' ? '1' : grupo.turno == 'Vespertino' ? '2' : '4',
    grupo.modalidad == 'Escolarizado' ? 'E' : 'S', grupo.materiaClave,
  ];

  static Future<GrupoDocente> _grupoPropio(DatabaseExecutor db, int docenteId,
      int grupoId) async {
    if (docenteId <= 0 || grupoId <= 0) throw ArgumentError('Asignación inválida');
    final rows = await db.query('grupos_docente',
      where: 'id = ? AND docente_id = ?', whereArgs: [grupoId, docenteId], limit: 1);
    if (rows.isEmpty) throw StateError('El grupo no pertenece al docente.');
    return GrupoDocente.fromMap(rows.first);
  }

  /// Recupera integrantes desde registros previos sin modificar esos registros.
  /// Solo se consideran coincidencias exactas del docente y la asignación.
  static Future<void> _recuperarPadron(DatabaseExecutor db, GrupoDocente grupo) async {
    if (!grupo.activo) return;
    final miembros = await db.query('padron_grupo_materia', columns: ['curp'],
      where: 'docente_id = ? AND grupo_docente_id = ? AND activo = 1',
      whereArgs: [grupo.docenteId, grupo.id]);
    final conocidos = miembros.map((r) => r['curp'].toString()).toSet();
    final rows = await db.query('registros',
      where: "($_filtroRegistrosPadron) AND LOWER(TRIM(tipo_registro)) IN ('asistencia', 'justificada') AND TRIM(session_id) <> ''",
      whereArgs: _argsRegistrosPadron(grupo), orderBy: 'fecha_hora_escaneo ASC, id_registro ASC');
    for (final row in rows) {
      final curp = (row['curp'] ?? '').toString().trim().toUpperCase();
      if (curp.isEmpty || !conocidos.add(curp)) continue;
      await db.insert('alumnos', {
        'curp': curp, 'nombre': row['nombre'], 'matricula': row['matricula'],
        'identificador': row['matricula'], 'plantel': row['plantel'],
        'semestre': row['semestre'], 'grupo': row['grupo'],
        'turno': row['turno'], 'modalidad': row['modalidad'],
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
      await _incorporarPadron(db, grupo.docenteId, grupo.id!, curp,
        (row['fecha_hora_escaneo'] ?? '').toString());
    }
  }

  /// Si una sesión se corrige a otra materia, mueve los integrantes que
  /// solo tenían registros en la materia original y recupera el destino.
  static Future<void> _reconciliarCambioMateria(DatabaseExecutor db,
      int docenteId, List<Map<String, Object?>> anteriores, int nuevoGrupoId) async {
    final grupos = (await db.query('grupos_docente', where: 'docente_id = ?',
      whereArgs: [docenteId])).map(GrupoDocente.fromMap).toList();
    for (final grupo in grupos) {
      if (grupo.id == nuevoGrupoId) {
        await _recuperarPadron(db, grupo);
        continue;
      }
      final args = _argsRegistrosPadron(grupo);
      final afectados = anteriores.where((r) => r['grupo_docente_id'] == grupo.id ||
        ((r['grupo_docente_id'] == null || r['grupo_docente_id'] == 0) &&
          r['plantel'] == args[2] && r['semestre'] == args[3] && r['grupo'] == args[4] &&
          r['turno'] == args[5] && r['modalidad'] == args[6] && r['materia_clave'] == args[7]))
        .map((r) => (r['curp'] ?? '').toString().trim().toUpperCase()).toSet();
      for (final curp in afectados) {
        final restantes = await db.query('registros', columns: ['id_registro'],
          where: '($_filtroRegistrosPadron) AND UPPER(TRIM(curp)) = ?',
          whereArgs: [...args, curp], limit: 1);
        if (restantes.isEmpty) {
          await db.delete('padron_grupo_materia',
            where: 'docente_id = ? AND grupo_docente_id = ? AND curp = ?',
            whereArgs: [docenteId, grupo.id, curp]);
        }
      }
    }
  }

  /// Elimina únicamente la pertenencia y el historial del alumno en esta
  /// asignación. Las sesiones se conservan aunque queden sin registros.
  static Future<void> eliminarAlumnoDelGrupo({required int docenteId,
      required int grupoDocenteId, required String curp}) async {
    final db = await DatabaseService.database;
    final clave = curp.trim().toUpperCase();
    if (clave.isEmpty) throw ArgumentError('CURP inválida');
    await db.transaction((txn) async {
      final grupo = await _grupoPropio(txn, docenteId, grupoDocenteId);
      await txn.delete('registros',
        where: '($_filtroRegistrosPadron) AND UPPER(TRIM(curp)) = ?',
        whereArgs: [..._argsRegistrosPadron(grupo), clave]);
      await txn.delete('padron_grupo_materia',
        where: 'docente_id = ? AND grupo_docente_id = ? AND curp = ?',
        whereArgs: [docenteId, grupoDocenteId, clave]);
      await txn.rawDelete('''DELETE FROM alumnos WHERE curp = ?
        AND NOT EXISTS (SELECT 1 FROM registros r WHERE UPPER(TRIM(r.curp)) = alumnos.curp)
        AND NOT EXISTS (SELECT 1 FROM padron_grupo_materia p WHERE p.curp = alumnos.curp)''', [clave]);
      await txn.delete('app_state', where: 'key = ?', whereArgs: [_ultimoCodigoKey(docenteId)]);
    });
  }

  /// Para historial corregido a una materia sin asignación configurada.
  /// Nunca toca registros vinculados a otro grupo ni elimina sesiones.
  static Future<void> eliminarAlumnoDeHistorial({required int docenteId,
      required String plantel, required String semestre, required String grupo,
      required String turno, required String modalidad, required String materiaClave,
      required String curp}) async {
    final clave = curp.trim().toUpperCase();
    if (docenteId <= 0 || clave.isEmpty || materiaClave.isEmpty) {
      throw ArgumentError('Asignación inválida');
    }
    final db = await DatabaseService.database;
    await db.transaction((txn) async {
      await txn.delete('registros', where: '''docente_id = ?
        AND COALESCE(grupo_docente_id, 0) = 0 AND plantel = ?
        AND semestre = ? AND grupo = ? AND turno = ? AND modalidad = ?
        AND materia_clave = ? AND UPPER(TRIM(curp)) = ?''',
        whereArgs: [docenteId, plantel, semestre, grupo, turno, modalidad, materiaClave, clave]);
      await txn.rawDelete('''DELETE FROM alumnos WHERE curp = ?
        AND NOT EXISTS (SELECT 1 FROM registros r WHERE UPPER(TRIM(r.curp)) = alumnos.curp)
        AND NOT EXISTS (SELECT 1 FROM padron_grupo_materia p WHERE p.curp = alumnos.curp)''', [clave]);
      await txn.delete('app_state', where: 'key = ?', whereArgs: [_ultimoCodigoKey(docenteId)]);
    });
  }

  static Future<bool> alumnoPerteneceAPadron({
    required int docenteId,
    required int grupoDocenteId,
    required String curp,
  }) async {
    final db = await DatabaseService.database;

    final result = await db.rawQuery(
      '''
      SELECT COUNT(*) AS total
      FROM padron_grupo_materia
      WHERE docente_id = ?
        AND grupo_docente_id = ?
        AND curp = ?
        AND activo = 1
      ''',
      [docenteId, grupoDocenteId, curp.trim().toUpperCase()],
    );

    final value = result.first['total'];
    final total = value is int ? value : int.tryParse('$value') ?? 0;
    return total > 0;
  }

  static Future<List<PadronAlumno>> obtenerPadronGrupoMateria({
    required int docenteId,
    required int grupoDocenteId,
    bool soloActivos = true,
  }) async {
    final db = await DatabaseService.database;

    return db.transaction((txn) async {
      final grupo = await _grupoPropio(txn, docenteId, grupoDocenteId);
      await _recuperarPadron(txn, grupo);
      final rows = await txn.rawQuery(
      '''
      SELECT
        p.id,
        p.docente_id,
        p.grupo_docente_id,
        p.curp,
        p.activo,
        p.fecha_alta,
        p.fecha_baja,
        a.nombre,
        COALESCE(NULLIF(a.identificador, ''), a.matricula) AS identificador
      FROM padron_grupo_materia p
      INNER JOIN alumnos a ON a.curp = p.curp
      WHERE p.docente_id = ?
        AND p.grupo_docente_id = ?
        ${soloActivos ? 'AND p.activo = 1' : ''}
      ORDER BY a.nombre ASC
      ''',
      [docenteId, grupoDocenteId],
    );

      return rows.map(PadronAlumno.fromMap).toList();
    });
  }

  /// Alias conservado por compatibilidad. La eliminación ahora es definitiva
  /// dentro de esta asignación, no una baja lógica.
  static Future<void> quitarAlumnoDelPadron({
    required int docenteId,
    required int grupoDocenteId,
    required String curp,
  }) => eliminarAlumnoDelGrupo(docenteId: docenteId,
    grupoDocenteId: grupoDocenteId, curp: curp);

  static Future<List<PadronAlumno>> obtenerAlumnosSinRegistroEnSesion({
    required int docenteId,
    required int grupoDocenteId,
    required String sessionId,
  }) async {
    final db = await DatabaseService.database;

    final rows = await db.rawQuery(
      '''
      SELECT
        p.id,
        p.docente_id,
        p.grupo_docente_id,
        p.curp,
        p.activo,
        p.fecha_alta,
        p.fecha_baja,
        a.nombre,
        COALESCE(NULLIF(a.identificador, ''), a.matricula) AS identificador
      FROM padron_grupo_materia p
      INNER JOIN alumnos a ON a.curp = p.curp
      WHERE p.docente_id = ?
        AND p.grupo_docente_id = ?
        AND p.activo = 1
        AND NOT EXISTS (
          SELECT 1
          FROM registros r
          WHERE r.session_id = ?
            AND r.docente_id = ?
            AND r.curp = p.curp
        )
      ORDER BY a.nombre ASC
      ''',
      [docenteId, grupoDocenteId, sessionId, docenteId],
    );

    return rows.map(PadronAlumno.fromMap).toList();
  }

}
