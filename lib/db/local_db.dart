import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/entry.dart';

/// 本地优先数据库：所有读写先落本地 SQLite，再由同步层与云端增量合并。
/// 表结构：
///  - entries : 流水记录（含 deleted / dirty 同步标记）
///  - days    : 自动按日创建的账本
///  - settings: 键值配置（期初余额、上次同步游标等）
class LocalDb {
  static const _dbName = 'daily_ledger.db';
  static const _version = 2;

  static const tableEntries = 'entries';
  static const tableDays = 'days';
  static const tableSettings = 'settings';

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    final dir = await getDatabasesPath();
    _db = await openDatabase(
      p.join(dir, _dbName),
      version: _version,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE $tableEntries (
            id TEXT PRIMARY KEY,
            date TEXT NOT NULL,
            type TEXT NOT NULL,
            cents INTEGER NOT NULL,
            category TEXT NOT NULL,
            channel TEXT NOT NULL,
            note TEXT NOT NULL DEFAULT '',
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL,
            deleted INTEGER NOT NULL DEFAULT 0,
            dirty INTEGER NOT NULL DEFAULT 0,
            source TEXT NOT NULL DEFAULT 'manual',
            notify_key TEXT NOT NULL DEFAULT ''
          )
        ''');
        await db.execute('CREATE INDEX idx_entries_date ON $tableEntries(date)');
        await db.execute(
            'CREATE INDEX idx_entries_updated ON $tableEntries(updated_at)');
        await db.execute(
            "CREATE UNIQUE INDEX idx_entries_notify ON $tableEntries(notify_key) WHERE notify_key != ''");
        await db.execute('''
          CREATE TABLE $tableDays (
            date TEXT PRIMARY KEY,
            created_at INTEGER NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE $tableSettings (
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL
          )
        ''');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute(
              "ALTER TABLE $tableEntries ADD COLUMN source TEXT NOT NULL DEFAULT 'manual'");
          await db.execute(
              "ALTER TABLE $tableEntries ADD COLUMN notify_key TEXT NOT NULL DEFAULT ''");
          await db.execute(
              "CREATE UNIQUE INDEX IF NOT EXISTS idx_entries_notify ON $tableEntries(notify_key) WHERE notify_key != ''");
        }
      },
    );
    return _db!;
  }

  // ---------- 自动按日建账 ----------
  Future<void> ensureDay(String date) async {
    final db = await database;
    await db.insert(
      tableDays,
      {'date': date, 'created_at': DateTime.now().millisecondsSinceEpoch},
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  Future<void> ensureToday() async {
    final now = DateTime.now();
    final today =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    await ensureDay(today);
    final rows = await allEntries();
    for (final e in rows) {
      await ensureDay(e.date);
    }
  }

  Future<int> dayCount() async {
    final db = await database;
    final r = await db.rawQuery('SELECT COUNT(*) AS c FROM $tableDays');
    return (r.first['c'] as num).toInt();
  }

  // ---------- 流水 CRUD ----------
  /// 写入或更新本地记录，并标记为待同步（dirty=1）
  Future<void> upsert(Entry entry, {bool dirty = true}) async {
    final db = await database;
    final map = entry.toMap();
    map['dirty'] = dirty ? 1 : 0;
    await db.insert(tableEntries, map,
        conflictAlgorithm: ConflictAlgorithm.replace);
    await ensureDay(entry.date);
  }

  /// 软删除（保留 tombstone 供多端同步）
  Future<void> softDelete(String id) async {
    final db = await database;
    await db.update(
      tableEntries,
      {
        'deleted': 1,
        'dirty': 1,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// 全部未删除流水（按日期、创建时间升序）
  Future<List<Entry>> allEntries() async {
    final db = await database;
    final rows = await db.query(
      tableEntries,
      where: 'deleted = 0',
      orderBy: 'date ASC, created_at ASC, id ASC',
    );
    return rows.map(Entry.fromMap).toList();
  }

  /// 所有本地变更（含软删除），供推送到云端
  Future<List<Entry>> pendingChanges() async {
    final db = await database;
    final rows = await db.query(
      tableEntries,
      where: 'dirty = 1',
      orderBy: 'updated_at ASC',
    );
    return rows.map(Entry.fromMap).toList();
  }

  /// 判断某个通知去重键是否已入库（含软删除记录，避免删除后再次自动记回）
  Future<bool> hasNotifyKey(String key) async {
    if (key.isEmpty) return false;
    final db = await database;
    final rows = await db.query(
      tableEntries,
      where: 'notify_key = ?',
      whereArgs: [key],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  /// 读取单条记录原始行（含 dirty / updated_at），供同步后判定
  Future<Map<String, dynamic>?> rowById(String id) async {
    final db = await database;
    final rows = await db.query(
      tableEntries,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first;
  }

  /// 清除已成功同步记录的 dirty 标记
  Future<void> clearDirty(List<String> ids) async {
    if (ids.isEmpty) return;
    final db = await database;
    final placeholders = List.filled(ids.length, '?').join(',');
    await db.rawUpdate(
      'UPDATE $tableEntries SET dirty = 0 WHERE id IN ($placeholders)',
      ids,
    );
  }

  /// 应用远端变更：按 updated_at 采用 Last-Write-Wins 合并，写入后 dirty=0
  Future<int> applyRemote(List<Entry> remote) async {
    final db = await database;
    var applied = 0;
    for (final e in remote) {
      final existing = await db.query(
        tableEntries,
        where: 'id = ?',
        whereArgs: [e.id],
        limit: 1,
      );
      if (existing.isEmpty) {
        final map = e.toMap();
        map['dirty'] = 0;
        await db.insert(tableEntries, map);
        applied++;
      } else {
        final localUpdated = (existing.first['updated_at'] as num).toInt();
        if (e.updatedAt > localUpdated) {
          final map = e.toMap();
          map['dirty'] = 0;
          await db.update(tableEntries, map,
              where: 'id = ?', whereArgs: [e.id]);
          applied++;
        }
      }
      await ensureDay(e.date);
    }
    return applied;
  }

  // ---------- 设置项 ----------
  Future<String?> getSetting(String key) async {
    final db = await database;
    final rows = await db.query(tableSettings,
        where: 'key = ?', whereArgs: [key], limit: 1);
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  Future<void> setSetting(String key, String value) async {
    final db = await database;
    await db.insert(
      tableSettings,
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<int> getOpeningBalance() async {
    final v = await getSetting('opening_balance');
    return v == null ? 0 : int.tryParse(v) ?? 0;
  }

  Future<void> setOpeningBalance(int cents) async {
    await setSetting('opening_balance', cents.toString());
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}
