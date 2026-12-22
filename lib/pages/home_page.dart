import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/entry.dart';
import '../state/ledger_provider.dart';
import '../theme/app_theme.dart';
import '../theme/constants.dart';
import '../widgets/entry_sheet.dart';
import '../widgets/entry_tile.dart';
import '../widgets/stat_card.dart';

/// 今日账本（首页）：当日收支余额卡片 + 日期切换 + 当日流水列表。
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String _date = AppConstants.today();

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

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<LedgerProvider>();
    final today = AppConstants.today();
    final isToday = _date == today;
    final dayEntries = provider.entries
        .where((e) => e.date == _date)
        .toList()
        .reversed
        .toList();
    final income = provider.totalIncome(_date, _date);
    final expense = provider.totalExpense(_date, _date);
    final balance = provider.balanceUntil(_date);

    return RefreshIndicator(
      onRefresh: () async {
        await provider.pullAutoEvents();
        await provider.syncNow();
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 96),
        children: [
          // 日期切换条
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                onPressed: () => setState(() => _date = AppConstants.shiftDate(_date, -1)),
                icon: const Icon(Icons.chevron_left),
              ),
              GestureDetector(
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: DateTime.tryParse(_date) ?? DateTime.now(),
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                    locale: const Locale('zh', 'CN'),
                  );
                  if (picked != null) {
                    setState(() => _date =
                        '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}');
                  }
                },
                child: Row(children: [
                  Text(_date + (isToday ? ' · 今天' : ''),
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w700)),
                  const SizedBox(width: 4),
                  const Icon(Icons.expand_more, size: 18),
                ]),
              ),
              IconButton(
                onPressed: () => setState(() => _date = AppConstants.shiftDate(_date, 1)),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          // 三张统计卡
          Row(children: [
            Expanded(
              child: StatCard(
                  label: '当日收入', value: formatMoney(income),
                  color: AppColors.income),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: StatCard(
                  label: '当日支出', value: formatMoney(expense),
                  color: AppColors.expense),
            ),
          ]),
          const SizedBox(height: 8),
          StatCard(
            label: '截止当日余额',
            value: formatMoney(balance),
            sub: '期初 ${formatMoney(provider.openingBalance)} + 累计净额',
            highlight: true,
          ),
          const SizedBox(height: 8),
          StatCard(
            label: '本月总消费',
            value: formatMoney(provider.monthExpense(
                DateTime.now().year, DateTime.now().month)),
            sub: '${DateTime.now().month} 月累计支出',
            color: AppColors.expense,
          ),
          const SizedBox(height: 16),
          // 当日明细
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('当日明细',
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w700)),
              Text('${dayEntries.length} 笔',
                  style: const TextStyle(fontSize: 12, color: AppColors.subtle)),
            ],
          ),
          const SizedBox(height: 8),
          if (dayEntries.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 40),
                child: Column(children: [
                  const Icon(Icons.receipt_long_outlined,
                      size: 40, color: AppColors.subtle),
                  const SizedBox(height: 8),
                  Text(isToday ? '今天还没有记账，点右下角＋记一笔' : '这一天没有流水'),
                ]),
              ),
            )
          else
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: dayEntries
                    .map((e) => EntryTile(
                          entry: e,
                          balanceAfter: provider.balanceById[e.id] ?? 0,
                          onTap: () => EntrySheet.show(context, editing: e),
                          onConfirmDelete: () => _confirmDelete(context, e),
                        ))
                    .toList(),
              ),
            ),
        ],
      ),
    );
  }
}
