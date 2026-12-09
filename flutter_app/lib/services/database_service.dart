import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:csv/csv.dart';
import 'package:intl/intl.dart';

import '../models/telemetry.dart';
import '../models/flow_vector.dart';

class DatabaseService {
  static final DatabaseService instance = DatabaseService._internal();
  Database? _database;
  Future<Database>? _openingDbFuture;
  Future<void>? _initFuture;
  bool _initialized = false;
  final Map<String, String> _settingsCache = {};
  bool _settingsFileLoaded = false;

  DatabaseService._internal();

  static bool get _isTestEnv =>
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  /// Synchronous FFI setup safe to call at the very start of main().
  void ensurePlatformInitializedSync() {
    if (_isTestEnv || kIsWeb) return;
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }
  }

  Future<void> init() {
    if (_initialized) return Future.value();
    return _initFuture ??= _performInit();
  }

  Future<void> _performInit() async {
    ensurePlatformInitializedSync();
    await _loadSettingsMirror();
    _initialized = true;
  }

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await (_openingDbFuture ??= _initDatabase());
    return _database!;
  }

  Future<String> _getStorageDirectory() async {
    if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      final userProfile = Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'] ?? '.';
      final dir = Directory(p.join(userProfile, 'Documents'));
      if (!dir.existsSync()) {
        try {
          dir.createSync(recursive: true);
        } catch (_) {}
      }
      return dir.path;
    }
    try {
      final docsDir = await getApplicationDocumentsDirectory();
      return docsDir.path;
    } catch (_) {
      return '.';
    }
  }

  Future<Database> _initDatabase() async {
    ensurePlatformInitializedSync();
    final dirPath = await _getStorageDirectory();
    final dbPath = p.join(dirPath, 'river_boat_logs.db');

    return await openDatabase(
      dbPath,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE telemetry_logs (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            timestamp TEXT NOT NULL,
            lat REAL NOT NULL,
            lng REAL NOT NULL,
            yaw REAL NOT NULL,
            speed REAL NOT NULL,
            turbidity REAL NOT NULL,
            battery_pct REAL NOT NULL,
            battery_v REAL NOT NULL,
            driver_temp REAL NOT NULL,
            mode TEXT NOT NULL,
            drifting INTEGER NOT NULL,
            thermal_throttle INTEGER NOT NULL
          )
        ''');

        await db.execute('''
          CREATE TABLE flow_vectors (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            start_lat REAL NOT NULL,
            start_lng REAL NOT NULL,
            end_lat REAL NOT NULL,
            end_lng REAL NOT NULL,
            speed_mps REAL NOT NULL,
            bearing_deg REAL NOT NULL,
            timestamp TEXT NOT NULL
          )
        ''');

        await db.execute('''
          CREATE TABLE IF NOT EXISTS app_settings (
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL
          )
        ''');

        await db.execute('''
          CREATE TABLE IF NOT EXISTS action_logs (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            timestamp TEXT NOT NULL,
            action TEXT NOT NULL,
            details TEXT NOT NULL
          )
        ''');
      },
    );
  }

  final List<Map<String, String>> _actionLogCache = [];

  /// Records timestamped operator safety actions cleanly without logging secrets/phone numbers (Part H3, F4).
  Future<void> logOperatorAction(String action, String details) async {
    final sanitized = details
        .replaceAll(RegExp(r'\b\d{10,13}\b'), '[REDACTED]')
        .replaceAll(RegExp(r'(pass|psk|key)=[^\s,;]+', caseSensitive: false), r'$1=[REDACTED]');
    final entry = <String, String>{
      'timestamp': DateTime.now().toIso8601String(),
      'action': action,
      'details': sanitized,
    };
    _actionLogCache.insert(0, entry);
    if (_actionLogCache.length > 200) {
      _actionLogCache.removeLast();
    }
    if (_isTestEnv || kIsWeb) return;
    try {
      final db = await safeDatabase;
      if (db == null) return;
      await db.execute('''
        CREATE TABLE IF NOT EXISTS action_logs (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          timestamp TEXT NOT NULL,
          action TEXT NOT NULL,
          details TEXT NOT NULL
        )
      ''');
      await db.insert('action_logs', entry);
    } catch (_) {}
  }

  Future<List<Map<String, String>>> getOperatorActionLogs({int limit = 40}) async {
    if (_isTestEnv || kIsWeb) {
      return _actionLogCache.take(limit).toList();
    }
    try {
      final db = await safeDatabase;
      if (db != null) {
        await db.execute('''
          CREATE TABLE IF NOT EXISTS action_logs (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            timestamp TEXT NOT NULL,
            action TEXT NOT NULL,
            details TEXT NOT NULL
          )
        ''');
        final rows = await db.query(
          'action_logs',
          orderBy: 'id DESC',
          limit: limit,
        );
        if (rows.isNotEmpty) {
          return rows
              .map((r) => <String, String>{
                    'timestamp': (r['timestamp'] ?? '').toString(),
                    'action': (r['action'] ?? '').toString(),
                    'details': (r['details'] ?? '').toString(),
                  })
              .toList();
        }
      }
    } catch (_) {}
    return _actionLogCache.take(limit).toList();
  }

  Future<void> logTelemetry(TelemetryData data) async {
    try {
      final db = await database;
      await db.insert(
        'telemetry_logs',
        {
          'timestamp': data.timestamp.toIso8601String(),
          'lat': data.lat,
          'lng': data.lng,
          'yaw': data.yaw,
          'speed': data.speed,
          'turbidity': data.turbidity,
          'battery_pct': data.batteryPct,
          'battery_v': data.batteryV,
          'driver_temp': data.driverTemp,
          'mode': data.mode,
          'drifting': data.drifting ? 1 : 0,
          'thermal_throttle': data.thermalThrottle ? 1 : 0,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (e) {
      print('[DB] Error logging telemetry: $e');
    }
  }

  Future<void> logFlowVector(FlowVector vector) async {
    try {
      final db = await database;
      await db.insert('flow_vectors', vector.toMap());
    } catch (e) {
      print('[DB] Error logging flow vector: $e');
    }
  }

  Future<int> getTelemetryCount() async {
    try {
      final db = await database;
      final count = Sqflite.firstIntValue(
        await db.rawQuery('SELECT COUNT(*) FROM telemetry_logs'),
      );
      return count ?? 0;
    } catch (e) {
      return 0;
    }
  }

  Future<List<FlowVector>> getAllFlowVectors() async {
    try {
      final db = await database;
      final maps = await db.query('flow_vectors', orderBy: 'id DESC');
      return maps.map((m) => FlowVector.fromMap(m)).toList();
    } catch (e) {
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> getHeatmapPoints() async {
    try {
      final db = await database;
      return await db.query(
        'telemetry_logs',
        columns: ['lat', 'lng', 'turbidity'],
        where: 'lat != 0.0 AND lng != 0.0',
        orderBy: 'id DESC',
        limit: 200,
      );
    } catch (e) {
      return [];
    }
  }

  Future<void> clearAllLogs() async {
    _actionLogCache.clear();
    try {
      final db = await safeDatabase;
      if (db == null) return;
      await db.delete('telemetry_logs');
      await db.delete('flow_vectors');
      await db.delete('action_logs');
    } catch (_) {}
  }

  // 1-Click CSV Export generating River_Log_YYYYMMDD_HHMM.csv
  Future<String> exportCsv() async {
    final db = await database;
    final records = await db.query('telemetry_logs', orderBy: 'id ASC');

    final List<List<dynamic>> rows = [
      [
        'Timestamp',
        'Latitude',
        'Longitude',
        'Yaw',
        'Speed',
        'Turbidity',
        'BatteryPct',
        'BatteryV',
        'DriverTemp',
        'Mode',
      ]
    ];

    for (var r in records) {
      rows.add([
        r['timestamp'],
        r['lat'],
        r['lng'],
        r['yaw'],
        r['speed'],
        r['turbidity'],
        r['battery_pct'],
        r['battery_v'],
        r['driver_temp'],
        r['mode'],
      ]);
    }

    final csvContent = const ListToCsvConverter().convert(rows);

    String exportDirPath;
    if (!kIsWeb && Platform.isAndroid) {
      try {
        final extDir = await getExternalStorageDirectory();
        exportDirPath = extDir?.path ?? await _getStorageDirectory();
      } catch (_) {
        exportDirPath = await _getStorageDirectory();
      }
    } else {
      exportDirPath = await _getStorageDirectory();
    }

    final dateStr = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    final fileName = 'River_Log_$dateStr.csv';
    final filePath = p.join(exportDirPath, fileName);

    final file = File(filePath);
    await file.writeAsString(csvContent);
    return filePath;
  }

  Future<Database?> get safeDatabase async {
    try {
      return await database;
    } catch (_) {
      return null;
    }
  }

  Future<File?> _getSettingsMirrorFile() async {
    if (kIsWeb || _isTestEnv) return null;
    try {
      final dirPath = await _getStorageDirectory();
      return File(p.join(dirPath, 'rivsweep_settings.json'));
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadSettingsMirror() async {
    if (_settingsFileLoaded || _isTestEnv || kIsWeb) return;
    _settingsFileLoaded = true;
    try {
      final file = await _getSettingsMirrorFile();
      if (file != null && await file.exists()) {
        final raw = await file.readAsString();
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          decoded.forEach((k, v) {
            if (k != null && v != null) {
              _settingsCache.putIfAbsent(k.toString(), () => v.toString());
            }
          });
        }
      }
    } catch (_) {}
  }

  Future<void> _writeSettingsMirror() async {
    if (_isTestEnv || kIsWeb) return;
    try {
      final file = await _getSettingsMirrorFile();
      if (file == null) return;
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(jsonEncode(_settingsCache), flush: true);
      if (await file.exists()) {
        await file.delete();
      }
      await tmp.rename(file.path);
    } catch (_) {}
  }

  Future<void> saveSetting(String key, String value) async {
    _settingsCache[key] = value;
    await init();
    try {
      await _writeSettingsMirror();
    } catch (_) {}
    if (_isTestEnv) return;
    try {
      final db = await safeDatabase;
      if (db == null) return;
      await db.execute('''
        CREATE TABLE IF NOT EXISTS app_settings (
          key TEXT PRIMARY KEY,
          value TEXT NOT NULL
        )
      ''');
      await db.insert(
        'app_settings',
        {'key': key, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (_) {}
  }

  Future<String?> getSetting(String key) async {
    await init();
    if (_isTestEnv) return _settingsCache[key];
    try {
      final db = await safeDatabase;
      if (db != null) {
        await db.execute('''
          CREATE TABLE IF NOT EXISTS app_settings (
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL
          )
        ''');
        final res = await db.query(
          'app_settings',
          where: 'key = ?',
          whereArgs: [key],
          limit: 1,
        );
        if (res.isNotEmpty) {
          final val = res.first['value'] as String?;
          if (val != null) {
            _settingsCache[key] = val;
            return val;
          }
        }
      }
    } catch (_) {}
    final cached = _settingsCache[key];
    if (cached != null) return cached;
    return null;
  }
}
