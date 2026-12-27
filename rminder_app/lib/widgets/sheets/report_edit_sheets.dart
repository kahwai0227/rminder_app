import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../db/rminder_database.dart';
import '../../models/models.dart' as models;
import '../../providers/app_state.dart';
import '../../screens/notification_capture_screen.dart';
import '../../screens/user_guide.dart' show showUserGuide;
import '../../services/alerts_service.dart';
import '../../services/notification_capture_service.dart';
import '../../services/notification_service.dart';
import '../../services/transaction_notification_parser.dart';
import '../../theme/app_theme.dart';
import '../../utils/currency_input_formatter.dart';
import '../../utils/formatters.dart';
import '../../utils/logger.dart';
import '../charts.dart';
import '../compact_cards.dart';

// ============================================================================
// Shared Action Helpers (Notifications & Local Backup / Restore)
// ============================================================================

Future<void> enableNotificationsFlow(BuildContext context) async {
  try {
    await NotificationService.instance.init();
    final granted = await NotificationService.instance.requestPermissions();
    if (!context.mounted) return;
    if (!granted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Permission denied. Open system settings to enable notifications.',
          ),
          action: SnackBarAction(
            label: 'Open',
            onPressed: () => NotificationService.instance.openSystemSettings(),
          ),
        ),
      );
      return;
    }
    await AlertsService.setEnabled(true);
    await AlertsService.checkAndNotify();
    await AlertsService.scheduleDailyRecordReminder();
    if (!context.mounted) return;
    showUndoSnackBar(
      context,
      message:
          'Notifications enabled. You will receive calm daily budget summaries.',
    );
  } catch (e, st) {
    logError(e, st);
    if (!context.mounted) return;
    showUndoSnackBar(context, message: 'Could not enable notifications.');
  }
}

Future<void> createLocalBackupFlow(BuildContext context) async {
  try {
    final path = await RMinderDatabase.instance.createLocalBackup();
    if (!context.mounted) return;
    showUndoSnackBar(context, message: 'Backup saved to: $path');
  } catch (e, st) {
    logError(e, st);
    if (!context.mounted) return;
    showUndoSnackBar(context, message: 'Failed to create local backup.');
  }
}

Future<void> restoreLatestBackupFlow(BuildContext context) async {
  try {
    final latest = await RMinderDatabase.instance.getLatestBackupPath();
    if (latest == null) {
      if (!context.mounted) return;
      showUndoSnackBar(context, message: 'No local backup found.');
      return;
    }
    if (!context.mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Restore latest backup?'),
        content: Text(
          'This will replace your current local data with:\n$latest',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    await RMinderDatabase.instance.restoreFromLocalBackup(latest);
    if (!context.mounted) return;
    await context.read<AppState>().refresh();
    if (!context.mounted) return;
    showUndoSnackBar(context, message: 'Local backup restored.');
  } catch (e, st) {
    logError(e, st);
    if (!context.mounted) return;
    showUndoSnackBar(context, message: 'Failed to restore local backup.');
  }
}

// ============================================================================
// 1. Settings Sheet (Theme Preset, Appearance Mode, Currency & Quick Links)
// ============================================================================

enum _SettingsQuickAction {
  autoCapture,
  enableNotifications,
  createBackup,
  restoreBackup,
  userGuide,
}

Future<void> showSettingsSheet(BuildContext context) async {
  final action = await showModalBottomSheet<_SettingsQuickAction>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => const _SettingsSheet(),
  );
  if (action == null || !context.mounted) return;
  switch (action) {
    case _SettingsQuickAction.autoCapture:
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const NotificationCaptureScreen()),
      );
      break;
    case _SettingsQuickAction.enableNotifications:
      await enableNotificationsFlow(context);
      break;
    case _SettingsQuickAction.createBackup:
      await createLocalBackupFlow(context);
      break;
    case _SettingsQuickAction.restoreBackup:
      await restoreLatestBackupFlow(context);
      break;
    case _SettingsQuickAction.userGuide:
      await showUserGuide(context);
      break;
  }
}

class _SettingsSheet extends StatefulWidget {
  const _SettingsSheet();

  @override
  State<_SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<_SettingsSheet> {
  String _presetDisplayName(AppThemePreset preset) {
    switch (preset) {
      case AppThemePreset.calmSlateMint:
        return 'Calm Slate & Mint';
      case AppThemePreset.daylightFintech:
        return 'Daylight Fintech';
      case AppThemePreset.tactileEnvelope:
        return 'Tactile Envelope';
    }
  }

  String _presetSubtitle(AppThemePreset preset) {
    switch (preset) {
      case AppThemePreset.calmSlateMint:
        return 'Calm slate surfaces';
      case AppThemePreset.daylightFintech:
        return 'Crisp high contrast';
      case AppThemePreset.tactileEnvelope:
        return 'Warm coral & teal';
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final state = context.watch<AppState>();

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Appearance & Settings', style: theme.textTheme.titleLarge),
          const SizedBox(height: 12),

          // Theme Preset
          Text('THEME PRESET', style: compactSectionTitleStyle(context)),
          const SizedBox(height: 6),
          Row(
            children: [
              for (var i = 0; i < AppThemePreset.values.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: _buildPresetTile(
                    context: context,
                    preset: AppThemePreset.values[i],
                    selected: state.themePreset == AppThemePreset.values[i],
                    brightness: theme.brightness,
                    onTap: () => state.setThemePreset(AppThemePreset.values[i]),
                  ),
                ),
              ],
            ],
          ),

          const SizedBox(height: 14),

          // Appearance Mode
          Text('APPEARANCE', style: compactSectionTitleStyle(context)),
          const SizedBox(height: 6),
          CompactSegmentedBar<ThemeMode>(
            selected: state.themeMode,
            segments: const [
              CompactSegment(value: ThemeMode.system, label: 'System'),
              CompactSegment(value: ThemeMode.light, label: 'Light'),
              CompactSegment(value: ThemeMode.dark, label: 'Dark'),
            ],
            onChanged: (mode) => state.setThemeMode(mode),
          ),

          const SizedBox(height: 14),

          // Currency
          Text('CURRENCY', style: compactSectionTitleStyle(context)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: AppFormatters.supportedCurrencies.map((option) {
              final selected = state.currencyCode == option.code;
              return ChoiceChip(
                label: Text('${option.symbol}  ${option.code}'),
                selected: selected,
                showCheckmark: false,
                selectedColor: theme.colorScheme.primaryContainer,
                labelStyle: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  color: selected
                      ? theme.colorScheme.onPrimaryContainer
                      : theme.colorScheme.onSurface,
                ),
                side: BorderSide(
                  color: selected
                      ? theme.colorScheme.primary
                      : theme.colorScheme.outlineVariant.withValues(
                          alpha: isDark ? 0.85 : 0.75,
                        ),
                ),
                onSelected: (_) => state.setCurrencyCode(option.code),
              );
            }).toList(),
          ),

          const SizedBox(height: 14),

          // Quick Links
          Text('TOOLS & DATA', style: compactSectionTitleStyle(context)),
          const SizedBox(height: 6),
          GroupedSurface(
            children: [
              ValueListenableBuilder<List<DetectedTransaction>>(
                valueListenable:
                    NotificationCaptureService.instance.pendingTransactions,
                builder: (ctx, pending, _) {
                  return CompactListRow(
                    icon: Icons.notifications_active_outlined,
                    iconColor: theme.colorScheme.primary,
                    title: 'Auto-Capture (TnG / Bank)',
                    subtitle: 'On-device payment alert detection',
                    trailingBadge: pending.isNotEmpty
                        ? StatusPill(
                            label: '${pending.length} pending',
                            color: theme.colorScheme.primary,
                            backgroundColor: theme.colorScheme.primaryContainer,
                          )
                        : null,
                    trailingWidget: Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    onTap: () => Navigator.of(
                      context,
                    ).pop(_SettingsQuickAction.autoCapture),
                  );
                },
              ),
              CompactListRow(
                icon: Icons.notifications_outlined,
                iconColor: theme.colorScheme.primary,
                title: 'Enable Notifications',
                subtitle: 'Calm daily summary & check-in',
                trailingWidget: Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                onTap: () => Navigator.of(
                  context,
                ).pop(_SettingsQuickAction.enableNotifications),
              ),
              CompactListRow(
                icon: Icons.file_download_outlined,
                iconColor: theme.colorScheme.primary,
                title: 'Create Local Backup',
                subtitle: 'Save snapshot of your local data',
                trailingWidget: Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                onTap: () => Navigator.of(
                  context,
                ).pop(_SettingsQuickAction.createBackup),
              ),
              CompactListRow(
                icon: Icons.restore_rounded,
                iconColor: theme.colorScheme.primary,
                title: 'Restore Latest Backup',
                subtitle: 'Recover from your newest backup file',
                trailingWidget: Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                onTap: () => Navigator.of(
                  context,
                ).pop(_SettingsQuickAction.restoreBackup),
              ),
              CompactListRow(
                icon: Icons.help_outline_rounded,
                iconColor: theme.colorScheme.primary,
                title: 'User Guide',
                subtitle: '3-step RMinder overview',
                trailingWidget: Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                onTap: () => Navigator.of(
                  context,
                ).pop(_SettingsQuickAction.userGuide),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPresetTile({
    required BuildContext context,
    required AppThemePreset preset,
    required bool selected,
    required Brightness brightness,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final accent = AppTheme.presetAccentPreview(preset, brightness);
    final canvas = AppTheme.presetCanvasPreview(preset, brightness);

    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected
            ? theme.colorScheme.primaryContainer.withValues(alpha: 0.45)
            : theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: selected
                    ? theme.colorScheme.primary
                    : theme.colorScheme.outlineVariant,
                width: selected ? 1.5 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        color: canvas,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: theme.colorScheme.outlineVariant,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: accent,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                    const Spacer(),
                    if (selected)
                      Icon(
                        Icons.check_circle_rounded,
                        size: 15,
                        color: theme.colorScheme.primary,
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  _presetDisplayName(preset),
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 1),
                Text(
                  _presetSubtitle(preset),
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10,
                    fontWeight: FontWeight.w500,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// 2. Edit Closed Period Budget Sheet (Disposes ALL N Controllers Cleanly)
// ============================================================================

Future<bool?> showEditPeriodBudgetSheet(
  BuildContext context, {
  required DateTime periodStart,
  required String periodLabel,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _EditPeriodBudgetSheet(
      periodStart: periodStart,
      periodLabel: periodLabel,
    ),
  );
}

class _EditPeriodBudgetSheet extends StatefulWidget {
  final DateTime periodStart;
  final String periodLabel;

  const _EditPeriodBudgetSheet({
    required this.periodStart,
    required this.periodLabel,
  });

  @override
  State<_EditPeriodBudgetSheet> createState() => _EditPeriodBudgetSheetState();
}

class _EditPeriodBudgetSheetState extends State<_EditPeriodBudgetSheet> {
  final Map<int, TextEditingController> _amtCtrls = {};
  List<models.BudgetSnapshot> _snaps = const [];
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadSnapshots();
  }

  Future<void> _loadSnapshots() async {
    List<models.BudgetSnapshot> loaded = [];
    try {
      loaded = await RMinderDatabase.instance.getBudgetSnapshotsFor(
        widget.periodStart,
      );
    } catch (e, st) {
      logError(e, st);
    }
    if (!mounted) return;

    if (loaded.isEmpty) {
      final cats = context
          .read<AppState>()
          .categories
          .where((c) => c.inBudget && c.id != null)
          .toList();
      final psDate = AppFormatters.dateOnly(widget.periodStart);
      loaded = [
        for (final c in cats)
          models.BudgetSnapshot(
            periodStart: psDate,
            categoryId: c.id!,
            categoryName: c.name,
            budgetLimit: c.budgetLimit,
          ),
      ];
    }

    loaded.sort(
      (a, b) =>
          a.categoryName.toLowerCase().compareTo(b.categoryName.toLowerCase()),
    );

    _disposeAllControllers();
    for (final s in loaded) {
      _amtCtrls[s.categoryId] = TextEditingController(
        text: s.budgetLimit.toStringAsFixed(2),
      );
    }

    setState(() {
      _snaps = loaded;
      _loading = false;
    });
  }

  void _disposeAllControllers() {
    for (final ctrl in _amtCtrls.values) {
      ctrl.dispose();
    }
    _amtCtrls.clear();
  }

  @override
  void dispose() {
    _disposeAllControllers();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);

    final editedCats = <models.BudgetCategory>[];
    for (final s in _snaps) {
      final txt = _amtCtrls[s.categoryId]?.text.trim() ?? '0';
      final limit = double.tryParse(txt) ?? 0.0;
      editedCats.add(
        models.BudgetCategory(
          id: s.categoryId,
          name: s.categoryName,
          budgetLimit: limit < 0 ? 0.0 : limit,
          spent: 0,
        ),
      );
    }

    try {
      await RMinderDatabase.instance.saveBudgetSnapshotForPeriod(
        widget.periodStart,
        editedCats,
      );
      if (!mounted) return;
      await context.read<AppState>().refresh();
      if (!mounted) return;
      showUndoSnackBar(context, message: 'Saved period budget.');
      Navigator.of(context).pop(true);
    } catch (e, st) {
      logError(e, st);
      if (!mounted) return;
      setState(() => _saving = false);
      showUndoSnackBar(context, message: 'Failed to save budget for period.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final currencyCode = context.select<AppState, String>(
      (s) => s.currencyCode,
    );
    final prefix = AppFormatters.inputPrefix(currencyCode);
    final maxListHeight = MediaQuery.sizeOf(context).height * 0.5;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Edit Period Budget', style: theme.textTheme.titleLarge),
          const SizedBox(height: 2),
          Text(widget.periodLabel, style: compactMutedStyle(context)),
          const SizedBox(height: 12),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_snaps.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(
                'No budget categories recorded for this period.',
                style: compactMutedStyle(context),
                textAlign: TextAlign.center,
              ),
            )
          else
            Flexible(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxListHeight),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _snaps.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (ctx, i) {
                    final snap = _snaps[i];
                    return Row(
                      children: [
                        Expanded(
                          child: Text(
                            snap.categoryName,
                            style: theme.textTheme.titleMedium,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 12),
                        SizedBox(
                          width: 132,
                          child: TextField(
                            controller: _amtCtrls[snap.categoryId],
                            style: tabularAmountStyle(
                              theme.textTheme.bodyMedium,
                            ),
                            decoration: InputDecoration(
                              labelText: 'Limit',
                              prefixText: prefix,
                            ),
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: false,
                              signed: false,
                            ),
                            inputFormatters: [CurrencyInputFormatter()],
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _saving
                      ? null
                      : () => Navigator.of(context).pop(false),
                  child: const Text('Cancel'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: FilledButton(
                  onPressed: (_loading || _saving) ? null : _save,
                  child: Text(_saving ? 'Saving...' : 'Save Changes'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// 3. Edit Closed Period Income Sheet (Disposes Removed + Remaining Controllers)
// ============================================================================

Future<bool?> showEditPeriodIncomeSheet(
  BuildContext context, {
  required DateTime periodStart,
  required String periodLabel,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _EditPeriodIncomeSheet(
      periodStart: periodStart,
      periodLabel: periodLabel,
    ),
  );
}

class _IncomeRowControllers {
  final TextEditingController name;
  final TextEditingController amount;

  _IncomeRowControllers({required String initialName, required double initialAmount})
      : name = TextEditingController(text: initialName),
        amount = TextEditingController(text: initialAmount.toStringAsFixed(2));

  void dispose() {
    name.dispose();
    amount.dispose();
  }
}

class _EditPeriodIncomeSheet extends StatefulWidget {
  final DateTime periodStart;
  final String periodLabel;

  const _EditPeriodIncomeSheet({
    required this.periodStart,
    required this.periodLabel,
  });

  @override
  State<_EditPeriodIncomeSheet> createState() => _EditPeriodIncomeSheetState();
}

class _EditPeriodIncomeSheetState extends State<_EditPeriodIncomeSheet> {
  final List<_IncomeRowControllers> _rows = [];
  final List<_IncomeRowControllers> _retiredRows = [];
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadIncomeRows();
  }

  Future<void> _loadIncomeRows() async {
    List<Map<String, dynamic>> loaded = [];
    try {
      loaded = await RMinderDatabase.instance.getIncomeSnapshotsFor(
        widget.periodStart,
      );
    } catch (e, st) {
      logError(e, st);
    }
    if (!mounted) return;

    if (loaded.isEmpty) {
      final sources = context.read<AppState>().incomeSources;
      loaded = [
        for (final s in sources) {'source_name': s.name, 'amount': s.amount},
      ];
    }

    _disposeAllRows();
    for (final row in loaded) {
      final name = (row['source_name'] ?? '').toString();
      final amount = ((row['amount'] ?? 0) as num).toDouble();
      _rows.add(
        _IncomeRowControllers(initialName: name, initialAmount: amount),
      );
    }

    setState(() => _loading = false);
  }

  void _disposeAllRows() {
    for (final row in _rows) {
      row.dispose();
    }
    _rows.clear();
    for (final row in _retiredRows) {
      row.dispose();
    }
    _retiredRows.clear();
  }

  void _addRow() {
    setState(() {
      _rows.add(_IncomeRowControllers(initialName: '', initialAmount: 0.0));
    });
  }

  void _removeRow(int index) {
    if (index < 0 || index >= _rows.length) return;
    final removed = _rows.removeAt(index);
    _retiredRows.add(removed);
    setState(() {});
  }

  @override
  void dispose() {
    _disposeAllRows();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);

    final edits = <models.IncomeSource>[];
    for (final row in _rows) {
      final name = row.name.text.trim();
      final amount = double.tryParse(row.amount.text.trim()) ?? 0.0;
      if (name.isEmpty || amount < 0) continue;
      edits.add(models.IncomeSource(name: name, amount: amount));
    }

    try {
      await RMinderDatabase.instance.saveIncomeSnapshotForPeriod(
        widget.periodStart,
        edits,
      );
      if (!mounted) return;
      await context.read<AppState>().refresh();
      if (!mounted) return;
      showUndoSnackBar(context, message: 'Saved period income.');
      Navigator.of(context).pop(true);
    } catch (e, st) {
      logError(e, st);
      if (!mounted) return;
      setState(() => _saving = false);
      showUndoSnackBar(context, message: 'Failed to save income for period.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final currencyCode = context.select<AppState, String>(
      (s) => s.currencyCode,
    );
    final prefix = AppFormatters.inputPrefix(currencyCode);
    final maxListHeight = MediaQuery.sizeOf(context).height * 0.48;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Edit Period Income',
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: 2),
                    Text(widget.periodLabel, style: compactMutedStyle(context)),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: (_loading || _saving) ? null : _addRow,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Add'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Text(
                'No income sources for this period. Tap Add to create one.',
                style: compactMutedStyle(context),
                textAlign: TextAlign.center,
              ),
            )
          else
            Flexible(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxListHeight),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _rows.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (ctx, i) {
                    final row = _rows[i];
                    return Row(
                      key: ObjectKey(row),
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 5,
                          child: TextField(
                            controller: row.name,
                            maxLength: 24,
                            decoration: const InputDecoration(
                              labelText: 'Source',
                              counterText: '',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 4,
                          child: TextField(
                            controller: row.amount,
                            style: tabularAmountStyle(
                              theme.textTheme.bodyMedium,
                            ),
                            decoration: InputDecoration(
                              labelText: 'Amount',
                              prefixText: prefix,
                            ),
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: false,
                              signed: false,
                            ),
                            inputFormatters: [CurrencyInputFormatter()],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Remove source',
                          onPressed: _saving ? null : () => _removeRow(i),
                          icon: Icon(
                            Icons.delete_outline_rounded,
                            size: 20,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _saving
                      ? null
                      : () => Navigator.of(context).pop(false),
                  child: const Text('Cancel'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: FilledButton(
                  onPressed: (_loading || _saving) ? null : _save,
                  child: Text(_saving ? 'Saving...' : 'Save Changes'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// 4. Jump to Period Sheet
// ============================================================================

Future<DateTime?> showJumpToPeriodSheet(
  BuildContext context, {
  required List<DateTime> periods,
  required DateTime selectedStart,
  required String Function(DateTime) labelFor,
  required bool Function(DateTime) isClosedFor,
}) {
  return showModalBottomSheet<DateTime>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _JumpToPeriodSheet(
      periods: periods,
      selectedStart: selectedStart,
      labelFor: labelFor,
      isClosedFor: isClosedFor,
    ),
  );
}

class _JumpToPeriodSheet extends StatefulWidget {
  final List<DateTime> periods;
  final DateTime selectedStart;
  final String Function(DateTime) labelFor;
  final bool Function(DateTime) isClosedFor;

  const _JumpToPeriodSheet({
    required this.periods,
    required this.selectedStart,
    required this.labelFor,
    required this.isClosedFor,
  });

  @override
  State<_JumpToPeriodSheet> createState() => _JumpToPeriodSheetState();
}

class _JumpToPeriodSheetState extends State<_JumpToPeriodSheet> {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.55;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Select Period', style: theme.textTheme.titleLarge),
          const SizedBox(height: 10),
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: SingleChildScrollView(
              child: GroupedSurface(
                dividerIndent: 12,
                children: widget.periods.map((period) {
                  final isSelected = AppFormatters.sameDay(
                    period,
                    widget.selectedStart,
                  );
                  final isClosed = widget.isClosedFor(period);
                  return CompactListRow(
                    title: widget.labelFor(period),
                    trailingBadge: StatusPill(
                      label: isClosed ? 'Closed' : 'Active',
                      color: isClosed
                          ? theme.colorScheme.onSurfaceVariant
                          : theme.colorScheme.primary,
                      backgroundColor: isClosed
                          ? theme.colorScheme.surfaceContainer
                          : theme.colorScheme.primaryContainer,
                    ),
                    trailingWidget: isSelected
                        ? Icon(
                            Icons.check_rounded,
                            size: 18,
                            color: theme.colorScheme.primary,
                          )
                        : null,
                    onTap: () => Navigator.of(context).pop(period),
                  );
                }).toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// 5. Category Slice Detail Sheet (Real Limit, Spent & Remaining — Fixes B2!)
// ============================================================================

Future<void> showCategorySliceDetailSheet(
  BuildContext context,
  CategoryBreakdown data, {
  required String currencyCode,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _CategorySliceDetailSheet(
      data: data,
      currencyCode: currencyCode,
    ),
  );
}

class _CategorySliceDetailSheet extends StatefulWidget {
  final CategoryBreakdown data;
  final String currencyCode;

  const _CategorySliceDetailSheet({
    required this.data,
    required this.currencyCode,
  });

  @override
  State<_CategorySliceDetailSheet> createState() =>
      _CategorySliceDetailSheetState();
}

class _CategorySliceDetailSheetState extends State<_CategorySliceDetailSheet> {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fin = context.financeColors;
    final data = widget.data;
    final currencyCode = widget.currencyCode;

    final isUnallocated =
        data.categoryId == null && data.name.toLowerCase() == 'unallocated';
    final remaining = data.limit - data.spent;
    final isOver = remaining < -0.01;
    final progress = data.limit > 0
        ? (data.spent / data.limit).clamp(0.0, 1.0)
        : 0.0;
    final pctUsed = data.limit > 0
        ? ((data.spent / data.limit) * 100).round()
        : 0;
    final isNear = !isOver && data.limit > 0 && (data.spent / data.limit) >= 0.85;

    final statusColor = isOver
        ? fin.negative
        : isNear
        ? fin.warning
        : fin.positive;
    final statusBg = isOver
        ? fin.negativeContainer
        : isNear
        ? fin.warningContainer
        : fin.positiveContainer;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  data.name,
                  style: theme.textTheme.titleLarge,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (!isUnallocated)
                StatusPill(
                  label: '$pctUsed% used',
                  color: statusColor,
                  backgroundColor: statusBg,
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (isUnallocated)
            GroupedSurface(
              dividerIndent: 12,
              children: [
                CompactListRow(
                  title: 'Ready to Assign',
                  subtitle: 'Unallocated income in this period',
                  trailingPrimary: AppFormatters.formatAmount(
                    data.limit,
                    currencyCode: currencyCode,
                  ),
                  trailingPrimaryColor: theme.colorScheme.primary,
                ),
              ],
            )
          else ...[
            AppProgressBar(
              value: progress,
              height: 6,
              color: isOver
                  ? fin.negative
                  : isNear
                  ? fin.warning
                  : theme.colorScheme.primary,
            ),
            const SizedBox(height: 12),
            GroupedSurface(
              dividerIndent: 12,
              children: [
                CompactListRow(
                  title: 'Planned Limit',
                  trailingPrimary: AppFormatters.formatAmount(
                    data.limit,
                    currencyCode: currencyCode,
                  ),
                ),
                CompactListRow(
                  title: 'Spent / Paid',
                  trailingPrimary: AppFormatters.formatAmount(
                    data.spent,
                    currencyCode: currencyCode,
                  ),
                ),
                CompactListRow(
                  title: isOver ? 'Over Plan' : 'Remaining',
                  trailingPrimary: AppFormatters.formatAmount(
                    remaining.abs(),
                    currencyCode: currencyCode,
                  ),
                  trailingPrimaryColor: isOver ? fin.negative : fin.positive,
                ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }
}
