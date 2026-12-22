import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/entry.dart';
import '../state/ledger_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/padded_card.dart';

/// 统计页：月度收支趋势柱状图 + 分类占比 + 每日汇总列表。
class StatsPage extends StatefulWidget {
  const StatsPage({super.key});

  @override
  State<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends State<StatsPage> {
  late int _year;
  late int _month;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _year = now.year;
    _month = now.month;
  }

  void _shiftMonth(int delta) {
    final d = DateTime(_year, _month + delta, 1);
    setState(() {
      _year = d.year;
      _month = d.month;
    });
  }

  String get _prefix =>
      '$_year-${_month.toString().padLeft(2, '0')}-';

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<LedgerProvider>();
    final daysInMonth = DateTime(_year, _month + 1, 0).day;
    final monthEntries = provider.entries
        .where((e) => e.date.startsWith(_prefix))
        .toList();
    final income = monthEntries
        .where((e) => e.type == EntryType.income)
        .fold<int>(0, (s, e) => s + e.cents);
    final expense = monthEntries
        .where((e) => e.type == EntryType.expense)
        .fold<int>(0, (s, e) => s + e.cents);
    final monthExpenseDays = monthEntries
        .where((e) => e.type == EntryType.expense)
        .map((e) => e.date)
        .toSet()
        .length;

    // 按日汇总（元，用于图表）
    final dailyIn = List<double>.filled(daysInMonth, 0);
    final dailyOut = List<double>.filled(daysInMonth, 0);
    for (final e in monthEntries) {
      final day = int.parse(e.date.split('-')[2]) - 1;
      if (day < 0 || day >= daysInMonth) continue;
      if (e.type == EntryType.income) {
        dailyIn[day] += e.cents / 100;
      } else {
        dailyOut[day] += e.cents / 100;
      }
    }
    final maxY = [
      ...dailyIn,
      ...dailyOut,
    ].fold<double>(10, (m, v) => v > m ? v : m).ceilToDouble();

    // 支出分类占比
    final byCat = <String, int>{};
    for (final e in monthEntries.where((e) => e.type == EntryType.expense)) {
      byCat[e.category] = (byCat[e.category] ?? 0) + e.cents;
    }
    final catList = byCat.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 96),
      children: [
        // 月份切换
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton(
                onPressed: () => _shiftMonth(-1),
                icon: const Icon(Icons.chevron_left)),
            Text('$_year 年 $_month 月',
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w700)),
            IconButton(
                onPressed: () => _shiftMonth(1),
                icon: const Icon(Icons.chevron_right)),
          ],
        ),
        // 本月总消费（醒目卡片）
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: const LinearGradient(
                colors: [Color(0xFFDC2626), Color(0xFFB91C1C)]),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('$_year 年 $_month 月总消费',
                  style: const TextStyle(
                      fontSize: 12, color: Colors.white70)),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(formatMoney(expense),
                    style: const TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w700,
                        color: Colors.white)),
              ),
              const SizedBox(height: 6),
              Text(
                '消费 ${monthExpenseDays} 天 · 日均 ${formatMoney(monthExpenseDays == 0 ? 0 : (expense / monthExpenseDays).round())}',
                style: const TextStyle(fontSize: 11, color: Colors.white70),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        // 月度汇总
        Row(children: [
          Expanded(
            child: _MiniStat(
                label: '月收入', value: formatMoney(income),
                color: AppColors.income),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _MiniStat(
                label: '月支出', value: formatMoney(expense),
                color: AppColors.expense),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _MiniStat(
                label: '月净额', value: formatMoney(income - expense),
                color: AppColors.primary),
          ),
        ]),
        const SizedBox(height: 14),
        // 柱状图
        PaddedCard(
          padding: const EdgeInsets.fromLTRB(10, 14, 10, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(left: 6, bottom: 10),
                child: Text('每日收支趋势',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
              ),
              SizedBox(
                height: 200,
                child: BarChart(
                  BarChartData(
                    maxY: maxY,
                    barGroups: List.generate(daysInMonth, (i) {
                      return BarChartGroupData(x: i, barRods: [
                        BarChartRodData(
                            toY: dailyIn[i],
                            color: AppColors.income,
                            width: 4,
                            borderRadius: BorderRadius.circular(2)),
                        BarChartRodData(
                            toY: dailyOut[i],
                            color: AppColors.expense,
                            width: 4,
                            borderRadius: BorderRadius.circular(2)),
                      ]);
                    }),
                    borderData: FlBorderData(show: false),
                    gridData: const FlGridData(show: false),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false)),
                      rightTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false)),
                      leftTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false)),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          interval: 5,
                          getTitlesWidget: (v, _) => Text(
                            '${v.toInt() + 1}',
                            style: const TextStyle(
                                fontSize: 10, color: AppColors.subtle),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: const [
                  _Legend(color: AppColors.income, label: '收入'),
                  SizedBox(width: 20),
                  _Legend(color: AppColors.expense, label: '支出'),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        // 支出分类占比
        PaddedCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('支出分类占比',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              if (catList.isEmpty)
                const Text('本月暂无支出',
                    style: TextStyle(color: AppColors.subtle, fontSize: 12))
              else
                ...catList.map((e) {
                  final pct = expense == 0 ? 0.0 : e.value / expense;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(e.key,
                                style: const TextStyle(fontSize: 13)),
                            Text(
                                '${formatMoney(e.value)}  ${(pct * 100).toStringAsFixed(0)}%',
                                style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.muted)),
                          ],
                        ),
                        const SizedBox(height: 4),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: pct,
                            minHeight: 6,
                            backgroundColor: AppColors.border,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                  );
                }),
            ],
          ),
        ),
        const SizedBox(height: 14),
        // 每日汇总列表
        PaddedCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('每日汇总',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              ...provider.dailySummaries
                  .where((s) => s.date.startsWith(_prefix))
                  .toList()
                  .reversed
                  .map((s) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(s.date.substring(5),
                                style: const TextStyle(fontSize: 12)),
                            Text('收 ${formatMoney(s.income)}',
                                style: const TextStyle(
                                    fontSize: 12, color: AppColors.income)),
                            Text('支 ${formatMoney(s.expense)}',
                                style: const TextStyle(
                                    fontSize: 12, color: AppColors.expense)),
                            Text('余 ${formatMoney(s.balance)}',
                                style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600)),
                          ],
                        ),
                      )),
            ],
          ),
        ),
      ],
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _MiniStat(
      {required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 10, color: AppColors.muted)),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value,
                style: TextStyle(
                    fontSize: 14, fontWeight: FontWeight.w700, color: color)),
          ),
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  final Color color;
  final String label;
  const _Legend({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Container(width: 10, height: 10, color: color),
      const SizedBox(width: 5),
      Text(label, style: const TextStyle(fontSize: 11, color: AppColors.muted)),
    ]);
  }
}
