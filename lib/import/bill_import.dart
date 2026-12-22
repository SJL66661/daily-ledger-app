import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:charset_converter/charset_converter.dart';
import 'package:file_picker/file_picker.dart';

import '../models/entry.dart';

/// 账单导入结果
class BillImportResult {
  final List<Entry> entries;
  final String platform; // wechat / alipay
  final String error;
  final int skipped;

  const BillImportResult({
    this.entries = const [],
    this.platform = '',
    this.error = '',
    this.skipped = 0,
  });

  bool get ok => error.isEmpty;
}

/// 微信 / 支付宝官方导出账单 CSV 导入（本机解析，不上传）
class BillImporter {
  static const int maxBytes = 20 * 1024 * 1024;

  /// 选择文件并解析；[platform] 由用户指定或自动识别
  static Future<BillImportResult> pickAndParse({String? platform}) async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['csv', 'txt'],
      withData: true,
    );
    if (res == null || res.files.isEmpty) {
      return const BillImportResult(error: '未选择文件');
    }
    final file = res.files.first;
    final bytes = file.bytes;
    if (bytes == null || bytes.isEmpty) {
      final path = file.path;
      if (path == null) return const BillImportResult(error: '无法读取文件');
      // 大文件时按路径读取
      final f = await File(path).readAsBytes();
      return _parseBytes(f, platform: platform);
    }
    if (bytes.length > maxBytes) {
      return const BillImportResult(error: '文件超过 20 MB，请按月拆分后导入');
    }
    return _parseBytes(bytes, platform: platform);
  }

  static Future<BillImportResult> _parseBytes(
    Uint8List bytes, {
    String? platform,
  }) async {
    if (bytes.length > maxBytes) {
      return const BillImportResult(error: '文件超过 20 MB');
    }
    String text;
    try {
      text = utf8.decode(bytes, allowMalformed: true);
      final bad = (text.split('').where((c) => c == '\uFFFD')).length;
      if (bad > 5) {
        // 微信/支付宝部分账单为 GBK 编码
        text = await CharsetConverter.decode('GBK', bytes);
      }
    } catch (_) {
      try {
        text = await CharsetConverter.decode('GBK', bytes);
      } catch (_) {
        return const BillImportResult(error: '无法识别文件编码（需 UTF-8 或 GBK）');
      }
    }
    return parseBillCsv(text, platform: platform);
  }

  /// 解析账单文本，返回结构化流水；纯函数，便于测试
  static BillImportResult parseBillCsv(String text, {String? platform}) {
    final rows = _parseCsv(text);
    if (rows.length < 2) {
      return const BillImportResult(error: '文件内容为空或行数不足');
    }
    int headerIdx = -1;
    for (int i = 0; i < rows.length && i < 30; i++) {
      final line = rows[i].join('|');
      if (line.contains('时间') && line.contains('金额')) {
        headerIdx = i;
        break;
      }
    }
    if (headerIdx == -1) {
      return const BillImportResult(
          error: '未识别到账单表头（需包含「时间」与「金额」列），请确认导出的是 CSV 原始账单');
    }
    final h = rows[headerIdx];
    final col = {
      'time': _findColumn(h, ['交易时间', '交易创建时间', '记账时间', '付款时间', '时间']),
      'amount': _findColumn(h, ['金额(元)', '金额（元）', '金额']),
      'direction': _findColumn(h, ['收/支', '收支', '收支类型', '资金状态']),
      'merchant': _findColumn(h, ['交易对方', '交易对方名称', '商户名称', '商户', '对方'],
          exclude: ['订单号', '交易号']),
      'status': _findColumn(h, ['当前状态', '交易状态', '状态'], exclude: ['订单号']),
      'txnId': _findColumn(h, ['交易单号', '交易号', '交易订单号', '订单号']),
      'note': _findColumn(h, ['备注', '商品名称', '商品', '说明'],
          exclude: ['订单号', '交易号']),
    };
    if (col['time'] == -1 || col['amount'] == -1) {
      return const BillImportResult(
          error: '表头缺少必要的「交易时间」或「金额」列，无法通过校验');
    }

    final detectedPlatform = platform ??
        (rows.sublist(0, headerIdx + 1).join(' ').contains('支付宝')
            ? 'alipay'
            : 'wechat');
    final now = DateTime.now().millisecondsSinceEpoch;
    final out = <Entry>[];
    int skipped = 0;

    for (int k = headerIdx + 1; k < rows.length; k++) {
      final cells = rows[k];
      String cell(int idx) =>
          idx >= 0 && idx < cells.length ? cells[idx].trim() : '';
      final rawTime = cell(col['time']!);
      final rawAmount = cell(col['amount']!).replaceAll(RegExp(r'[¥￥,\s]'), '');
      if (rawTime.isEmpty || rawAmount.isEmpty) {
        skipped++;
        continue;
      }
      final m = RegExp(
              r'(\d{4})[-/年](\d{1,2})[-/月](\d{1,2})[日\s]*(\d{1,2}):(\d{2})(?::(\d{2}))?')
          .firstMatch(rawTime);
      if (m == null) {
        skipped++;
        continue;
      }
      final date =
          '${m.group(1)}-${_pad(int.parse(m.group(2)!))}-${_pad(int.parse(m.group(3)!))}';
      final time =
          '$date ${_pad(int.parse(m.group(4)!))}:${m.group(5)}:${m.group(6) ?? '00'}';
      final amt = double.tryParse(rawAmount);
      if (amt == null || amt <= 0) {
        skipped++;
        continue;
      }
      final cents = (amt * 100).round();
      if (cents > 999999999) {
        skipped++;
        continue;
      }
      final rawDir = cell(col['direction']!);
      if (rawDir.contains('不计收支') || rawDir.contains('中性')) {
        skipped++;
        continue;
      }
      final type = rawDir.contains('收入') ||
              rawDir.contains('转入') ||
              rawDir.contains('入账') ||
              rawDir.contains('收款')
          ? EntryType.income
          : EntryType.expense;

      var merchant = cell(col['merchant']!);
      final note = cell(col['note']!);
      final txnId = cell(col['txnId']!);
      if (merchant.isEmpty) merchant = note.isEmpty ? '未知商户' : note.substring(0, note.length > 20 ? 20 : note.length);

      // 去重键：平台 + 交易单号/交易时间 + 金额，避免重复导入
      final key = 'bill|$detectedPlatform|${txnId.isNotEmpty ? txnId : time}|$cents';
      out.add(Entry(
        id: 'bill-$key',
        date: date,
        type: type,
        cents: cents,
        category: '其他',
        channel: detectedPlatform == 'wechat' ? '微信' : '支付宝',
        note: merchant,
        createdAt: now,
        updatedAt: now,
        source: 'bill',
        notifyKey: key,
      ));
    }
    if (out.isEmpty) {
      return BillImportResult(
          error: '解析完成但未提取到有效交易行，请检查账单格式',
          skipped: skipped);
    }
    return BillImportResult(
        entries: out, platform: detectedPlatform, skipped: skipped);
  }

  static String _pad(int n) => n < 10 ? '0$n' : '$n';

  static int _findColumn(List<String> headers, List<String> keywords,
      {List<String> exclude = const []}) {
    for (int pass = 0; pass < 2; pass++) {
      for (final kw in keywords) {
        for (int i = 0; i < headers.length; i++) {
          final h = headers[i].replaceAll(RegExp(r'\s'), '');
          if (exclude.any((x) => h.contains(x))) continue;
          if (pass == 0 ? h == kw : h.contains(kw)) return i;
        }
      }
    }
    return -1;
  }

  /// 解析 CSV（支持引号包裹、转义双引号、逗号与换行）
  static List<List<String>> _parseCsv(String text) {
    text = text.replaceFirst('\uFEFF', '');
    final rows = <List<String>>[];
    var row = <String>[];
    var field = '';
    var inQuotes = false;
    for (int i = 0; i < text.length; i++) {
      final c = text[i];
      if (inQuotes) {
        if (c == '"') {
          if (i + 1 < text.length && text[i + 1] == '"') {
            field += '"';
            i++;
          } else {
            inQuotes = false;
          }
        } else {
          field += c;
        }
      } else {
        if (c == '"') {
          inQuotes = true;
        } else if (c == ',') {
          row.add(field.trim());
          field = '';
        } else if (c == '\n' || c == '\r') {
          if (c == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
          row.add(field.trim());
          if (row.any((x) => x.isNotEmpty)) rows.add(row);
          row = <String>[];
          field = '';
        } else {
          field += c;
        }
      }
    }
    row.add(field.trim());
    if (row.any((x) => x.isNotEmpty)) rows.add(row);
    return rows;
  }
}
