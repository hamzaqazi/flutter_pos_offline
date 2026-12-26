import 'package:ad_shop_pos/app/theme/app_theme.dart';
import 'package:ad_shop_pos/app/widgets/drive_backup_button.dart';
import 'package:ad_shop_pos/app/widgets/premium_gate.dart';
import 'package:ad_shop_pos/data/services/auto_backup_service.dart';
import 'package:ad_shop_pos/data/services/google_drive_service.dart';
import 'package:ad_shop_pos/data/services/import_service.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'backup_ui.dart';

/// Backups stored in the user's Google Drive: back up now, and restore,
/// save a copy of, or delete each backup.
class DriveBackupPage extends StatefulWidget {
  const DriveBackupPage({super.key});

  @override
  State<DriveBackupPage> createState() => _DriveBackupPageState();
}

class _DriveBackupPageState extends State<DriveBackupPage> {
  List<DriveBackupInfo> _backups = [];
  bool _loading = true;
  bool _signingIn = false;

  @override
  void initState() {
    super.initState();
    _loadBackups();
  }

  Future<void> _loadBackups() async {
    if (!GoogleDriveService.isSignedIn) {
      setState(() => _loading = false);
      return;
    }
    setState(() => _loading = true);
    final backups = await GoogleDriveService.listBackups();
    if (!mounted) return;
    setState(() {
      _backups = backups;
      _loading = false;
    });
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

  Future<void> _signIn() async {
    setState(() => _signingIn = true);
    final ok = await GoogleDriveService.signIn();
    if (!mounted) return;
    setState(() => _signingIn = false);
    if (ok) {
      await _loadBackups();
    } else if (!GoogleDriveService.lastSignInCancelled) {
      _toast(
        "Couldn't connect",
        GoogleDriveService.lastErrorMessage.isNotEmpty
            ? GoogleDriveService.lastErrorMessage
            : 'Check your internet connection and try again.',
      );
    }
  }

  void _openActions(DriveBackupInfo info) {
    showBackupActions(
      context,
      title: backupWhen(info.createdTime),
      subtitle: info.formattedSize,
      actions: [
        BackupAction(
          Icons.restore_rounded,
          'Restore to this phone',
          onTap: () => _restore(info),
        ),
        BackupAction(
          Icons.download_rounded,
          'Save a copy to this phone',
          onTap: () => _saveCopy(info),
        ),
        BackupAction(
          Icons.delete_outline_rounded,
          'Delete from Drive',
          destructive: true,
          onTap: () => _delete(info),
        ),
      ],
    );
  }

  Future<void> _restore(DriveBackupInfo info) async {
    var close = showBackupBusy(context, 'Downloading backup…');
    final data = await GoogleDriveService.downloadBackup(info.id);
    close();
    if (!mounted) return;
    if (data == null) {
      _toast("Couldn't download", 'Check your connection and try again.');
      return;
    }

    final confirmed = await confirmBackupRestore(
      context,
      when: backupWhen(info.createdTime),
      size: info.formattedSize,
      summary: ImportService.analyzeBackup(data),
    );
    if (!confirmed || !mounted) return;

    close = showBackupBusy(context, 'Restoring…');
    final ok = await ImportService.importBackup(data);
    close();
    if (ok) {
      _toast('Restored', 'Backup from ${backupWhen(info.createdTime)}.');
    }
  }

  /// Download the file and let the user pick where to save it (the system
  /// save dialog: Downloads, SD card, Files…).
  Future<void> _saveCopy(DriveBackupInfo info) async {
    final close = showBackupBusy(context, 'Downloading backup…');
    final bytes = await GoogleDriveService.downloadBackupBytes(info.id);
    close();
    if (!mounted) return;
    if (bytes == null) {
      _toast("Couldn't download", 'Check your connection and try again.');
      return;
    }
    try {
      final path = await FilePicker.platform.saveFile(
        dialogTitle: 'Save backup file',
        fileName: info.name,
        type: FileType.custom,
        allowedExtensions: ['json'],
        bytes: bytes,
      );
      if (path != null) _toast('Saved', 'Backup copy saved to this phone.');
    } catch (e) {
      _toast("Couldn't save", '$e');
    }
  }

  Future<void> _delete(DriveBackupInfo info) async {
    final ok = await confirmBackupDelete(
      context,
      title: 'Delete this backup?',
      message:
          'The backup from ${backupWhen(info.createdTime)} will be removed '
          "from your Google Drive. This can't be undone.",
    );
    if (!ok || !mounted) return;
    final close = showBackupBusy(context, 'Deleting…');
    final deleted = await GoogleDriveService.deleteBackup(info.id);
    close();
    await _loadBackups();
    if (!deleted) {
      _toast("Couldn't delete", 'Check your connection and try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Google Drive'),
        actions: [
          if (GoogleDriveService.isSignedIn)
            IconButton(
              onPressed: _loading ? null : _loadBackups,
              icon: const Icon(Icons.refresh_rounded),
              tooltip: 'Refresh',
            ),
        ],
      ),
      body: PremiumGate(
        feature: 'Google Drive Backup',
        child: Obx(() {
          GoogleDriveService.revision.value;
          return GoogleDriveService.isSignedIn
              ? _buildSignedIn(context)
              : _buildSignedOut(context);
        }),
      ),
    );
  }

  Widget _buildSignedOut(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        const SizedBox(height: AppSpacing.xxxl),
        Icon(Icons.cloud_outlined, size: 48, color: AppColors.textTertiary),
        const SizedBox(height: AppSpacing.lg),
        Text(
          'Back up to Google Drive',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Keep a copy of your products, sales and customers in your own '
          'Google Drive, so nothing is lost if this phone is lost or reset.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: AppColors.textSecondary,
            height: 1.4,
          ),
        ),
        const SizedBox(height: AppSpacing.xxl),
        FilledButton(
          onPressed: _signingIn ? null : _signIn,
          child: _signingIn
              ? const _ButtonSpinner()
              : const Text('Connect Google account'),
        ),
      ],
    );
  }

  Widget _buildSignedIn(BuildContext context) {
    final theme = Theme.of(context);
    final latest = _backups.isEmpty ? null : _backups.first;

    return RefreshIndicator(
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
              _AccountRow(),
              Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Last backup',
                            style: theme.textTheme.bodyMedium,
                          ),
                        ),
                        Text(
                          _loading
                              ? '…'
                              : latest == null
                              ? 'Never'
                              : backupWhen(latest.createdTime),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    if (AutoBackupService.hasPendingChanges) ...[
                      const SizedBox(height: AppSpacing.md),
                      WhatsNewInBackup(
                        lines: AutoBackupService.whatsNew(),
                        boxed: false,
                      ),
                    ],
                    const SizedBox(height: AppSpacing.lg),
                    DriveBackupButton(
                      onBackup: AutoBackupService.uploadToDriveNow,
                      onFinished: _loadBackups,
                    ),
                  ],
                ),
              ),
            ],
          ),

          BackupGroupLabel(
            _backups.isEmpty ? 'Backups' : 'Backups · ${_backups.length}',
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
                    'No backups in Drive yet. Tap Back up now to make the '
                    'first one.',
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
            'Drive keeps your ${GoogleDriveService.maxDriveBackups} newest '
            'backups in the "Codynest POS Backups" folder. Tap a backup to '
            'restore it, save a copy, or delete it.',
          ),
        ],
      ),
    );
  }
}

class _AccountRow extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = GoogleDriveService.accountName;
    final email = GoogleDriveService.accountEmail;
    final photo = GoogleDriveService.accountPhoto;
    final initial = (name.isNotEmpty ? name : email).characters.firstOrNull;

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: AppColors.muted,
            backgroundImage: photo.isNotEmpty ? NetworkImage(photo) : null,
            child: photo.isEmpty
                ? Text(
                    (initial ?? '?').toUpperCase(),
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  )
                : null,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name.isNotEmpty ? name : 'Google account',
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                if (email.isNotEmpty)
                  Text(
                    email,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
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

  final DriveBackupInfo info;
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
                  Text(
                    backupWhen(info.createdTime),
                    style: theme.textTheme.bodyLarge,
                  ),
                  const SizedBox(height: 2),
                  if (info.description.isNotEmpty) ...[
                    Text(
                      info.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 2),
                  ],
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

class _ButtonSpinner extends StatelessWidget {
  const _ButtonSpinner();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 18,
      height: 18,
      child: CircularProgressIndicator(strokeWidth: 2.2),
    );
  }
}
