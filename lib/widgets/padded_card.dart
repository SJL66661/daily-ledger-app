import 'package:flutter/material.dart';

/// Flutter 的 Card 不支持 padding 参数，这里统一封装「带内边距的卡片」。
class PaddedCard extends StatelessWidget {
  final Widget? child;
  final EdgeInsetsGeometry padding;

  const PaddedCard({
    super.key,
    this.child,
    this.padding = EdgeInsets.zero,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(padding: padding, child: child),
    );
  }
}
