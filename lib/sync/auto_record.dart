import 'dart:convert';

import 'package:flutter/services.dart';

/// 一条来自系统通知的自动记账事件（由 Android 本机解析，不含通知原文）
class AutoEvent {
  final String notifyKey;
  final String date;
  final String type; // income / expense
  final int cents;
  final String category;
  final String channel;
  final String merchant;
  final String note;
  final String platform;
  final int createdAt;

  const AutoEvent({
    required this.notifyKey,
    required this.date,
    required this.type,
    required this.cents,
    required this.category,
    required this.channel,
    required this.merchant,
    required this.note,
    required this.platform,
    required this.createdAt,
  });

  factory AutoEvent.fromMap(Map<String, dynamic> m) => AutoEvent(
        notifyKey: (m['notify_key'] as String?) ?? '',
        date: (m['date'] as String?) ?? '',
        type: (m['type'] as String?) ?? 'expense',
        cents: (m['cents'] as num?)?.toInt() ?? 0,
        category: (m['category'] as String?) ?? '其他',
        channel: (m['channel'] as String?) ?? '其他',
        merchant: (m['merchant'] as String?) ?? '',
        note: (m['note'] as String?) ?? '自动记账',
        platform: (m['platform'] as String?) ?? '',
        createdAt: (m['created_at'] as num?)?.toInt() ?? 0,
      );
}

/// 与 Android 原生通知监听服务通信的通道
class AutoRecordBridge {
  static const MethodChannel _channel =
      MethodChannel('daily_ledger/auto_record');

  static Future<bool> isPermissionGranted() async {
    try {
      return (await _channel.invokeMethod<bool>('isPermissionGranted')) ?? false;
    } on PlatformException {
      return false;
    }
  }

  static Future<bool> openPermissionSettings() async {
    try {
      return (await _channel.invokeMethod<bool>('openPermissionSettings')) ?? false;
    } on PlatformException {
      return false;
    }
  }

  static Future<void> setEnabled(bool enabled) async {
    try {
      await _channel.invokeMethod('setEnabled', {'enabled': enabled});
    } on PlatformException {
      // 忽略
    }
  }

  static Future<bool> isEnabled() async {
    try {
      return (await _channel.invokeMethod<bool>('isEnabled')) ?? true;
    } on PlatformException {
      return true;
    }
  }

  /// 拉取并清空本机待导入事件队列
  static Future<List<AutoEvent>> drainEvents() async {
    try {
      final raw = await _channel.invokeMethod<String>('drainEvents');
      if (raw == null || raw.isEmpty) return [];
      final list = jsonDecode(raw) as List;
      return list
          .whereType<Map>()
          .map((m) => AutoEvent.fromMap(Map<String, dynamic>.from(m)))
          .toList();
    } on PlatformException {
      return [];
    } on FormatException {
      return [];
    }
  }
}
