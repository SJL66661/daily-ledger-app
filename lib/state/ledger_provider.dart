import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../db/local_db.dart';
import '../import/bill_import.dart';
import '../models/entry.dart';
import '../notify/reminder_service.dart';
import '../sync/auto_record.dart';
import '../sync/cloud_api.dart';
import '../sync/sync_manager.dart';

/// 全局状态：统一维护流水、每日汇总、余额与同步状态。
/// 所有变更走「先写本地 -> 通知 UI -> 后台尝试同步」。
class LedgerProvider extends ChangeNotifier {
  final LocalDb db;
  late final SyncManager sync;

  List<Entry> _entries = [];
  int _openingBalance = 0;
  int _dayCount = 0;
  bool _loading = true;
  bool _autoEnabled = true;
  bool _autoPermission = false;
  int _autoImportedCount = 0;
  Timer? _realtimeTimer;
  _LifecycleObserver? _observer;
  bool _reminderEnabled = false;
  int _reminderHour = 21;
  int _reminderMinute = 0;

  List<Entry> get entries => _entries;
  bool get autoEnabled => _autoEnabled;
  bool get autoPermission => _autoPermission;
  int get autoImportedCount => _autoImportedCount;
  bool get reminderEnabled => _reminderEnabled;
  int get reminderHour => _reminderHour;
  int get reminderMinute => _reminderMinute;
  int get openingBalance => _openingBalance;
  int get dayCount => _dayCount;
  bool get loading => _loading;
  SyncStatus get syncStatus => sync.status;
  String? get syncError => sync.lastError;
  CloudConfig get cloudConfig => sync.config;

  /// 逐笔交易后余额映射（按日期、创建时间、id 稳定排序）
  Map<String, int> balanceById = {};

  /// 每日汇总（日期升序）
  List<DailySummary> dailySummaries = [];

  LedgerProvider(this.db, CloudConfig initialConfig) {
    sync = SyncManager(db, initialConfig);
  }

  Future<void> init() async {
    _loading = true;
    notifyListeners();
    await sync.load();
    await db.ensureToday();
    await _reload();
    await refreshAutoStatus();
    await _loadReminderSettings();
    await pullAutoEvents();
    _loading = false;
    notifyListeners();
    // 监听 App 回到前台，及时拉取通知记账队列并同步云端
    _observer = _LifecycleObserver(this);
    WidgetsBinding.instance.addObserver(_observer!);
    // 每日账单实时同步：定时轮询拉取自动记账事件 + 云端增量同步
    _startRealtimeSync();
    // 已登录且已配置时，静默尝试增量同步
    if (sync.isSignedIn && sync.config.isConfigured) {
      sync.sync().then((_) => _reload().then((_) => notifyListeners()));
    }
  }

  /// 每 15 秒拉取一次本机通知事件；已登录时同步云端，实现每日实时同步
  void _startRealtimeSync() {
    _realtimeTimer?.cancel();
    _realtimeTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      pullAutoEvents();
      if (sync.isSignedIn && sync.config.isConfigured && sync.status != SyncStatus.syncing) {
        sync.sync().then((_) => _reload().then((_) => notifyListeners()));
      }
    });
  }

  Future<void> _loadReminderSettings() async {
    final sp = await SharedPreferences.getInstance();
    _reminderEnabled = sp.getBool('reminder_enabled') ?? false;
    _reminderHour = sp.getInt('reminder_hour') ?? 21;
    _reminderMinute = sp.getInt('reminder_minute') ?? 0;
    if (_reminderEnabled) {
      await ReminderService.scheduleDaily(_reminderHour, _reminderMinute);
    }
  }

  Future<void> setReminder(bool enabled, {int? hour, int? minute}) async {
    final sp = await SharedPreferences.getInstance();
    _reminderHour = hour ?? _reminderHour;
    _reminderMinute = minute ?? _reminderMinute;
    _reminderEnabled = enabled;
    await sp.setBool('reminder_enabled', enabled);
    await sp.setInt('reminder_hour', _reminderHour);
    await sp.setInt('reminder_minute', _reminderMinute);
    if (enabled) {
      await ReminderService.requestPermission();
      await ReminderService.scheduleDaily(_reminderHour, _reminderMinute);
    } else {
      await ReminderService.cancelDaily();
    }
    notifyListeners();
  }

  /// 导入账单文件，按 notify_key 去重入库，返回新增/跳过数量与提示
  Future<BillImportResult> importBill({String? platform}) async {
    final result = await BillImporter.pickAndParse(platform: platform);
    if (!result.ok) return result;
    final addedEntries = <Entry>[];
    for (final e in result.entries) {
      if (e.notifyKey.isEmpty) continue;
      if (await db.hasNotifyKey(e.notifyKey)) continue;
      await db.upsert(e);
      addedEntries.add(e);
    }
    await _reload();
    notifyListeners();
    if (addedEntries.isNotEmpty) _backgroundSync();
    return BillImportResult(
      entries: addedEntries,
      platform: result.platform,
      skipped: result.skipped + (result.entries.length - addedEntries.length),
    );
  }

  /// 月度总消费（支出）
  int monthExpense(int year, int month) {
    final from = '$year-${month.toString().padLeft(2, '0')}-01';
    final to = '$year-${month.toString().padLeft(2, '0')}-31';
    return totalExpense(from, to);
  }

  int monthIncome(int year, int month) {
    final from = '$year-${month.toString().padLeft(2, '0')}-01';
    final to = '$year-${month.toString().padLeft(2, '0')}-31';
    return totalIncome(from, to);
  }

  Future<void> refreshAutoStatus() async {
    _autoEnabled = await AutoRecordBridge.isEnabled();
    _autoPermission = await AutoRecordBridge.isPermissionGranted();
    notifyListeners();
  }

  Future<void> setAutoEnabled(bool enabled) async {
    await AutoRecordBridge.setEnabled(enabled);
    _autoEnabled = enabled;
    notifyListeners();
  }

  Future<int> openAutoPermissionSettings() async {
    await AutoRecordBridge.openPermissionSettings();
    await Future<void>.delayed(const Duration(milliseconds: 600));
    await refreshAutoStatus();
    return _autoPermission ? 1 : 0;
  }

  /// 拉取本机通知解析出的事件，按 notify_key 去重后写入本地库
  Future<int> pullAutoEvents() async {
    if (!_autoEnabled) return 0;
    final events = await AutoRecordBridge.drainEvents();
    if (events.isEmpty) return 0;
    var added = 0;
    for (final ev in events) {
      if (ev.notifyKey.isEmpty || ev.cents <= 0 || ev.date.isEmpty) continue;
      final exists = await db.hasNotifyKey(ev.notifyKey);
      if (exists) continue;
      final now = DateTime.now().millisecondsSinceEpoch;
      final entry = Entry(
        id: 'auto-${ev.notifyKey}',
        date: ev.date,
        type: ev.type == 'income' ? EntryType.income : EntryType.expense,
        cents: ev.cents,
        category: ev.category.isEmpty ? '其他' : ev.category,
        channel: ev.channel.isEmpty ? '其他' : ev.channel,
        note: ev.merchant.isNotEmpty && ev.merchant != '自动记账'
            ? ev.merchant
            : ev.note,
        createdAt: ev.createdAt > 0 ? ev.createdAt : now,
        updatedAt: now,
        source: 'auto',
        notifyKey: ev.notifyKey,
      );
      await db.upsert(entry);
      added++;
    }
    if (added > 0) {
      _autoImportedCount += added;
      await _reload();
      notifyListeners();
      _backgroundSync();
    }
    return added;
  }

  Future<void> _reload() async {
    _entries = await db.allEntries();
    _openingBalance = await db.getOpeningBalance();
    _dayCount = await db.dayCount();
    _compute();
  }

  void _compute() {
    balanceById = {};
    final daily = <String, _Acc>{};
    var running = _openingBalance;
    for (final e in _entries) {
      running += e.type == EntryType.income ? e.cents : -e.cents;
      balanceById[e.id] = running;
      final acc = daily.putIfAbsent(e.date, () => _Acc());
      acc.count++;
      acc.balance = running; // _entries 已按日期升序，最后写入即当日余额
      if (e.type == EntryType.income) {
        acc.income += e.cents;
      } else {
        acc.expense += e.cents;
      }
    }
    final dates = daily.keys.toList()..sort();
    dailySummaries = dates.map((d) {
      final a = daily[d]!;
      return DailySummary(
        date: d,
        income: a.income,
        expense: a.expense,
        count: a.count,
        balance: a.balance,
      );
    }).toList();
  }

  /// 截止指定日期的余额
  int balanceUntil(String date) {
    var b = _openingBalance;
    for (final s in dailySummaries) {
      if (s.date.compareTo(date) <= 0) b = s.balance;
    }
    return b;
  }

  int totalIncome([String? from, String? to]) => _sum(EntryType.income, from, to);
  int totalExpense([String? from, String? to]) => _sum(EntryType.expense, from, to);

  int _sum(EntryType type, String? from, String? to) {
    var v = 0;
    for (final e in _entries) {
      if (e.type != type) continue;
      if (from != null && e.date.compareTo(from) < 0) continue;
      if (to != null && e.date.compareTo(to) > 0) continue;
      v += e.cents;
    }
    return v;
  }

  // ---------- CRUD ----------
  Future<void> addEntry({
    required String date,
    required EntryType type,
    required int cents,
    required String category,
    required String channel,
    String note = '',
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final e = Entry(
      id: 'le-${now.toRadixString(36)}-${DateTime.now().microsecond}',
      date: date,
      type: type,
      cents: cents,
      category: category,
      channel: channel,
      note: note.trim(),
      createdAt: now,
      updatedAt: now,
    );
    await db.upsert(e);
    await _reload();
    notifyListeners();
    _backgroundSync();
  }

  Future<void> updateEntry(Entry original, {
    required String date,
    required EntryType type,
    required int cents,
    required String category,
    required String channel,
    String note = '',
  }) async {
    final e = original.copyWith(
      date: date,
      type: type,
      cents: cents,
      category: category,
      channel: channel,
      note: note.trim(),
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    await db.upsert(e);
    await _reload();
    notifyListeners();
    _backgroundSync();
  }

  Future<void> deleteEntry(Entry entry) async {
    await db.softDelete(entry.id);
    await _reload();
    notifyListeners();
    _backgroundSync();
  }

  Future<void> setOpeningBalance(int cents) async {
    await db.setOpeningBalance(cents);
    await _reload();
    notifyListeners();
  }

  // ---------- 同步 ----------
  void _backgroundSync() {
    if (sync.isSignedIn && sync.config.isConfigured) {
      sync.sync().then((_) => _reload().then((_) => notifyListeners()));
    }
  }

  Future<bool> syncNow() async {
    final ok = await sync.sync();
    await _reload();
    notifyListeners();
    return ok;
  }

  Future<void> updateBaseUrl(String url) async {
    await sync.saveConfig(baseUrl: url);
    notifyListeners();
  }

  Future<void> signIn(String account, String password) async {
    await sync.signIn(account, password);
    await _reload();
    notifyListeners();
  }

  Future<void> signUp(String account, String password) async {
    await sync.signUp(account, password);
    await _reload();
    notifyListeners();
  }

  Future<void> signOut() async {
    await sync.signOut();
    notifyListeners();
  }

  @override
  void dispose() {
    _realtimeTimer?.cancel();
    if (_observer != null) WidgetsBinding.instance.removeObserver(_observer!);
    super.dispose();
  }
}

class _Acc {
  int income = 0;
  int expense = 0;
  int count = 0;
  int balance = 0;
}

/// App 回到前台时拉取通知自动记账队列
class _LifecycleObserver extends WidgetsBindingObserver {
  final LedgerProvider _provider;
  _LifecycleObserver(this._provider);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _provider.refreshAutoStatus();
      _provider.pullAutoEvents().then((_) => _provider.syncNow());
    }
  }
}
