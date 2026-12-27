import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/app_state.dart';
import '../services/notification_capture_service.dart';
import '../services/transaction_notification_parser.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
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
  bool _testExpanded = true;
  bool _customInputExpanded = false;
  bool _supportedAppsExpanded = false;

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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fin = context.financeColors;
    final currencyCode = context.select<AppState, String>(
      (s) => s.currencyCode,
    );
    final supportedAppNames = TransactionNotificationParser.supportedApps
        .map((app) => app.displayName)
        .toSet()
        .toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Auto-Capture (TnG & Bank)')),
      body: ListView(
        padding: kCompactPagePadding,
        children: [
          // Compact 56dp Status Header Card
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

              return GroupedSurface(
                margin: const EdgeInsets.only(bottom: kCompactSectionGap),
                showDividers: false,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 56),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                      child: Row(
                        children: [
                          CategoryIconBadge(
                            icon: granted
                                ? Icons.notifications_active_rounded
                                : Icons.notifications_paused_rounded,
                            color: statusColor,
                            backgroundColor: statusBg,
                            size: 36,
                            iconSize: 18,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Notification Listener',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 3),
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
                          const SizedBox(width: 8),
                          FilledButton.tonal(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 36),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                            ),
                            onPressed: isAndroid
                                ? () => _service.openNotificationAccessSettings()
                                : null,
                            child: Text(granted ? 'Manage' : 'Enable'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                    child: Text(
                      'Reads TnG eWallet & bank alerts locally on your device to pre-fill amount and merchant in one tap.',
                      style: compactMutedStyle(context),
                    ),
                  ),
                ],
              );
            },
          ),

          // Detection Toggles
          GroupedSurface(
            margin: const EdgeInsets.only(bottom: kCompactSectionGap),
            dividerIndent: 12,
            children: [
              ValueListenableBuilder<bool>(
                valueListenable: _service.isEnabled,
                builder: (context, enabled, _) => SwitchListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 2,
                  ),
                  title: const Text(
                    'Auto-detect payment notifications',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Queue detected TnG & bank payments for 1-tap logging',
                  ),
                  value: enabled,
                  onChanged: (v) => _service.setEnabled(v),
                ),
              ),
              ValueListenableBuilder<bool>(
                valueListenable: _service.includeSms,
                builder: (context, incSms, _) => SwitchListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 2,
                  ),
                  title: const Text(
                    'Include bank SMS alerts',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Recognize RM/MYR debit SMS from Malaysian banks',
                  ),
                  value: incSms,
                  onChanged: (v) => _service.setIncludeSms(v),
                ),
              ),
            ],
          ),

          // Pending Queue Section
          ValueListenableBuilder<List<DetectedTransaction>>(
            valueListenable: _service.pendingTransactions,
            builder: (context, pending, _) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  CompactSectionHeader(
                    title: 'Pending Detected',
                    subtitle: pending.isEmpty
                        ? 'No unrecorded notifications waiting'
                        : '${pending.length} payment${pending.length == 1 ? '' : 's'} ready to log',
                    trailing: pending.isEmpty
                        ? null
                        : TextButton(
                            onPressed: () => _service.clearAllPending(),
                            child: const Text('Clear all'),
                          ),
                  ),
                  if (pending.isEmpty)
                    const GroupedSurface(
                      margin: EdgeInsets.only(bottom: kCompactSectionGap),
                      showDividers: false,
                      children: [
                        CompactEmptyState(
                          icon: Icons.inbox_outlined,
                          title: 'All caught up',
                          message:
                              'New TnG or bank payment alerts will appear here until logged or ignored.',
                        ),
                      ],
                    )
                  else
                    GroupedSurface(
                      margin: const EdgeInsets.only(bottom: kCompactSectionGap),
                      children: pending.map((item) {
                        return CompactListRow(
                          icon: Icons.receipt_long_outlined,
                          iconColor: theme.colorScheme.primary,
                          title: item.merchant.isNotEmpty
                              ? item.merchant
                              : item.sourceName,
                          subtitle:
                              '${item.sourceName} • ${AppFormatters.formatTimeShort(item.timestamp)}',
                          trailingPrimary: AppFormatters.formatAmount(
                            item.amount,
                            currencyCode: currencyCode,
                          ),
                          trailingWidget: IconButton(
                            tooltip: 'Ignore',
                            constraints: const BoxConstraints(
                              minWidth: 44,
                              minHeight: 44,
                            ),
                            padding: EdgeInsets.zero,
                            icon: Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            onPressed: () => _service.dismissPending(item.id),
                          ),
                          onTap: () =>
                              showRecordDetectedTransactionSheet(context, item),
                        );
                      }).toList(),
                    ),
                ],
              );
            },
          ),

          // Collapsible Test Recognition Section (samples visible by default)
          GroupedSurface(
            margin: const EdgeInsets.only(bottom: kCompactSectionGap),
            showDividers: false,
            children: [
              InkWell(
                onTap: () => setState(() => _testExpanded = !_testExpanded),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.bolt_rounded,
                        size: 18,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Test Recognition',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      AnimatedRotation(
                        turns: _testExpanded ? 0.5 : 0.0,
                        duration: const Duration(milliseconds: 180),
                        child: Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 20,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_testExpanded)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Tap a sample notification to test the 1-tap record flow:',
                        style: compactMutedStyle(context),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: _sampleNotifications.map((sample) {
                          return ActionChip(
                            visualDensity: VisualDensity.compact,
                            avatar: Icon(
                              Icons.play_arrow_rounded,
                              size: 15,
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
                      const SizedBox(height: 6),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                          ),
                          onPressed: () => setState(
                            () => _customInputExpanded = !_customInputExpanded,
                          ),
                          icon: Icon(
                            _customInputExpanded
                                ? Icons.expand_less_rounded
                                : Icons.edit_note_rounded,
                            size: 16,
                          ),
                          label: Text(
                            _customInputExpanded
                                ? 'Hide custom test message'
                                : 'Test custom message',
                          ),
                        ),
                      ),
                      if (_customInputExpanded) ...[
                        const SizedBox(height: 6),
                        TextField(
                          controller: _testTitleCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Notification title',
                            hintText: 'e.g. Payment Successful',
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _testTextCtrl,
                          minLines: 2,
                          maxLines: 3,
                          decoration: const InputDecoration(
                            labelText: 'Notification message',
                            hintText:
                                'e.g. You have paid RM 15.50 to STARBUCKS.',
                          ),
                        ),
                        const SizedBox(height: 8),
                        FilledButton.tonalIcon(
                          icon: const Icon(Icons.bolt_rounded, size: 18),
                          label: const Text('Parse & Trigger Record'),
                          onPressed: () => _runTestParse(
                            pkg: _selectedTestPkg,
                            title: _testTitleCtrl.text,
                            text: _testTextCtrl.text,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),

          // Collapsible Supported Apps Section
          GroupedSurface(
            margin: const EdgeInsets.only(bottom: kCompactSectionGap),
            showDividers: false,
            children: [
              InkWell(
                onTap: () => setState(
                  () => _supportedAppsExpanded = !_supportedAppsExpanded,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.apps_rounded,
                        size: 18,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Supported Apps (${supportedAppNames.length})',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      AnimatedRotation(
                        turns: _supportedAppsExpanded ? 0.5 : 0.0,
                        duration: const Duration(milliseconds: 180),
                        child: Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 20,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_supportedAppsExpanded)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: supportedAppNames
                        .map(
                          (name) => Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainer,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: theme.colorScheme.outlineVariant
                                    .withValues(alpha: 0.65),
                              ),
                            ),
                            child: Text(
                              name,
                              style: theme.textTheme.labelSmall,
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
