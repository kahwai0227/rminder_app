import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../db/rminder_database.dart';
import 'transaction_notification_parser.dart';

/// Coordinates Android NotificationListenerService events, pending detected
/// transactions, permission state, and local merchant-to-category suggestions.
class NotificationCaptureService {
  NotificationCaptureService._();
  static final NotificationCaptureService instance =
      NotificationCaptureService._();

  static const MethodChannel _channel = MethodChannel(
    'com.example.rminder_app/notification_capture',
  );

  final ValueNotifier<List<DetectedTransaction>> pendingTransactions =
      ValueNotifier<List<DetectedTransaction>>(const []);
  final ValueNotifier<bool> isAccessGranted = ValueNotifier<bool>(false);
  final ValueNotifier<bool> isEnabled = ValueNotifier<bool>(true);
  final ValueNotifier<bool> includeSms = ValueNotifier<bool>(true);

  /// Emits a detected transaction when the user taps a capture notification
  /// (cold or warm launch) or tests a sample notification.
  final ValueNotifier<DetectedTransaction?> openRequestedTransaction =
      ValueNotifier<DetectedTransaction?>(null);

  bool _initialized = false;

  bool get isSupportedPlatform =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    if (!isSupportedPlatform) return;

    _channel.setMethodCallHandler(_handleNativeCall);
    await refreshStatusAndPending();
    await _checkInitialLaunchIntent();
  }

  Future<dynamic> _handleNativeCall(MethodCall call) async {
    switch (call.method) {
      case 'onTransactionDetected':
        final raw = call.arguments;
        if (raw is Map) {
          final item = DetectedTransaction.fromMap(
            Map<String, dynamic>.from(raw),
          );
          _upsertLocalPending(item);
        }
        break;
      case 'onOpenDetectedTransaction':
        final id = call.arguments?.toString() ?? '';
        if (id.isNotEmpty) {
          await refreshPendingTransactions();
          final match = _findPendingById(id);
          if (match != null) {
            openRequestedTransaction.value = match;
          }
        }
        break;
    }
    return null;
  }

  Future<void> _checkInitialLaunchIntent() async {
    try {
      final id = await _channel.invokeMethod<String>('consumeInitialDetectedId');
      if (id != null && id.isNotEmpty) {
        final match = _findPendingById(id);
        if (match != null) {
          openRequestedTransaction.value = match;
        }
      }
    } catch (_) {}
  }

  DetectedTransaction? _findPendingById(String id) {
    for (final item in pendingTransactions.value) {
      if (item.id == id) return item;
    }
    return null;
  }

  void _upsertLocalPending(DetectedTransaction item) {
    final existing = pendingTransactions.value;
    if (existing.any((e) => e.id == item.id)) return;
    pendingTransactions.value = [item, ...existing];
  }

  Future<void> refreshStatusAndPending() async {
    if (!isSupportedPlatform) return;
    await Future.wait([
      refreshAccessStatus(),
      refreshSettings(),
      refreshPendingTransactions(),
    ]);
  }

  Future<bool> refreshAccessStatus() async {
    if (!isSupportedPlatform) {
      isAccessGranted.value = false;
      return false;
    }
    try {
      final granted =
          await _channel.invokeMethod<bool>('isNotificationAccessGranted') ??
              false;
      isAccessGranted.value = granted;
      return granted;
    } catch (_) {
      return isAccessGranted.value;
    }
  }

  Future<void> openNotificationAccessSettings() async {
    if (!isSupportedPlatform) return;
    try {
      await _channel.invokeMethod<bool>('openNotificationAccessSettings');
    } catch (_) {}
  }

  Future<void> refreshSettings() async {
    if (!isSupportedPlatform) return;
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'getSettings',
      );
      if (raw != null) {
        isEnabled.value = (raw['enabled'] as bool?) ?? true;
        includeSms.value = (raw['includeSms'] as bool?) ?? true;
      }
    } catch (_) {}
  }

  Future<void> setEnabled(bool enabled) async {
    isEnabled.value = enabled;
    if (!isSupportedPlatform) return;
    try {
      await _channel.invokeMethod<bool>('setSettings', {'enabled': enabled});
    } catch (_) {}
  }

  Future<void> setIncludeSms(bool value) async {
    includeSms.value = value;
    if (!isSupportedPlatform) return;
    try {
      await _channel.invokeMethod<bool>('setSettings', {'includeSms': value});
    } catch (_) {}
  }

  Future<void> refreshPendingTransactions() async {
    if (!isSupportedPlatform) return;
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>(
        'getPendingTransactions',
      );
      if (raw == null) return;
      final parsed = raw
          .whereType<Map>()
          .map((m) => DetectedTransaction.fromMap(Map<String, dynamic>.from(m)))
          .where((t) => t.id.isNotEmpty && t.amount > 0)
          .toList();
      pendingTransactions.value = parsed;
    } catch (_) {}
  }

  Future<void> dismissPending(String id) async {
    pendingTransactions.value = pendingTransactions.value
        .where((item) => item.id != id)
        .toList();
    if (openRequestedTransaction.value?.id == id) {
      openRequestedTransaction.value = null;
    }
    if (!isSupportedPlatform) return;
    try {
      await _channel.invokeMethod<bool>('dismissPendingTransaction', {
        'id': id,
      });
    } catch (_) {}
  }

  Future<void> clearAllPending() async {
    pendingTransactions.value = const [];
    openRequestedTransaction.value = null;
    if (!isSupportedPlatform) return;
    try {
      await _channel.invokeMethod<bool>('clearPendingTransactions');
    } catch (_) {}
  }

  void clearOpenRequest() {
    openRequestedTransaction.value = null;
  }

  /// Simulates receiving a TnG / bank notification for in-app testing.
  /// Returns the parsed [DetectedTransaction] if recognized, else `null`.
  DetectedTransaction? simulateNotification({
    required String packageName,
    required String title,
    required String text,
  }) {
    final parsed = TransactionNotificationParser.parse(
      packageName: packageName,
      title: title,
      text: text,
      allowUnknownPackage: true,
      includeSms: true,
    );
    if (parsed == null) return null;
    // Give simulated notifications a unique ID so repeated tests work cleanly
    final simulated = DetectedTransaction(
      id: 'sim_${DateTime.now().microsecondsSinceEpoch}',
      packageName: parsed.packageName,
      sourceName: parsed.sourceName,
      amount: parsed.amount,
      merchant: parsed.merchant,
      timestamp: parsed.timestamp,
      rawTitle: parsed.rawTitle,
      rawText: parsed.rawText,
    );
    _upsertLocalPending(simulated);
    return simulated;
  }

  /// Looks up the previously saved category ID for a merchant (if any).
  Future<int?> getSuggestedCategoryId(DetectedTransaction item) async {
    final key = item.merchantKey;
    if (key.isEmpty) return null;
    try {
      final raw = await RMinderDatabase.instance.getSetting('merchant_cat:$key');
      return int.tryParse(raw ?? '');
    } catch (_) {
      return null;
    }
  }

  /// Remembers the category chosen for a merchant so future notifications pre-select it.
  Future<void> rememberMerchantCategory(
    DetectedTransaction item,
    int categoryId,
  ) async {
    final key = item.merchantKey;
    if (key.isEmpty) return;
    try {
      await RMinderDatabase.instance.setSetting(
        'merchant_cat:$key',
        categoryId.toString(),
      );
    } catch (_) {}
  }
}
