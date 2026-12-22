import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/entry.dart';
import '../state/ledger_provider.dart';
import '../theme/app_theme.dart';
import '../theme/constants.dart';
import '../widgets/entry_sheet.dart';
import '../widgets/entry_tile.dart';

/// 明细 / 历史页：按日期范围、类型、分类、渠道、关键词筛选。
class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  String _from = '';
  String _to = '';
  String _type = 'all';
  String? _category;
  String? _channel;
  final _kw = TextEditingController();

  Future<bool> _confirmDelete(BuildContext context, Entry entry) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('删除流水'),
        content: Text('确定删除 ${entry.category} ${formatMoney(entry.cents)} 吗？'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('删除')),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      await context.read<LedgerProvider>().deleteEntry(entry);
    }
    return ok ?? false;
  }

  Future<void> _pickRange() async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      locale: const Locale('zh', 'CN'),
    );
    if (range != null) {
      String fmt(DateTime d) =>
          '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      setState(() {
        _from = fmt(range.start);
        _to = fmt(range.end);
      });
    }
  }

  void _reset() {
    setState(() {
      _from = '';
      _to = '';
      _type = 'all';
      _category = null;
      _channel = null;
      _kw.clear();
    });
  }

  @override
  void dispose() {
    _kw.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<LedgerProvider>();
    final kw = _kw.text.trim().toLowerCase();
    final list = provider.entries.where((e) {
      if (_from.isNotEmpty && e.date.compareTo(_from) < 0) return false;
      if (_to.isNotEmpty && e.date.compareTo(_to) > 0) return false;
      if (_type != 'all' && e.type.code != _type) return false;
      if (_category != null && e.category != _category) return false;
      if (_channel != null && e.channel != _channel) return false;
      if (kw.isNotEmpty &&
          !e.note.toLowerCase().contains(kw) &&
          !e.category.toLowerCase().contains(kw)) {
        return false;
      }
      return true;
    }).toList().reversed.toList();

    final income = list
        .where((e) => e.type == EntryType.income)
        .fold<int>(0, (s, e) => s + e.cents);
    final expense = list
        .where((e) => e.type == EntryType.expense)
        .fold<int>(0, (s, e) => s + e.cents);

    return Column(
      children: [
        // 筛选区（可折叠感：紧凑横排）
        Container(
          color: AppColors.surface,
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: Column(children: [
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickRange,
                  icon: const Icon(Icons.date_range, size: 16),
                  label: Text(
                    _from.isEmpty ? '选择日期范围' : '$_from ~ $_to',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              TextButton(onPressed: _reset, child: const Text('重置')),
              IconButton(
                tooltip: '导入账单 CSV',
                visualDensity: VisualDensity.compact,
                onPressed: () async {
                  final r = await context.read<LedgerProvider>().importBill();
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(r.ok
                        ? '导入成功：新增 ${r.entries.length} 笔，跳过 ${r.skipped} 笔'
                        : '导入失败：${r.error}'),
                  ));
                },
                icon: const Icon(Icons.upload_file, size: 20),
              ),
            ]),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: _type,
                  isExpanded: true,
                  decoration: const InputDecoration(
                      isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8)),
                  items: const [
                    DropdownMenuItem(value: 'all', child: Text('全部类型')),
                    DropdownMenuItem(value: 'income', child: Text('收入')),
                    DropdownMenuItem(value: 'expense', child: Text('支出')),
                  ],
                  onChanged: (v) => setState(() => _type = v ?? 'all'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: _channel,
                  isExpanded: true,
                  decoration: const InputDecoration(
                      isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8)),
                  items: [
                    const DropdownMenuItem<String>(value: null, child: Text('全部渠道')),
                    ...AppConstants.channels.map((c) =>
                        DropdownMenuItem<String>(value: c, child: Text(c))),
                  ],
                  onChanged: (v) => setState(() => _channel = v),
                ),
              ),
            ]),
            const SizedBox(height: 8),
            TextField(
              controller: _kw,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                isDense: true,
                hintText: '搜索备注 / 分类',
                prefixIcon: Icon(Icons.search, size: 18),
                contentPadding: EdgeInsets.symmetric(vertical: 8),
              ),
            ),
          ]),
        ),
        // 结果统计
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('共 ${list.length} 笔',
                  style: const TextStyle(fontSize: 12, color: AppColors.muted)),
              Row(children: [
                Text('收 ${formatMoney(income)}',
                    style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.income)),
                const SizedBox(width: 10),
                Text('支 ${formatMoney(expense)}',
                    style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.expense)),
              ]),
            ],
          ),
        ),
        // 明细列表
        Expanded(
          child: list.isEmpty
              ? ListView(
                  padding: const EdgeInsets.all(40),
                  children: [
                    Icon(Icons.search_off_outlined,
                        size: 40, color: AppColors.subtle.withOpacity(.6)),
                    const SizedBox(height: 8),
                    const Center(
                        child: Text('没有符合条件的流水',
                            style: TextStyle(color: AppColors.muted))),
                  ],
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 96),
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final e = list[i];
                    return Card(
                      clipBehavior: Clip.antiAlias,
                      child: EntryTile(
                        entry: e,
                        balanceAfter: provider.balanceById[e.id] ?? 0,
                        onTap: () => EntrySheet.show(context, editing: e),
                        onConfirmDelete: () => _confirmDelete(context, e),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
