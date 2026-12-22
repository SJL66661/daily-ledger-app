import 'package:flutter/material.dart';

import '../models/entry.dart';
import '../theme/app_theme.dart';

/// 单条流水卡片：左滑删除（原生 Dismissible，手势流畅），点击进入编辑。
class EntryTile extends StatelessWidget {
  final Entry entry;
  final int balanceAfter;
  final VoidCallback onTap;
  final Future<bool> Function() onConfirmDelete;

  const EntryTile({
    super.key,
    required this.entry,
    required this.balanceAfter,
    required this.onTap,
    required this.onConfirmDelete,
  });

  @override
  Widget build(BuildContext context) {
    final isIncome = entry.type == EntryType.income;
    final color = isIncome ? AppColors.income : AppColors.expense;
    final soft = isIncome ? AppColors.incomeSoft : AppColors.expenseSoft;

    return Dismissible(
      key: ValueKey(entry.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        color: AppColors.expense,
        child: const Icon(Icons.delete_outline, color: Colors.white),
      ),
      confirmDismiss: (_) => onConfirmDelete(),
      child: InkWell(
        onTap: onTap,
        minimumSize: const Size.fromHeight(AppTheme.minTapTarget + 24),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(children: [
            Container(
              width: 42,
              height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: soft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                isIncome ? Icons.south_west : Icons.north_east,
                color: color,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Text(entry.category,
                        style: const TextStyle(
                            fontWeight: FontWeight.w600, fontSize: 15)),
                    const SizedBox(width: 6),
                    Text(entry.channel,
                        style: const TextStyle(
                            fontSize: 11, color: AppColors.subtle)),
                    if (entry.source == 'auto') ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 5, vertical: 1),
                        decoration: BoxDecoration(
                          color: AppColors.primarySoft,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text('自动',
                            style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: AppColors.primary)),
                      ),
                    ],
                  ]),
                  const SizedBox(height: 3),
                  Text(
                    entry.note.isEmpty ? entry.date : '${entry.date} · ${entry.note}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.muted),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${isIncome ? '+' : '-'}${formatMoney(entry.cents)}',
                  style: TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700, color: color),
                ),
                const SizedBox(height: 3),
                Text('余额 ${formatMoney(balanceAfter)}',
                    style: const TextStyle(
                        fontSize: 11, color: AppColors.subtle)),
              ],
            ),
          ]),
        ),
      ),
    );
  }
}
