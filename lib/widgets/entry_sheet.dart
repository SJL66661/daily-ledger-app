import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/entry.dart';
import '../state/ledger_provider.dart';
import '../theme/app_theme.dart';
import '../theme/constants.dart';
import 'amount_keypad.dart';

/// 底部抽屉记账 / 编辑页：单手操作、自定义数字键盘、类型与分类快捷选择。
class EntrySheet extends StatefulWidget {
  final Entry? editing;
  final String? initialDate;

  const EntrySheet({super.key, this.editing, this.initialDate});

  static Future<void> show(
    BuildContext context, {
    Entry? editing,
    String? initialDate,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => EntrySheet(editing: editing, initialDate: initialDate),
    );
  }

  @override
  State<EntrySheet> createState() => _EntrySheetState();
}

class _EntrySheetState extends State<EntrySheet> {
  late EntryType _type;
  late final TextEditingController _amountCtrl;
  late final TextEditingController _noteCtrl;
  late String _date;
  late String _category;
  late String _channel;
  String? _error;

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    _type = e?.type ?? EntryType.expense;
    _amountCtrl = TextEditingController(
      text: e == null ? '' : (e.cents / 100).toStringAsFixed(2),
    );
    _noteCtrl = TextEditingController(text: e?.note ?? '');
    _date = e?.date ?? widget.initialDate ?? AppConstants.today();
    _category = e?.category ?? AppConstants.categories[_type]!.first;
    _channel = e?.channel ?? AppConstants.channels.first;
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final cents = parseAmount(_amountCtrl.text);
    if (cents == null) {
      setState(() => _error = '请输入大于 0 的有效金额（最多两位小数）');
      return;
    }
    if (!AppConstants.isValidDate(_date)) {
      setState(() => _error = '请选择有效日期');
      return;
    }
    final provider = context.read<LedgerProvider>();
    if (widget.editing == null) {
      await provider.addEntry(
        date: _date,
        type: _type,
        cents: cents,
        category: _category,
        channel: _channel,
        note: _noteCtrl.text,
      );
    } else {
      await provider.updateEntry(
        widget.editing!,
        date: _date,
        type: _type,
        cents: cents,
        category: _category,
        channel: _channel,
        note: _noteCtrl.text,
      );
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(_date) ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      locale: const Locale('zh', 'CN'),
    );
    if (picked != null && mounted) {
      setState(() => _date =
          '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final cats = AppConstants.categories[_type]!;
    if (!cats.contains(_category)) _category = cats.first;
    final bottom = MediaQuery.of(context).viewInsets.bottom;

    return AnimatedPadding(
      padding: EdgeInsets.only(bottom: bottom),
      duration: const Duration(milliseconds: 150),
      child: Container(
        decoration: const BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 顶部把手
                Container(
                  margin: const EdgeInsets.only(top: 10, bottom: 6),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.subtle.withOpacity(.4),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            widget.editing == null ? '记一笔' : '编辑流水',
                            style: const TextStyle(
                                fontSize: 17, fontWeight: FontWeight.w700),
                          ),
                          IconButton(
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(Icons.close),
                            visualDensity: VisualDensity.compact,
                          ),
                        ],
                      ),
                      // 收入 / 支出切换
                      Container(
                        height: AppTheme.minTapTarget,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(children: [
                          Expanded(
                            child: GestureDetector(
                              onTap: () => setState(() {
                                _type = EntryType.expense;
                                _category = AppConstants.categories[_type]!.first;
                              }),
                              child: Container(
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: _type == EntryType.expense
                                      ? AppColors.expense
                                      : null,
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: Text('支出',
                                    style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: _type == EntryType.expense
                                            ? Colors.white
                                            : AppColors.muted)),
                              ),
                            ),
                          ),
                          Expanded(
                            child: GestureDetector(
                              onTap: () => setState(() {
                                _type = EntryType.income;
                                _category = AppConstants.categories[_type]!.first;
                              }),
                              child: Container(
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: _type == EntryType.income
                                      ? AppColors.income
                                      : null,
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: Text('收入',
                                    style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: _type == EntryType.income
                                            ? Colors.white
                                            : AppColors.muted)),
                              ),
                            ),
                          ),
                        ]),
                      ),
                      const SizedBox(height: 10),
                      // 金额显示（只读，由自定义键盘输入）
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            const Text('¥',
                                style: TextStyle(
                                    fontSize: 24, fontWeight: FontWeight.w600)),
                            const SizedBox(width: 6),
                            Expanded(
                              child: TextField(
                                controller: _amountCtrl,
                                readOnly: true,
                                showCursor: false,
                                style: const TextStyle(
                                    fontSize: 38,
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: [
                                      FontFeature.tabularFigures()
                                    ]),
                                decoration: const InputDecoration(
                                    border: InputBorder.none,
                                    hintText: '0.00',
                                    filled: false,
                                    contentPadding: EdgeInsets.zero),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text(_error!,
                              style: const TextStyle(
                                  color: AppColors.expense, fontSize: 12)),
                        ),
                      // 日期 + 渠道
                      Row(children: [
                        Expanded(
                          child: InkWell(
                            onTap: _pickDate,
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              height: AppTheme.minTapTarget,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: AppColors.border),
                              ),
                              child: Row(children: [
                                const Icon(Icons.calendar_today_outlined,
                                    size: 18, color: AppColors.muted),
                                const SizedBox(width: 8),
                                Text(_date,
                                    style: const TextStyle(fontSize: 13)),
                              ]),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: _channel,
                            decoration: const InputDecoration(),
                            items: AppConstants.channels
                                .map((c) => DropdownMenuItem(
                                    value: c, child: Text(c)))
                                .toList(),
                            onChanged: (v) =>
                                setState(() => _channel = v ?? _channel),
                          ),
                        ),
                      ]),
                      const SizedBox(height: 10),
                      // 分类横向快捷标签（可横向滚动）
                      SizedBox(
                        height: 38,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: cats.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(width: 8),
                          itemBuilder: (_, i) {
                            final c = cats[i];
                            final selected = c == _category;
                            return ChoiceChip(
                              label: Text(c),
                              selected: selected,
                              selectedColor: AppColors.primarySoft,
                              labelStyle: TextStyle(
                                  color: selected
                                      ? AppColors.primary
                                      : AppColors.muted,
                                  fontWeight: selected
                                      ? FontWeight.w700
                                      : FontWeight.normal),
                              onSelected: (_) =>
                                  setState(() => _category = c),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 8),
                      // 备注（呼出系统键盘，仅此一处）
                      TextField(
                        controller: _noteCtrl,
                        maxLength: 60,
                        decoration: const InputDecoration(
                          hintText: '备注（选填）',
                          counterText: '',
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                // 自定义数字键盘
                AmountKeypad(
                  controller: _amountCtrl,
                  onDone: _save,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
