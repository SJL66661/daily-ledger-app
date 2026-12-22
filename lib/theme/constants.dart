import '../models/entry.dart';

class AppConstants {
  static const categories = {
    EntryType.expense: [
      '餐饮', '交通', '购物', '居住', '娱乐', '医疗', '教育', '人情', '通讯', '其他'
    ],
    EntryType.income: [
      '工资', '奖金', '兼职', '理财', '报销', '退款', '红包', '其他'
    ],
  };

  static const channels = ['现金', '支付宝', '微信', '银行卡', '其他'];

  static String today() {
    final n = DateTime.now();
    return '${n.year}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
  }

  static String shiftDate(String date, int delta) {
    final p = date.split('-');
    final d = DateTime(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
    d = d.add(Duration(days: delta));
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  static bool isValidDate(String s) {
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s)) return false;
    final p = s.split('-');
    final d = DateTime.tryParse(s);
    return d != null &&
        d.year == int.parse(p[0]) &&
        d.month == int.parse(p[1]) &&
        d.day == int.parse(p[2]);
  }
}
