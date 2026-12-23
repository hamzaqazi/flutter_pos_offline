import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/app/widgets/drive_backup_button.dart';
import 'package:ad_shop_pos/data/services/auto_backup_service.dart';
import 'package:ad_shop_pos/data/services/import_service.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:share_plus/share_plus.dart' show XFile;
import 'package:ad_shop_pos/app/utils/share_helper.dart';

import 'backup_ui.dart';

/// Backups saved on this phone: back up now, and restore, share or
/// delete each backup. Same layout as the Google Drive page.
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

  String get _autoBackupLabel {
    if (!AutoBackupService.isEnabled) return 'Off';
    switch (AutoBackupService.frequency) {
      case 'daily':
        return 'Daily';
      case 'weekly':
        return 'Weekly';
      default:
        return 'On';
    }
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
        title: const Text('Backups on this phone'),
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
                _InfoRow(label: 'Auto backup', value: _autoBackupLabel),
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: DriveBackupButton(
                    onBackup: AutoBackupService.performAutoBackup,
                    onFinished: _loadBackups,
                    doneLabel: 'Saved on this phone',
                    doneIcon: Icons.check_circle_rounded,
                  ),
                ),
              ],
            ),

            BackupGroupLabel(
              _backups.isEmpty
                  ? 'Backups'
                  : 'Backups · ${_backups.length} · $_totalSize',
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
            BackupFootnote(
              'The ${AutoBackupService.keepLast} newest backups are kept. '
              'Uninstalling the app deletes them, so use Google Drive or '
              'Share to keep a copy somewhere else.',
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
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md + 2,
      ),
      child: Row(
        children: [
          Expanded(child: Text(label, style: theme.textTheme.bodyMedium)),
          Text(
            value,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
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
