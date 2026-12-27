import 'package:flutter/material.dart';
import '../db/rminder_database.dart';
import '../utils/formatters.dart';
import 'notification_capture_service.dart';
import 'notification_service.dart';

class AlertsService {
  AlertsService._();

  static const _nearThreshold = 0.9; // 90%
  static const _settingsEnabledKey = 'notifications_enabled';
  static const _lastAlertsRunKey = 'notif_last_run_day';
  static const _currencySettingKey = 'currency_code';
  static const _digestNotificationId = 3001;
  static const _dailyReminderNotificationId = 3000;

  static Future<void> setEnabled(bool enabled) async {
    await RMinderDatabase.instance.setSetting(
      _settingsEnabledKey,
      enabled ? '1' : '0',
    );
    if (!enabled) {
      await NotificationService.instance.cancel(_digestNotificationId);
      await NotificationService.instance.cancel(_dailyReminderNotificationId);
    } else {
      await scheduleDailyRecordReminder();
    }
  }

  /// Checks the active period and sends at most ONE calm digest notification per day.
  static Future<void> checkAndNotify() async {
    final enabled = await _isEnabled();
    if (!enabled) return;

    final db = RMinderDatabase.instance;
    final today = _today();
    final todayStr = _isoDate(today);
    final lastRun = await db.getSetting(_lastAlertsRunKey);
    if (lastRun == todayStr) return;

    final currencyCode =
        await db.getSetting(_currencySettingKey) ??
        AppFormatters.defaultCurrencyCode;

    final start = await db.getActivePeriodStart() ?? today;
    final endExclusive = today.add(const Duration(days: 1));

    final categories = await db.getCategories();
    final transactions = await db.getTransactions();
    final allLiabilities = await db.getAllLiabilities();
    final activeLiabilities = allLiabilities
        .where((l) => !l.isArchived)
        .toList();
    final funds = await db.getSinkingFunds();

    final debtCatIds = allLiabilities.map((l) => l.budgetCategoryId).toSet();
    final fundCatIds = funds
        .where((f) => f.budgetCategoryId != null)
        .map((f) => f.budgetCategoryId!)
        .toSet();

    final Map<int, double> periodSpent = {};
    bool loggedToday = false;
    for (final t in transactions) {
      if (AppFormatters.sameDay(t.date, today)) {
        loggedToday = true;
      }
      if (!t.date.isBefore(start) &&
          t.date.isBefore(endExclusive) &&
          t.amount > 0) {
        periodSpent.update(
          t.categoryId,
          (v) => v + t.amount,
          ifAbsent: () => t.amount,
        );
      }
    }

    final overspent = <({String name, double overage})>[];
    final nearLimit = <({String name, double left})>[];

    for (final c in categories) {
      if (c.id == null || !c.inBudget || c.budgetLimit <= 0) continue;
      if (debtCatIds.contains(c.id!) || fundCatIds.contains(c.id!)) continue;
      final spent = periodSpent[c.id!] ?? 0.0;
      if (spent > c.budgetLimit + 0.01) {
        overspent.add((name: c.name, overage: spent - c.budgetLimit));
      } else if (spent >= (_nearThreshold * c.budgetLimit)) {
        nearLimit.add((
          name: c.name,
          left: (c.budgetLimit - spent).clamp(0.0, double.infinity),
        ));
      }
    }

    final pendingCapturedCount =
        NotificationCaptureService.instance.pendingTransactions.value.length;

    double debtMinRemaining = 0.0;
    for (final liab in activeLiabilities) {
      final paid = periodSpent[liab.budgetCategoryId] ?? 0.0;
      final remaining = liab.planned - paid;
      if (remaining > 0.01) debtMinRemaining += remaining;
    }

    // Build at most ONE calm digest notification.
    String? title;
    String? body;

    if (overspent.length == 1 &&
        nearLimit.isEmpty &&
        pendingCapturedCount == 0) {
      final item = overspent.first;
      final overStr = AppFormatters.formatAmount(
        item.overage,
        currencyCode: currencyCode,
      );
      title = '${item.name} over plan';
      body =
          '${item.name} is $overStr over plan — tap to review or adjust your limit.';
    } else if (nearLimit.length == 1 &&
        overspent.isEmpty &&
        pendingCapturedCount == 0) {
      final item = nearLimit.first;
      final leftStr = AppFormatters.formatAmount(
        item.left,
        currencyCode: currencyCode,
      );
      title = '${item.name} heads-up';
      body = '$leftStr left for this period.';
    } else {
      final parts = <String>[];
      if (overspent.length == 1) {
        final item = overspent.first;
        parts.add(
          '${item.name} is ${AppFormatters.formatAmount(item.overage, currencyCode: currencyCode)} over plan',
        );
      } else if (overspent.length > 1) {
        parts.add('${overspent.length} categories over plan');
      }

      if (nearLimit.length == 1) {
        final item = nearLimit.first;
        parts.add(
          '${item.name}: ${AppFormatters.formatAmount(item.left, currencyCode: currencyCode)} left',
        );
      } else if (nearLimit.length > 1) {
        parts.add('${nearLimit.length} categories near limit');
      }

      if (pendingCapturedCount > 0) {
        parts.add(
          '$pendingCapturedCount payment${pendingCapturedCount == 1 ? '' : 's'} detected — tap to file in seconds',
        );
      }

      if (parts.isEmpty && !loggedToday && debtMinRemaining > 0.01) {
        final debtStr = AppFormatters.formatAmount(
          debtMinRemaining,
          currencyCode: currencyCode,
        );
        parts.add('$debtStr in debt minimums remaining this period');
      }

      if (parts.isNotEmpty) {
        title = 'RMinder daily summary';
        body = parts.join(' · ');
      }
    }

    if (title != null && body != null) {
      await NotificationService.instance.show(
        id: _digestNotificationId,
        title: title,
        body: body,
      );
    }

    await db.setSetting(_lastAlertsRunKey, todayStr);
    await scheduleDailyRecordReminder();
  }

  /// Schedules the 8pm daily check-in reminder, cancelling/skipping if disabled
  /// or if the user already logged a transaction today.
  static Future<void> scheduleDailyRecordReminder() async {
    final enabled = await _isEnabled();
    if (!enabled) {
      await NotificationService.instance.cancel(_dailyReminderNotificationId);
      return;
    }

    final db = RMinderDatabase.instance;
    final today = _today();
    final transactions = await db.getTransactions();
    final alreadyLoggedToday = transactions.any(
      (t) => AppFormatters.sameDay(t.date, today),
    );
    if (alreadyLoggedToday) {
      await NotificationService.instance.cancel(_dailyReminderNotificationId);
      return;
    }

    final pendingCount =
        NotificationCaptureService.instance.pendingTransactions.value.length;

    if (pendingCount > 0) {
      await NotificationService.instance.scheduleDailyReminder(
        id: _dailyReminderNotificationId,
        time: const TimeOfDay(hour: 20, minute: 0),
        title: 'Payments ready to log',
        body:
            '$pendingCount payment${pendingCount == 1 ? '' : 's'} detected today — tap to file them in seconds.',
      );
      return;
    }

    await NotificationService.instance.scheduleDailyReminder(
      id: _dailyReminderNotificationId,
      time: const TimeOfDay(hour: 20, minute: 0),
      title: '10-second check-in',
      body: 'Any spending to log from today?',
    );
  }

  static Future<bool> _isEnabled() async {
    final v = await RMinderDatabase.instance.getSetting(_settingsEnabledKey);
    if (v == null) return true; // default ON
    return v == '1' || v.toLowerCase() == 'true';
  }

  static DateTime _today() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  static String _isoDate(DateTime d) =>
      DateTime(d.year, d.month, d.day).toIso8601String();
}
