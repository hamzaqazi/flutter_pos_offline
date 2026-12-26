import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/app/widgets/drive_backup_button.dart';
import 'package:ad_shop_pos/data/services/auto_backup_service.dart';
import 'package:ad_shop_pos/data/services/google_drive_service.dart';
import 'package:ad_shop_pos/data/services/import_service.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:share_plus/share_plus.dart' show XFile;
import 'package:ad_shop_pos/app/utils/share_helper.dart';

import 'backup_ui.dart';

/// The one place for backups: back up now, the automatic schedule, how many
/// to keep, every backup on this phone (restore, share, delete) and the way
/// to Google Drive. Settings and the dashboard both open this page.
class BackupHistoryPage extends StatefulWidget {
  const BackupHistoryPage({super.key});

  @override
  State<BackupHistoryPage> createState() => _BackupHistoryPageState();
}

class _BackupHistoryPageState extends State<BackupHistoryPage> {
  List<BackupFileInfo> _backups = [];
  bool _loading = true;
  int _totalSizeKB = 0;

  @override
  void initState() {
    super.initState();
    _loadBackups();
  }

  Future<void> _loadBackups() async {
    setState(() => _loading = true);
    final backups = await AutoBackupService.listBackups();
    final totalSize = await AutoBackupService.totalBackupSizeKB();
    if (!mounted) return;
    setState(() {
      _backups = backups;
      _totalSizeKB = totalSize;
      _loading = false;
    });
  }

  String get _totalSize => _totalSizeKB < 1024
      ? '$_totalSizeKB KB'
      : '${(_totalSizeKB / 1024).toStringAsFixed(1)} MB';

  bool get _driveOn =>
      GoogleDriveService.isEnabled && GoogleDriveService.isSignedIn;

  String _doneLabel = 'Saved on this phone';

  /// Backs up, then names where the copy went for the button's done state.
  Future<bool> _backUp() async {
    final ok = await AutoBackupService.performAutoBackup();
    if (mounted) {
      setState(() {
        _doneLabel = AutoBackupService.lastBackupUploaded
            ? 'Saved on this phone and Drive'
            : 'Saved on this phone';
      });
    }
    return ok;
  }

  Future<void> _pickSchedule() async {
    final current = AutoBackupService.scheduleLabel.toLowerCase();
    final picked = await _pickOption<String>(
      title: 'Automatic backups',
      options: const [('off', 'Off'), ('daily', 'Daily'), ('weekly', 'Weekly')],
      selected: current,
    );
    if (picked == null || picked == current) return;
    await AutoBackupService.setSchedule(picked);
    if (mounted) setState(() {});
  }

  Future<void> _pickKeep() async {
    final current = AutoBackupService.keepLast;
    final picked = await _pickOption<int>(
      title: 'Backups to keep',
      options: const [
        (3, '3 newest'),
        (5, '5 newest'),
        (7, '7 newest'),
        (14, '14 newest'),
        (30, '30 newest'),
      ],
      selected: current,
    );
    if (picked == null || picked == current) return;
    await AutoBackupService.setMaxBackups(picked);
    if (mounted) setState(() {});
  }

  Future<T?> _pickOption<T>({
    required String title,
    required List<(T, String)> options,
    required T selected,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      showDragHandle: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            0,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(
                  left: AppSpacing.xs,
                  bottom: AppSpacing.md,
                ),
                child: Text(
                  title,
                  style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              BackupGroup(
                children: [
                  for (final (value, label) in options)
                    ListTile(
                      title: Text(label),
                      trailing: value == selected
                          ? Icon(
                              Icons.check_rounded,
                              color: Theme.of(ctx).colorScheme.primary,
                            )
                          : null,
                      onTap: () => Navigator.of(ctx).pop(value),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _toast(String title, String message) {
    Get.snackbar(
      title,
      message,
      snackPosition: SnackPosition.BOTTOM,
      backgroundColor: AppColors.snackBar,
      colorText: Colors.white,
      duration: const Duration(seconds: 3),
    );
  }

  void _openActions(BackupFileInfo info) {
    showBackupActions(
      context,
      title: backupWhen(info.date),
      subtitle: info.formattedSize,
      actions: [
        BackupAction(
          Icons.restore_rounded,
          'Restore to this phone',
          onTap: () => _restore(info),
        ),
        BackupAction(
          Icons.ios_share_rounded,
          'Share backup file',
          onTap: () => _share(info),
        ),
        BackupAction(
          Icons.delete_outline_rounded,
          'Delete backup',
          destructive: true,
          onTap: () => _delete(info),
        ),
      ],
    );
  }

  Future<void> _restore(BackupFileInfo info) async {
    final data = await AutoBackupService.readBackupFile(info.file);
    if (!mounted) return;
    if (data == null) {
      _toast("Couldn't read backup", 'This backup file may be damaged.');
      return;
    }

    final confirmed = await confirmBackupRestore(
      context,
      when: backupWhen(info.date),
      size: info.formattedSize,
      summary: ImportService.analyzeBackup(data),
    );
    if (!confirmed || !mounted) return;

    final close = showBackupBusy(context, 'Restoring…');
    final ok = await ImportService.importBackup(data);
    close();
    if (ok) _toast('Restored', 'Backup from ${backupWhen(info.date)}.');
  }

  /// Send the file anywhere (WhatsApp, email, Files…) to keep a copy off
  /// this phone.
  Future<void> _share(BackupFileInfo info) async {
    try {
      await shareFiles([
        XFile(info.file.path),
      ], subject: 'Codynest POS backup · ${backupWhen(info.date)}');
    } catch (e) {
      _toast("Couldn't share", '$e');
    }
  }

  Future<void> _delete(BackupFileInfo info) async {
    final ok = await confirmBackupDelete(
      context,
      title: 'Delete this backup?',
      message:
          'The backup from ${backupWhen(info.date)} will be removed from '
          "this phone. This can't be undone.",
    );
    if (!ok || !mounted) return;
    await AutoBackupService.deleteBackup(info);
    await _loadBackups();
  }

  Future<void> _deleteAll() async {
    final ok = await confirmBackupDelete(
      context,
      title: 'Delete all backups?',
      message:
          'All ${_backups.length} backups ($_totalSize) will be removed from '
          "this phone. This can't be undone.",
    );
    if (!ok || !mounted) return;
    await AutoBackupService.deleteAllBackups();
    await _loadBackups();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final latest = _backups.isEmpty ? null : _backups.first;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Backups'),
        actions: [
          IconButton(
            onPressed: _loading ? null : _loadBackups,
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadBackups,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.massive,
          ),
          children: [
            BackupGroup(
              children: [
                _InfoRow(
                  label: 'Last backup',
                  value: _loading
                      ? '…'
                      : latest == null
                      ? 'Never'
                      : backupWhen(latest.date),
                ),
                if (AutoBackupService.hasPendingChanges)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.lg,
                      AppSpacing.lg,
                      0,
                    ),
                    child: WhatsNewInBackup(
                      lines: AutoBackupService.whatsNew(),
                      boxed: false,
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: DriveBackupButton(
                    onBackup: _backUp,
                    onFinished: _loadBackups,
                    doneLabel: _doneLabel,
                    doneIcon: Icons.check_circle_rounded,
                    failTitle: 'Backup failed',
                    failMessage:
                        "Couldn't save the backup on this phone. Please try again.",
                  ),
                ),
              ],
            ),
            BackupFootnote(
              _driveOn
                  ? 'Each backup is saved on this phone and uploaded to '
                        'Google Drive.'
                  : 'Each backup is saved on this phone.',
            ),

            const BackupGroupLabel('Automatic backups'),
            BackupGroup(
              children: [
                _InfoRow(
                  label: 'Schedule',
                  value: AutoBackupService.scheduleLabel,
                  onTap: _pickSchedule,
                ),
                _InfoRow(
                  label: 'Keep',
                  value: '${AutoBackupService.keepLast} newest',
                  onTap: _pickKeep,
                ),
              ],
            ),
            BackupFootnote(
              AutoBackupService.isScheduled
                  ? 'A backup is made when you open the app and one is due. '
                        'Older backups beyond the ${AutoBackupService.keepLast} '
                        'newest are removed.'
                  : 'Automatic backups are off. Use Back up now, or pick a '
                        'schedule.',
            ),

            const BackupGroupLabel('Off this phone'),
            BackupGroup(
              children: [
                _InfoRow(
                  label: 'Google Drive',
                  value: _driveOn ? 'On' : 'Off',
                  onTap: () async {
                    await Get.toNamed('/drive-backup');
                    if (mounted) setState(() {});
                  },
                ),
              ],
            ),

            BackupGroupLabel(
              _backups.isEmpty
                  ? 'On this phone'
                  : 'On this phone · ${_backups.length} · $_totalSize',
            ),
            if (_loading)
              const BackupGroup(
                children: [
                  Padding(
                    padding: EdgeInsets.all(AppSpacing.xl),
                    child: Center(
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.4),
                      ),
                    ),
                  ),
                ],
              )
            else if (_backups.isEmpty)
              BackupGroup(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Text(
                      'No backups on this phone yet. Tap Back up now to '
                      'make the first one.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              )
            else
              BackupGroup(
                children: [
                  for (var i = 0; i < _backups.length; i++)
                    _BackupRow(
                      info: _backups[i],
                      isLatest: i == 0,
                      onTap: () => _openActions(_backups[i]),
                    ),
                ],
              ),
            const BackupFootnote(
              'Uninstalling the app deletes these backups. Use Google Drive, '
              'or Share a backup, to keep a copy somewhere else.',
            ),

            if (_backups.length > 1) ...[
              const SizedBox(height: AppSpacing.xl),
              BackupGroup(
                children: [
                  ListTile(
                    title: Text(
                      'Delete all backups',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.danger),
                    ),
                    onTap: _deleteAll,
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value, this.onTap});

  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final row = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md + 2,
      ),
      child: Row(
        children: [
          Expanded(child: Text(label, style: theme.textTheme.bodyLarge)),
          Text(
            value,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          if (onTap != null) ...[
            const SizedBox(width: AppSpacing.xs),
            Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: AppColors.textTertiary,
            ),
          ],
        ],
      ),
    );
    return onTap == null ? row : InkWell(onTap: onTap, child: row);
  }
}

class _BackupRow extends StatelessWidget {
  const _BackupRow({
    required this.info,
    required this.isLatest,
    required this.onTap,
  });

  final BackupFileInfo info;
  final bool isLatest;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        child: Row(
          children: [
            Icon(
              Icons.description_outlined,
              size: 22,
              color: AppColors.textSecondary,
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(backupWhen(info.date), style: theme.textTheme.bodyLarge),
                  const SizedBox(height: 2),
                  Text(
                    isLatest
                        ? '${info.formattedSize} · Latest'
                        : info.formattedSize,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.more_horiz_rounded, color: AppColors.textTertiary),
          ],
        ),
      ),
    );
  }
}
