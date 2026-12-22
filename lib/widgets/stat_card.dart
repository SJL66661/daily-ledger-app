import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class StatCard extends StatelessWidget {
  final String label;
  final String value;
  final String? sub;
  final Color? color;
  final bool highlight;

  const StatCard({
    super.key,
    required this.label,
    required this.value,
    this.sub,
    this.color,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        gradient: highlight
            ? const LinearGradient(
                colors: [Color(0xFF6366F1), Color(0xFF4338CA)])
            : null,
        color: highlight ? null : AppColors.surface,
        border: highlight ? null : Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(
                  fontSize: 11,
                  color: highlight ? Colors.white70 : AppColors.muted)),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value,
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: highlight ? Colors.white : (color ?? AppColors.text))),
          ),
          if (sub != null) ...[
            const SizedBox(height: 2),
            Text(sub!,
                style: TextStyle(
                    fontSize: 10,
                    color: highlight ? Colors.white70 : AppColors.subtle)),
          ],
        ],
      ),
    );
  }
}
