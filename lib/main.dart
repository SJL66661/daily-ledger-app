import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'db/local_db.dart';
import 'state/ledger_provider.dart';
import 'sync/cloud_api.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 锁定竖屏，符合记账单手使用场景
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  // 状态栏浅色图标适配
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
  ));

  final db = LocalDb();
  final provider = LedgerProvider(db, const CloudConfig(baseUrl: ''));
  await provider.init();

  runApp(
    ChangeNotifierProvider.value(
      value: provider,
      child: MaterialApp(
        title: '每日流水账本',
        theme: AppTheme.light,
        debugShowCheckedModeBanner: false,
        home: const DailyLedgerApp(),
      ),
    ),
  );
}
