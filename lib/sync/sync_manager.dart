import 'package:shared_preferences/shared_preferences.dart';

import '../db/local_db.dart';
import 'cloud_api.dart';

enum SyncStatus { idle, syncing, synced, offline, error, unsigned }

/// 同步管理器：本地优先、离线可记账、联网后增量双向合并。
/// 流程：推送 dirty 变更 -> 拉取 since 之后远端变更 -> LWW 合并 -> 更新游标。
class SyncManager {
  final LocalDb db;
  CloudConfig _config;
  SyncStatus status = SyncStatus.unsigned;
  String? lastError;
  int get lastSync => _lastSync;
  int _lastSync = 0;
  bool _inFlight = false;

  CloudConfig get config => _config;
  bool get isSignedIn => (_config.token ?? '').isNotEmpty;

  SyncManager(this.db, this._config);

  Future<void> load() async {
    final sp = await SharedPreferences.getInstance();
    _config = CloudConfig(
      baseUrl: sp.getString('cloud_base_url') ?? _config.baseUrl,
      token: sp.getString('cloud_token'),
    );
    _lastSync = sp.getInt('cloud_last_sync') ?? 0;
    status = isSignedIn ? SyncStatus.idle : SyncStatus.unsigned;
  }

  Future<void> saveConfig({String? baseUrl, String? token}) async {
    final sp = await SharedPreferences.getInstance();
    if (baseUrl != null) {
      await sp.setString('cloud_base_url', baseUrl.trim());
      _config = _config.copyWith(baseUrl: baseUrl.trim());
    }
    if (token != null) {
      if (token.isEmpty) {
        await sp.remove('cloud_token');
      } else {
        await sp.setString('cloud_token', token);
      }
      _config = _config.copyWith(token: token.isEmpty ? null : token);
    }
    status = isSignedIn ? SyncStatus.idle : SyncStatus.unsigned;
  }

  Future<void> signIn(String account, String password) async {
    final api = RestCloudApi(_config);
    final token = await api.login(account, password);
    await saveConfig(token: token);
    await _resetCursor(); // 切换账号时从 0 拉全量，避免游标串号
    await sync();
  }

  Future<void> signUp(String account, String password) async {
    final api = RestCloudApi(_config);
    final token = await api.register(account, password);
    await saveConfig(token: token);
    await _resetCursor();
    await sync();
  }

  Future<void> _resetCursor() async {
    _lastSync = 0;
    final sp = await SharedPreferences.getInstance();
    await sp.setInt('cloud_last_sync', 0);
  }

  Future<void> signOut() async {
    await RestCloudApi(_config).logout();
    await saveConfig(token: '');
    final sp = await SharedPreferences.getInstance();
    await sp.remove('cloud_last_sync');
    _lastSync = 0;
    status = SyncStatus.unsigned;
    lastError = null;
  }

  /// 执行一次增量同步；失败时保留本地 dirty 标记，下次自动重试。
  Future<bool> sync() async {
    if (_inFlight || !isSignedIn || !_config.isConfigured) return false;
    _inFlight = true;
    status = SyncStatus.syncing;
    lastError = null;
    try {
      final api = RestCloudApi(_config);
      final pending = await db.pendingChanges();
      final result = await api.sync(since: _lastSync, changes: pending);
      // 1) 先应用远端变更（LWW）
      await db.applyRemote(result.remoteChanges);
      // 2) 仅当本地版本未被更新的远端覆盖时，清除 dirty
      final toClear = <String>[];
      for (final local in pending) {
        final row = await db.rowById(local.id);
        if (row != null && row['updated_at'] == local.updatedAt && row['dirty'] == 1) {
          toClear.add(local.id);
        }
      }
      await db.clearDirty(toClear);
      _lastSync = result.serverTime;
      final sp = await SharedPreferences.getInstance();
      await sp.setInt('cloud_last_sync', _lastSync);
      status = SyncStatus.synced;
      return true;
    } on CloudException catch (e) {
      lastError = e.message;
      status = e.statusCode == 401 ? SyncStatus.error : SyncStatus.offline;
      return false;
    } catch (_) {
      lastError = '网络不可用，已保存在本地，联网后自动同步';
      status = SyncStatus.offline;
      return false;
    } finally {
      _inFlight = false;
    }
  }
}
