import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../import/bill_import.dart';
import '../models/entry.dart';
import '../state/ledger_provider.dart';
import '../sync/sync_manager.dart';
import '../theme/app_theme.dart';
import '../theme/constants.dart';
import '../widgets/padded_card.dart';

/// 我的 / 设置页：云端同步、登录、期初余额、本地备份导出。
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _urlCtrl = TextEditingController();
  final _accountCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _openingCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    final p = context.read<LedgerProvider>();
    _urlCtrl.text = p.cloudConfig.baseUrl;
    _openingCtrl.text = (p.openingBalance / 100).toStringAsFixed(2);
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _accountCtrl.dispose();
    _passwordCtrl.dispose();
    _openingCtrl.dispose();
    super.dispose();
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(msg)));
  }

  void _showImportResult(BillImportResult r) {
    if (!r.ok) {
      _toast('导入失败：${r.error}');
      return;
    }
    final added = r.entries.length;
    if (added > 0) {
      _toast('账单导入成功：新增 $added 笔，跳过重复/无效 ${r.skipped} 笔');
    } else {
      _toast(r.error.isNotEmpty ? r.error : '无新增记录（可能已导入过）');
    }
  }

  Widget _statusChip(SyncStatus status) {
    final map = {
      SyncStatus.unsigned: ['未登录', AppColors.subtle],
      SyncStatus.idle: ['待同步', AppColors.muted],
      SyncStatus.syncing: ['同步中…', AppColors.primary],
      SyncStatus.synced: ['已同步', AppColors.income],
      SyncStatus.offline: ['离线 · 本地已保存', AppColors.expense],
      SyncStatus.error: ['同步失败', AppColors.expense],
    };
    final item = map[status]!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: (item[1] as Color).withOpacity(.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(item[0] as String,
          style: TextStyle(
              fontSize: 11, fontWeight: FontWeight.w700, color: item[1] as Color)),
    );
  }

  Future<void> _auth(bool isRegister) async {
    final p = context.read<LedgerProvider>();
    if (!p.cloudConfig.isConfigured) {
      _toast('请先填写有效的服务器地址');
      return;
    }
    if (_accountCtrl.text.trim().isEmpty || _passwordCtrl.text.isEmpty) {
      _toast('请填写账号与密码');
      return;
    }
    try {
      if (isRegister) {
        await p.signUp(_accountCtrl.text.trim(), _passwordCtrl.text);
      } else {
        await p.signIn(_accountCtrl.text.trim(), _passwordCtrl.text);
      }
      _passwordCtrl.clear();
      if (mounted) setState(() {});
      _toast(isRegister ? '注册并同步成功' : '登录并同步成功');
    } catch (e) {
      _toast('操作失败：$e');
    }
  }

  Future<void> _syncNow() async {
    final p = context.read<LedgerProvider>();
    final ok = await p.syncNow();
    _toast(ok ? '同步完成' : (p.syncError ?? '同步未成功'));
  }

  Future<void> _saveOpening() async {
    final cents = parseAmount(_openingCtrl.text);
    if (cents == null) {
      _toast('请输入有效金额（可为 0）');
      return;
    }
    await context.read<LedgerProvider>().setOpeningBalance(cents);
    _toast('期初余额已保存');
  }

  Future<void> _exportCsv() async {
    final p = context.read<LedgerProvider>();
    final buffer = StringBuffer('日期,类型,分类,渠道,金额(元),备注,交易后余额(元)\n');
    String cell(String s) => '"' + s.replaceAll('"', '""') + '"';
    for (final e in p.entries) {
      buffer.writeln([
        e.date,
        e.type.label,
        e.category,
        e.channel,
        (e.cents / 100).toStringAsFixed(2),
        e.note,
        ((p.balanceById[e.id] ?? 0) / 100).toStringAsFixed(2),
      ].map(cell).join(','));
    }
    // 通过系统分享保存文件
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/流水_${AppConstants.today()}.csv');
    await file.writeAsString('\uFEFF${buffer.toString()}');
    await Share.shareXFiles(
      [XFile(file.path, mimeType: 'text/csv')],
      subject: '每日流水账本导出',
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<LedgerProvider>();
    final signedIn = p.sync.isSignedIn;

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 96),
      children: [
        // 自动记账（通知监听）卡
        PaddedCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('每日自动记账',
                      style:
                          TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: (p.autoPermission && p.autoEnabled
                              ? AppColors.income
                              : AppColors.subtle)
                          .withOpacity(.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      !p.autoPermission
                          ? '未授权'
                          : (p.autoEnabled ? '运行中' : '已暂停'),
                      style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: p.autoPermission && p.autoEnabled
                              ? AppColors.income
                              : AppColors.subtle),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                '开启「通知使用权」后，微信 / 支付宝弹出「支付成功 ¥XX」时自动记一笔。'
                '仅在本机解析通知，不上传通知内容；少数无支付通知的交易需手动补记，'
                '可在明细中修改分类或删除。',
                style: TextStyle(fontSize: 12, color: AppColors.muted),
              ),
              const SizedBox(height: 10),
              if (!p.autoPermission)
                FilledButton.icon(
                  onPressed: () async {
                    await p.openAutoPermissionSettings();
                    if (context.mounted) _toast('请在系统设置中开启「通知使用权」');
                  },
                  icon: const Icon(Icons.notifications_active_outlined),
                  label: const Text('开启通知使用权'),
                )
              else ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('自动记录支付通知',
                        style: TextStyle(fontSize: 13)),
                    Switch(
                      value: p.autoEnabled,
                      onChanged: (v) => p.setAutoEnabled(v),
                    ),
                  ],
                ),
                Row(children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final n = await p.pullAutoEvents();
                        _toast(n > 0 ? '已导入 $n 笔自动流水' : '暂无新的自动流水');
                      },
                      icon: const Icon(Icons.sync, size: 16),
                      label: const Text('立即读取'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        await p.openAutoPermissionSettings();
                      },
                      child: const Text('通知权限设置'),
                    ),
                  ),
                ]),
              ],
              if (p.autoImportedCount > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text('本次会话已自动记录 ${p.autoImportedCount} 笔',
                      style: const TextStyle(
                          fontSize: 11, color: AppColors.income)),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // 账单导入卡
        PaddedCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('导入微信 / 支付宝账单',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              const Text(
                '选择从微信 / 支付宝官方 App 导出的账单 CSV（本机解析，不上传）。'
                '自动识别表头与 UTF-8/GBK 编码，按交易单号去重，补齐漏记的流水。',
                style: TextStyle(fontSize: 12, color: AppColors.muted),
              ),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final r = await p.importBill(platform: 'wechat');
                      _showImportResult(r);
                    },
                    icon: const Icon(Icons.upload_file, size: 18),
                    label: const Text('导入账单 CSV'),
                  ),
                ),
              ]),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // 每日定时提醒卡
        PaddedCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('每日记账提醒',
                      style:
                          TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  Switch(
                    value: p.reminderEnabled,
                    onChanged: (v) => p.setReminder(v),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              const Text('每天定时提醒核对当日自动记账与花销（本机通知，不联网）。',
                  style: TextStyle(fontSize: 12, color: AppColors.muted)),
              if (p.reminderEnabled) ...[
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('提醒时间', style: TextStyle(fontSize: 13)),
                    TextButton.icon(
                      onPressed: () async {
                        final picked = await showTimePicker(
                          context: context,
                          initialTime: TimeOfDay(
                              hour: p.reminderHour, minute: p.reminderMinute),
                        );
                        if (picked != null) {
                          await p.setReminder(true,
                              hour: picked.hour, minute: picked.minute);
                        }
                      },
                      icon: const Icon(Icons.schedule, size: 16),
                      label: Text('${p.reminderHour.toString().padLeft(2, '0')}:'
                          '${p.reminderMinute.toString().padLeft(2, '0')}'),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        // 同步状态卡
        PaddedCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('云端同步（多端）',
                      style:
                          TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  _statusChip(p.syncStatus),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '本地优先：无网也能记账，联网后自动增量同步。'
                '已自动建账 ${p.dayCount} 天，共 ${p.entries.length} 笔流水。',
                style: const TextStyle(fontSize: 12, color: AppColors.muted),
              ),
              if (p.syncError != null) ...[
                const SizedBox(height: 6),
                Text(p.syncError!,
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.expense)),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: _urlCtrl,
                decoration: const InputDecoration(
                  labelText: '服务器地址',
                  hintText: 'https://api.example.com/v1',
                ),
                onChanged: (v) => p.updateBaseUrl(v),
              ),
              const SizedBox(height: 10),
              if (signedIn) ...[
                Row(children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _syncNow,
                      icon: const Icon(Icons.sync, size: 18),
                      label: const Text('立即同步'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        await p.signOut();
                        _toast('已退出登录');
                      },
                      icon: const Icon(Icons.logout, size: 18),
                      label: const Text('退出登录'),
                    ),
                  ),
                ]),
              ] else ...[
                TextField(
                  controller: _accountCtrl,
                  decoration: const InputDecoration(labelText: '账号'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _passwordCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: '密码'),
                ),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(
                    child: FilledButton(
                        onPressed: () => _auth(false),
                        child: const Text('登录')),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton(
                        onPressed: () => _auth(true),
                        child: const Text('注册')),
                  ),
                ]),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        // 期初余额
        PaddedCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('期初余额',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              const Text('账本开始前的资金，计入「截止当日余额」。',
                  style: TextStyle(fontSize: 12, color: AppColors.muted)),
              const SizedBox(height: 10),
              TextField(
                controller: _openingCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(prefixText: '¥'),
              ),
              const SizedBox(height: 10),
              FilledButton(
                  onPressed: _saveOpening,
                  child: const Text('保存期初余额')),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // 数据导出
        PaddedCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('数据备份与导出',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              const Text('导出为 CSV，可用于 Excel 打开或归档。',
                  style: TextStyle(fontSize: 12, color: AppColors.muted)),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: _exportCsv,
                icon: const Icon(Icons.ios_share),
                label: const Text('导出 CSV 并分享'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const Center(
          child: Text('每日流水账本 v1.0 · 本地优先 · 数据仅存于你的设备与自建云端',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: AppColors.subtle)),
        ),
      ],
    );
  }
}
