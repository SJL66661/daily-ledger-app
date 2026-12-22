import 'dart:convert';

/// 收支类型
enum EntryType { income, expense }

extension EntryTypeX on EntryType {
  String get code => this == EntryType.income ? 'income' : 'expense';
  String get label => this == EntryType.income ? '收入' : '支出';
  static EntryType fromCode(String code) =>
      code == 'income' ? EntryType.income : EntryType.expense;
}

/// 一条流水记录。金额以整数「分」存储，避免浮点误差。
/// [updatedAt] 与 [deleted] 用于多端增量同步（Last-Write-Wins）。
class Entry {
  final String id;
  final String date; // yyyy-MM-dd（归属业务日期）
  final EntryType type;
  final int cents; // 正整数，单位：分
  final String category;
  final String channel;
  final String note;
  final int createdAt; // 毫秒时间戳
  final int updatedAt; // 毫秒时间戳，用于同步冲突判定
  final bool deleted; // 软删除标记，便于多端同步删除
  final String source; // manual | auto（通知自动记账）
  final String notifyKey; // 自动记账去重键（通知唯一标识）

  const Entry({
    required this.id,
    required this.date,
    required this.type,
    required this.cents,
    required this.category,
    required this.channel,
    required this.note,
    required this.createdAt,
    required this.updatedAt,
    this.deleted = false,
    this.source = 'manual',
    this.notifyKey = '',
  });

  Entry copyWith({
    String? date,
    EntryType? type,
    int? cents,
    String? category,
    String? channel,
    String? note,
    int? updatedAt,
    bool? deleted,
    String? source,
    String? notifyKey,
  }) {
    return Entry(
      id: id,
      date: date ?? this.date,
      type: type ?? this.type,
      cents: cents ?? this.cents,
      category: category ?? this.category,
      channel: channel ?? this.channel,
      note: note ?? this.note,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deleted: deleted ?? this.deleted,
      source: source ?? this.source,
      notifyKey: notifyKey ?? this.notifyKey,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'date': date,
        'type': type.code,
        'cents': cents,
        'category': category,
        'channel': channel,
        'note': note,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'deleted': deleted ? 1 : 0,
        'source': source,
        'notify_key': notifyKey,
      };

  factory Entry.fromMap(Map<String, dynamic> m) => Entry(
        id: m['id'] as String,
        date: m['date'] as String,
        type: EntryTypeX.fromCode(m['type'] as String),
        cents: (m['cents'] as num).toInt(),
        category: (m['category'] as String?) ?? '其他',
        channel: (m['channel'] as String?) ?? '其他',
        note: (m['note'] as String?) ?? '',
        createdAt: (m['created_at'] as num).toInt(),
        updatedAt: (m['updated_at'] as num).toInt(),
        deleted: ((m['deleted'] as num?) ?? 0) == 1,
        source: (m['source'] as String?) ?? 'manual',
        notifyKey: (m['notify_key'] as String?) ?? '',
      );

  String toJson() => jsonEncode(toMap());

  factory Entry.fromJson(String source) =>
      Entry.fromMap(jsonDecode(source) as Map<String, dynamic>);
}

/// 每日汇总统计
class DailySummary {
  final String date;
  final int income;
  final int expense;
  final int count;
  final int balance; // 截止当日余额

  const DailySummary({
    required this.date,
    required this.income,
    required this.expense,
    required this.count,
    required this.balance,
  });

  int get net => income - expense;
}
