import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'pages/history_page.dart';
import 'pages/home_page.dart';
import 'pages/settings_page.dart';
import 'pages/stats_page.dart';
import 'state/ledger_provider.dart';
import 'sync/sync_manager.dart';
import 'theme/app_theme.dart';
import 'widgets/entry_sheet.dart';

class DailyLedgerApp extends StatefulWidget {
  const DailyLedgerApp({super.key});

  @override
  State<DailyLedgerApp> createState() => _DailyLedgerAppState();
}

class _DailyLedgerAppState extends State<DailyLedgerApp> {
  int _index = 0;
  final _pages = const [
    HomePage(),
    HistoryPage(),
    StatsPage(),
    SettingsPage(),
  ];

  void _onFabPressed() => EntrySheet.show(context);

  @override
  Widget build(BuildContext context) {
    final syncStatus = context.watch<LedgerProvider>().syncStatus;
    return Scaffold(
      appBar: AppBar(
        title: const Text('每日流水账本'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Center(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: syncStatus == SyncStatus.synced
                      ? AppColors.incomeSoft
                      : AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  syncStatus == SyncStatus.synced
                      ? '已同步'
                      : syncStatus == SyncStatus.offline
                          ? '离线'
                          : '本地',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: syncStatus == SyncStatus.synced
                        ? AppColors.income
                        : AppColors.primary,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: IndexedStack(index: _index, children: _pages),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _onFabPressed,
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('记一笔'),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        height: 68,
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.today_outlined),
              selectedIcon: Icon(Icons.today),
              label: '今日'),
          NavigationDestination(
              icon: Icon(Icons.list_alt_outlined),
              selectedIcon: Icon(Icons.list_alt),
              label: '明细'),
          NavigationDestination(
              icon: Icon(Icons.bar_chart_outlined),
              selectedIcon: Icon(Icons.bar_chart),
              label: '统计'),
          NavigationDestination(
              icon: Icon(Icons.person_outline),
              selectedIcon: Icon(Icons.person),
              label: '我的'),
        ],
      ),
    );
  }
}
