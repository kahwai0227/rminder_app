import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:home_widget/home_widget.dart';
import 'package:provider/provider.dart';
import 'db/rminder_database.dart';
import 'models/models.dart' as models;
import 'providers/app_state.dart';
import 'screens/budget_screen.dart';
import 'screens/liability_screen.dart';
import 'screens/notification_capture_screen.dart';
import 'screens/reports_screen.dart';
import 'screens/savings_screen.dart';
import 'screens/transaction_screen.dart';
import 'screens/user_guide.dart';
import 'services/alerts_service.dart';
import 'services/navigation_service.dart';
import 'services/notification_capture_service.dart';
import 'services/notification_service.dart';
import 'services/period_service.dart';
import 'services/transaction_notification_parser.dart';
import 'theme/app_theme.dart';
import 'widgets/detected_transaction_sheet.dart';
import 'widgets/sheets/report_edit_sheets.dart';

@pragma('vm:entry-point')
FutureOr<void> homeWidgetBackgroundCallback(Uri? data) async {
  WidgetsFlutterBinding.ensureInitialized();
  if (data == null) return;
  try {
    if (data.host == 'add-transaction') {
      final params = data.queryParameters;
      final amount = double.tryParse(params['amount'] ?? '');
      final categoryId = int.tryParse(params['categoryId'] ?? '');
      final note = params['note'] ?? 'Quick add';
      if (amount != null && categoryId != null && categoryId > 0) {
        final txn = models.Transaction(
          categoryId: categoryId,
          amount: amount,
          date: DateTime.now(),
          note: note,
        );
        await RMinderDatabase.instance.insertTransaction(txn);
        await HomeWidget.updateWidget(name: 'QuickAddWidgetProvider');
      }
    } else if (data.host == 'widget') {
      final action = data.queryParameters['action'];
      switch (action) {
        case 'cat_toggle':
          {
            final vis =
                await HomeWidget.getWidgetData<int>('cat_list_visible') ?? 0;
            final next = vis == 1 ? 0 : 1;
            await HomeWidget.saveWidgetData<int>('cat_list_visible', next);
            if (next == 1) {
              await HomeWidget.saveWidgetData<int>('cat_list_page', 0);
            }
            await HomeWidget.updateWidget(name: 'QuickAddWidgetProvider');
          }
          break;
        case 'cat_select':
          {
            final idx = int.tryParse(data.queryParameters['index'] ?? '');
            if (idx != null) {
              await HomeWidget.saveWidgetData<int>('cat_index', idx);
            }
            await HomeWidget.saveWidgetData<int>('cat_list_visible', 0);
            await HomeWidget.updateWidget(name: 'QuickAddWidgetProvider');
          }
          break;
        case 'cat_prev':
        case 'cat_next':
          {
            final jsonStr = await HomeWidget.getWidgetData<String>(
              'categories_json',
            );
            final categories = _parseCategories(jsonStr);
            if (categories.isNotEmpty) {
              final current =
                  await HomeWidget.getWidgetData<int>('cat_index') ?? 0;
              final next = action == 'cat_prev'
                  ? (current - 1 + categories.length) % categories.length
                  : (current + 1) % categories.length;
              await HomeWidget.saveWidgetData<int>('cat_index', next);
            }
            await HomeWidget.updateWidget(name: 'QuickAddWidgetProvider');
          }
          break;
        case 'key':
          {
            final v = data.queryParameters['value'] ?? '';
            var digits =
                await HomeWidget.getWidgetData<String>('amount_digits') ?? '';
            if (v == '00') {
              if (digits.length < 9) {
                final remaining = 9 - digits.length;
                final toAdd = remaining >= 2 ? '00' : '0';
                digits = digits + toAdd;
              }
            } else if (v.length == 1 &&
                v.codeUnitAt(0) >= 48 &&
                v.codeUnitAt(0) <= 57) {
              if (digits.length < 9) {
                digits = digits + v;
              }
            }
            final display = _formatFromDigits(digits);
            await HomeWidget.saveWidgetData<String>('amount_digits', digits);
            await HomeWidget.saveWidgetData<String>('amount_str', display);
            await HomeWidget.updateWidget(name: 'QuickAddWidgetProvider');
          }
          break;
        case 'clear':
          await HomeWidget.saveWidgetData<String>('amount_str', '');
          await HomeWidget.saveWidgetData<String>('amount_digits', '');
          await HomeWidget.updateWidget(name: 'QuickAddWidgetProvider');
          break;
        case 'backspace':
          {
            var digits =
                await HomeWidget.getWidgetData<String>('amount_digits') ?? '';
            if (digits.isNotEmpty) {
              digits = digits.substring(0, digits.length - 1);
            }
            final display = _formatFromDigits(digits);
            await HomeWidget.saveWidgetData<String>('amount_digits', digits);
            await HomeWidget.saveWidgetData<String>('amount_str', display);
            await HomeWidget.updateWidget(name: 'QuickAddWidgetProvider');
          }
          break;
        case 'save':
          {
            final jsonStr = await HomeWidget.getWidgetData<String>(
              'categories_json',
            );
            final categories = _parseCategories(jsonStr);
            if (categories.isEmpty) {
              await HomeWidget.updateWidget(name: 'QuickAddWidgetProvider');
              break;
            }
            final catIndex =
                await HomeWidget.getWidgetData<int>('cat_index') ?? 0;
            final cat = categories[catIndex % categories.length];
            final digits =
                await HomeWidget.getWidgetData<String>('amount_digits') ?? '';
            final amount = _amountFromDigits(digits) ?? 0.0;
            if (amount > 0) {
              final txn = models.Transaction(
                categoryId: cat.id,
                amount: amount,
                date: DateTime.now(),
                note: null,
              );
              await RMinderDatabase.instance.insertTransaction(txn);
              await HomeWidget.saveWidgetData<String>('amount_str', '');
              await HomeWidget.saveWidgetData<String>('amount_digits', '');
            }
            await HomeWidget.updateWidget(name: 'QuickAddWidgetProvider');
          }
          break;
      }
    }
  } catch (_) {}
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  Future.microtask(() async {
    try {
      await NotificationService.instance.init();
      final granted = await NotificationService.instance.requestPermissions();
      if (granted) {
        await AlertsService.checkAndNotify();
        await AlertsService.scheduleDailyRecordReminder();
      }
    } catch (_) {}
    try {
      await NotificationCaptureService.instance.init();
    } catch (_) {}
  });
  WidgetsBinding.instance.addPostFrameCallback((_) {
    _registerHomeWidgetCallbackWithRetry();
  });
  runApp(const MyApp());
  Future.microtask(syncWidgetCategories);
  Future.microtask(() async {
    try {
      await RMinderDatabase.instance.getActivePeriodStart();
    } catch (_) {}
  });
}

Future<void> _registerHomeWidgetCallbackWithRetry({int attempts = 3}) async {
  for (int i = 0; i < attempts; i++) {
    try {
      await HomeWidget.registerInteractivityCallback(
        homeWidgetBackgroundCallback,
      );
      return;
    } catch (_) {
      if (i == attempts - 1) return;
      await Future.delayed(const Duration(milliseconds: 300));
    }
  }
}

class _WidgetCategoryDto {
  final int id;
  final String name;
  _WidgetCategoryDto(this.id, this.name);
}

List<_WidgetCategoryDto> _parseCategories(String? jsonStr) {
  if (jsonStr == null || jsonStr.isEmpty) return [];
  try {
    final List list = json.decode(jsonStr) as List;
    return list
        .map((e) => _WidgetCategoryDto(e['id'] as int, e['name'] as String))
        .toList();
  } catch (_) {
    return [];
  }
}

String _formatFromDigits(String digits) {
  if (digits.isEmpty) return '';
  final n = int.tryParse(digits) ?? 0;
  return (n / 100).toStringAsFixed(2);
}

double? _amountFromDigits(String digits) {
  if (digits.isEmpty) return null;
  final n = int.tryParse(digits);
  if (n == null) return null;
  return n / 100.0;
}

Future<void> syncWidgetCategories() async {
  try {
    final db = RMinderDatabase.instance;
    final categories = await db.getCategories();
    final mapped = categories.map((c) => {'id': c.id, 'name': c.name}).toList();
    final jsonStr = json.encode(mapped);
    await HomeWidget.saveWidgetData<String>('categories_json', jsonStr);
    await HomeWidget.saveWidgetData<int>('cat_list_visible', 0);
    final idx = await HomeWidget.getWidgetData<int>('cat_index');
    if (idx == null) {
      await HomeWidget.saveWidgetData<int>('cat_index', 0);
    }
    await HomeWidget.updateWidget(name: 'QuickAddWidgetProvider');
  } catch (_) {}
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [ChangeNotifierProvider(create: (_) => AppState())],
      child: Selector<AppState, ({AppThemePreset preset, ThemeMode mode})>(
        selector: (_, state) => (
          preset: state.themePreset,
          mode: state.themeMode,
        ),
        builder: (context, themeConfig, _) {
          return MaterialApp(
            title: 'RMinder',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light(preset: themeConfig.preset),
            darkTheme: AppTheme.dark(preset: themeConfig.preset),
            themeMode: themeConfig.mode,
            navigatorKey: NavigationService.instance.navigatorKey,
            home: const MainScreen(),
          );
        },
      ),
    );
  }
}

Future<void> setQuickAddCategory({required int categoryId}) async {
  await HomeWidget.saveWidgetData<int>('quick_add_category_id', categoryId);
  await HomeWidget.updateWidget(name: 'QuickAddWidgetProvider');
}

class TabSwitcher extends InheritedWidget {
  final void Function(int index) switchTo;
  const TabSwitcher({required this.switchTo, required super.child, super.key});
  static TabSwitcher? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TabSwitcher>();
  @override
  bool updateShouldNotify(covariant TabSwitcher oldWidget) =>
      switchTo != oldWidget.switchTo;
}

class _LazyIndexedStack extends StatefulWidget {
  final int index;
  final List<Widget Function()> builders;

  const _LazyIndexedStack({required this.index, required this.builders});

  @override
  State<_LazyIndexedStack> createState() => _LazyIndexedStackState();
}

class _LazyIndexedStackState extends State<_LazyIndexedStack> {
  late List<Widget?> _built;

  @override
  void initState() {
    super.initState();
    _built = List<Widget?>.filled(widget.builders.length, null);
    _ensureBuilt(widget.index);
  }

  @override
  void didUpdateWidget(covariant _LazyIndexedStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.builders.length != widget.builders.length) {
      _built = List<Widget?>.filled(widget.builders.length, null);
    }
    _ensureBuilt(widget.index);
  }

  void _ensureBuilt(int index) {
    if (index >= 0 && index < _built.length && _built[index] == null) {
      _built[index] = widget.builders[index]();
    }
  }

  @override
  Widget build(BuildContext context) {
    return IndexedStack(
      index: widget.index,
      children: [
        for (var i = 0; i < _built.length; i++)
          _built[i] ?? const SizedBox.shrink(),
      ],
    );
  }
}

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});
  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> with WidgetsBindingObserver {
  int _selectedIndex = 0;
  bool _recordSheetOpen = false;
  late final List<Widget Function()> _pageBuilders = [
    () => const BudgetPage(),
    () => const TransactionsPage(),
    () => const SavingsScreen(),
    () => const LiabilitiesPage(),
    () => const ReportingPage(),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    NotificationCaptureService.instance.openRequestedTransaction.addListener(
      _maybeHandleOpenDetectedTransaction,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _maybeShowFirstRunGuide();
      _maybeHandleOpenDetectedTransaction();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    NotificationCaptureService.instance.openRequestedTransaction.removeListener(
      _maybeHandleOpenDetectedTransaction,
    );
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      NotificationCaptureService.instance.refreshStatusAndPending();
    }
  }

  Future<void> _maybeHandleOpenDetectedTransaction() async {
    if (!mounted || _recordSheetOpen) return;
    final detected =
        NotificationCaptureService.instance.openRequestedTransaction.value;
    if (detected == null) return;
    NotificationCaptureService.instance.clearOpenRequest();
    _recordSheetOpen = true;
    try {
      if (_selectedIndex != 1) {
        setState(() => _selectedIndex = 1);
      }
      await showRecordDetectedTransactionSheet(context, detected);
    } finally {
      _recordSheetOpen = false;
    }
  }

  Future<void> _maybeShowFirstRunGuide() async {
    try {
      final shown = await RMinderDatabase.instance.getSetting(
        'user_guide_shown',
      );
      if (shown != '1') {
        if (!mounted) return;
        await showUserGuide(context);
        await RMinderDatabase.instance.setSetting('user_guide_shown', '1');
      }
    } catch (_) {}
  }

  Widget _buildTransactionsNavIcon({required bool selected}) {
    final baseIcon = Icon(
      selected ? Icons.receipt_long : Icons.receipt_long_outlined,
    );
    return ValueListenableBuilder<List<DetectedTransaction>>(
      valueListenable: NotificationCaptureService.instance.pendingTransactions,
      builder: (ctx, pending, _) {
        final count = pending.length;
        return Badge.count(
          count: count,
          isLabelVisible: count > 0,
          child: baseIcon,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return TabSwitcher(
      switchTo: (i) =>
          setState(() => _selectedIndex = i.clamp(0, _pageBuilders.length - 1)),
      child: Scaffold(
        body: _LazyIndexedStack(
          index: _selectedIndex,
          builders: _pageBuilders,
        ),
        bottomNavigationBar: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(
                color: theme.colorScheme.outlineVariant.withValues(alpha: 0.7),
              ),
            ),
          ),
          child: NavigationBar(
            selectedIndex: _selectedIndex,
            onDestinationSelected: (i) => setState(() => _selectedIndex = i),
            labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
            destinations: [
              const NavigationDestination(
                icon: Icon(Icons.account_balance_wallet_outlined),
                selectedIcon: Icon(Icons.account_balance_wallet),
                label: 'Budget',
              ),
              NavigationDestination(
                icon: _buildTransactionsNavIcon(selected: false),
                selectedIcon: _buildTransactionsNavIcon(selected: true),
                label: 'Transactions',
              ),
              const NavigationDestination(
                icon: Icon(Icons.savings_outlined),
                selectedIcon: Icon(Icons.savings),
                label: 'Savings',
              ),
              const NavigationDestination(
                icon: Icon(Icons.credit_card_outlined),
                selectedIcon: Icon(Icons.credit_card),
                label: 'Liabilities',
              ),
              const NavigationDestination(
                icon: Icon(Icons.pie_chart_outline_rounded),
                selectedIcon: Icon(Icons.pie_chart_rounded),
                label: 'Report',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Common app bar action that injects a global overflow menu with Settings,
/// Auto-Capture, Close Period, and User Guide.
List<Widget> buildGlobalAppBarActions(BuildContext context) {
  return [
    PopupMenuButton<String>(
      tooltip: 'More',
      itemBuilder: (ctx) => const [
        PopupMenuItem(
          value: 'auto_capture',
          child: ListTile(
            leading: Icon(Icons.notifications_active_outlined),
            title: Text('Auto-capture (TnG / Bank)'),
          ),
        ),
        PopupMenuItem(
          value: 'close',
          child: ListTile(
            leading: Icon(Icons.task_alt),
            title: Text('Close period'),
          ),
        ),
        PopupMenuItem(
          value: 'settings',
          child: ListTile(
            leading: Icon(Icons.palette_outlined),
            title: Text('Appearance & Currency'),
          ),
        ),
        PopupMenuItem(
          value: 'guide',
          child: ListTile(
            leading: Icon(Icons.help_outline),
            title: Text('User guide'),
          ),
        ),
      ],
      onSelected: (value) async {
        if (value == 'auto_capture') {
          await Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => const NotificationCaptureScreen(),
            ),
          );
        } else if (value == 'close') {
          final rootCtx =
              NavigationService.instance.navigatorKey.currentContext ?? context;
          await PeriodService.closeActivePeriod(rootCtx);
        } else if (value == 'settings') {
          await showSettingsSheet(context);
        } else if (value == 'guide') {
          await showUserGuide(context);
        }
      },
    ),
  ];
}
