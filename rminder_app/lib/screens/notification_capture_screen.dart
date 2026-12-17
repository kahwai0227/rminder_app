import 'package:flutter/material.dart';
import '../services/notification_capture_service.dart';
import '../services/transaction_notification_parser.dart';
import '../theme/app_theme.dart';
import '../widgets/compact_cards.dart';
import '../widgets/detected_transaction_sheet.dart';

class NotificationCaptureScreen extends StatefulWidget {
  const NotificationCaptureScreen({super.key});

  @override
  State<NotificationCaptureScreen> createState() =>
      _NotificationCaptureScreenState();
}

class _NotificationCaptureScreenState extends State<NotificationCaptureScreen>
    with WidgetsBindingObserver {
  final _service = NotificationCaptureService.instance;
  final _testTitleCtrl = TextEditingController();
  final _testTextCtrl = TextEditingController();
  String _selectedTestPkg = 'my.com.tngdigital.ewallet';

  static const _sampleNotifications = <({
    String label,
    String pkg,
    String title,
    String text,
  })>[
    (
      label: 'TnG QR',
      pkg: 'my.com.tngdigital.ewallet',
      title: 'Payment Successful',
      text: 'You have paid RM 12.90 to ZUS COFFEE via DuitNow QR.',
    ),
    (
      label: 'Maybank MAE',
      pkg: 'com.maybank2u.life',
      title: 'MAE Spend Alert',
      text:
          'RM45.50 was spent at JAYA GROCER using your Maybank Visa ending 1234.',
    ),
    (
      label: 'CIMB OCTO',
      pkg: 'my.com.cimb.octo',
      title: 'CIMB Card Transaction',
      text: 'CIMB: RM 68.00 charged on your card ending 5678 at PETRONAS.',
    ),
    (
      label: 'GXBank',
      pkg: 'my.com.gxbank.app',
      title: 'Payment made',
      text: 'You spent RM19.80 at VILLAGE GROCER.',
    ),
    (
      label: 'Bank SMS',
      pkg: 'com.google.android.apps.messaging',
      title: 'Maybank',
      text: 'RM0.00 M2U: Payment of RM32.00 to UNIFI via JomPAY successful.',
    ),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _service.refreshStatusAndPending();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _testTitleCtrl.dispose();
    _testTextCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _service.refreshStatusAndPending();
    }
  }

  Future<void> _runTestParse({
    required String pkg,
    required String title,
    required String text,
  }) async {
    final parsed = _service.simulateNotification(
      packageName: pkg,
      title: title,
      text: text,
    );
    if (!mounted) return;
    if (parsed == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Not recognized as an outgoing RM/MYR payment (OTPs, promos, and incoming transfers are ignored).',
          ),
        ),
      );
      return;
    }
    await showRecordDetectedTransactionSheet(context, parsed);
  }

  String _formatTime(DateTime dt) {
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '${dt.day}/${dt.month} $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fin = context.financeColors;

    return Scaffold(
      appBar: AppBar(title: const Text('Auto-Capture (TnG & Bank)')),
      body: ListView(
        padding: kCompactPagePadding,
        children: [
          // Status Hero Card
          ValueListenableBuilder<bool>(
            valueListenable: _service.isAccessGranted,
            builder: (context, granted, _) {
              final isAndroid = _service.isSupportedPlatform;
              final statusColor = !isAndroid
                  ? theme.colorScheme.onSurfaceVariant
                  : granted
                  ? fin.positive
                  : fin.warning;
              final statusBg = !isAndroid
                  ? theme.colorScheme.surfaceContainerHigh
                  : granted
                  ? fin.positiveContainer
                  : fin.warningContainer;

              return CompactSectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CategoryIconBadge(
                          icon: granted
                              ? Icons.notifications_active_rounded
                              : Icons.notifications_paused_rounded,
                          color: statusColor,
                          backgroundColor: statusBg,
                          size: 44,
                          iconSize: 22,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Notification Listener',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              StatusPill(
                                label: !isAndroid
                                    ? 'Android only'
                                    : granted
                                    ? 'Connected'
                                    : 'Permission required',
                                color: statusColor,
                                backgroundColor: statusBg,
                                icon: granted
                                    ? Icons.check_circle_outline
                                    : Icons.info_outline_rounded,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'When Touch \'n Go eWallet or your bank posts a payment notification, RMinder extracts the amount & merchant locally on your device and prompts you to pick a category in one tap.',
                      style: compactMutedStyle(context),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            icon: const Icon(Icons.settings_outlined, size: 18),
                            label: Text(
                              granted
                                  ? 'Manage Notification Access'
                                  : 'Enable Notification Access',
                            ),
                            onPressed: isAndroid
                                ? () => _service.openNotificationAccessSettings()
                                : null,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),

          // Toggles Card
          CompactSectionCard(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: Column(
              children: [
                ValueListenableBuilder<bool>(
                  valueListenable: _service.isEnabled,
                  builder: (context, enabled, _) => SwitchListTile(
                    title: const Text(
                      'Auto-detect payment notifications',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: const Text(
                      'Queue detected TnG & bank payments and post a quick-record prompt',
                    ),
                    value: enabled,
                    onChanged: (v) => _service.setEnabled(v),
                  ),
                ),
                const Divider(indent: 14, endIndent: 14),
                ValueListenableBuilder<bool>(
                  valueListenable: _service.includeSms,
                  builder: (context, incSms, _) => SwitchListTile(
                    title: const Text(
                      'Include bank SMS alerts',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: const Text(
                      'Recognize RM/MYR debit SMS from Maybank, CIMB, Public Bank, etc.',
                    ),
                    value: incSms,
                    onChanged: (v) => _service.setIncludeSms(v),
                  ),
                ),
              ],
            ),
          ),

          // Pending Queue Section
          ValueListenableBuilder<List<DetectedTransaction>>(
            valueListenable: _service.pendingTransactions,
            builder: (context, pending, _) {
              return CompactSectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CompactSectionHeader(
                      title: 'Pending Detected',
                      subtitle: pending.isEmpty
                          ? 'No unrecorded notifications waiting'
                          : '${pending.length} transaction${pending.length == 1 ? '' : 's'} ready to record',
                      trailing: pending.isEmpty
                          ? null
                          : TextButton(
                              onPressed: () => _service.clearAllPending(),
                              child: const Text('Clear all'),
                            ),
                    ),
                    if (pending.isEmpty)
                      const CompactEmptyState(
                        icon: Icons.inbox_outlined,
                        title: 'All caught up',
                        message:
                            'New TnG or bank payment notifications will appear here until you record or ignore them.',
                      )
                    else
                      ...pending.map(
                        (item) => CompactSubItemTile(
                          onTap: () =>
                              showRecordDetectedTransactionSheet(context, item),
                          child: Row(
                            children: [
                              CategoryIconBadge(
                                icon: Icons.receipt_long_outlined,
                                color: theme.colorScheme.primary,
                                size: 38,
                                iconSize: 19,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item.merchant.isNotEmpty
                                          ? item.merchant
                                          : item.sourceName,
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${item.sourceName} • ${_formatTime(item.timestamp)}',
                                      style: compactMutedStyle(context),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '₹${item.amount.toStringAsFixed(2)}',
                                style: tabularAmountStyle(
                                  theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: 'Ignore',
                                icon: Icon(
                                  Icons.close_rounded,
                                  size: 18,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                                onPressed: () =>
                                    _service.dismissPending(item.id),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),

          // Live Recognition Simulator
          CompactSectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const CompactSectionHeader(
                  title: 'Test Recognition',
                  subtitle:
                      'Try a sample or paste a notification to test the record flow',
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _sampleNotifications.map((sample) {
                    return ActionChip(
                      avatar: Icon(
                        Icons.play_arrow_rounded,
                        size: 16,
                        color: theme.colorScheme.primary,
                      ),
                      label: Text(sample.label),
                      onPressed: () {
                        setState(() {
                          _selectedTestPkg = sample.pkg;
                          _testTitleCtrl.text = sample.title;
                          _testTextCtrl.text = sample.text;
                        });
                        _runTestParse(
                          pkg: sample.pkg,
                          title: sample.title,
                          text: sample.text,
                        );
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _testTitleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Notification title',
                    hintText: 'e.g. Payment Successful',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _testTextCtrl,
                  minLines: 2,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Notification message',
                    hintText: 'e.g. You have paid RM 15.50 to STARBUCKS.',
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonalIcon(
                    icon: const Icon(Icons.bolt_rounded, size: 18),
                    label: const Text('Parse & Trigger Record'),
                    onPressed: () => _runTestParse(
                      pkg: _selectedTestPkg,
                      title: _testTitleCtrl.text,
                      text: _testTextCtrl.text,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Supported Apps List
          CompactSectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const CompactSectionHeader(
                  title: 'Supported Apps',
                  subtitle:
                      'Automatically recognized Malaysian eWallets & banks',
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: TransactionNotificationParser.supportedApps
                      .map((app) => app.displayName)
                      .toSet()
                      .map(
                        (name) => Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainer,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: theme.colorScheme.outlineVariant
                                  .withValues(alpha: 0.65),
                            ),
                          ),
                          child: Text(name, style: theme.textTheme.labelSmall),
                        ),
                      )
                      .toList(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
