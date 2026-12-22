import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';

/// 自定义金额数字键盘：避免系统软键盘弹起遮挡，单手可达，触控热区充足。
class AmountKeypad extends StatelessWidget {
  final TextEditingController controller;
  final VoidCallback? onDone;

  const AmountKeypad({
    super.key,
    required this.controller,
    this.onDone,
  });

  void _press(BuildContext context, String key) {
    HapticFeedback.selectionClick();
    if (key == 'done') {
      onDone?.call();
      return;
    }
    final text = controller.text;
    if (key == 'del') {
      controller.text = text.isEmpty ? '' : text.substring(0, text.length - 1);
    } else if (key == '.') {
      if (!text.contains('.')) controller.text = text.isEmpty ? '0.' : '$text.';
    } else {
      if (text.contains('.')) {
        if (text.split('.')[1].length >= 2) return;
      } else if (text.length >= 7) {
        return;
      }
      controller.text = text == '0' ? key : text + key;
    }
    controller.selection =
        TextSelection.collapsed(offset: controller.text.length);
  }

  Widget _key(
    BuildContext context,
    String label, {
    String? value,
    bool accent = false,
  }) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Material(
          color: accent ? AppColors.primary : Colors.white,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => _press(context, value ?? label),
            child: Container(
              alignment: Alignment.center,
              height: AppTheme.minTapTarget + 6,
              child: Text(
                label,
                style: TextStyle(
                  fontSize: accent ? 16 : 22,
                  fontWeight: FontWeight.w600,
                  color: accent ? Colors.white : AppColors.text,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFFE9EDF5),
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(children: [
            _key(context, '1'), _key(context, '2'), _key(context, '3'),
            _key(context, '⌫', value: 'del'),
          ]),
          Row(children: [
            _key(context, '4'), _key(context, '5'), _key(context, '6'),
            _key(context, '完成', value: 'done', accent: true),
          ]),
          Row(children: [
            _key(context, '7'), _key(context, '8'), _key(context, '9'),
            _key(context, '.'),
          ]),
          Row(children: [
            _key(context, '0'),
          ]),
        ],
      ),
    );
  }
}
