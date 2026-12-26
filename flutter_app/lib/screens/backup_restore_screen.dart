import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import '../core/app_theme.dart';
import '../providers/auth_provider.dart';
import '../providers/dashboard_provider.dart';
import '../providers/fees_provider.dart';
import '../providers/holidays_provider.dart';
import '../providers/students_provider.dart';
import '../widgets/common_widgets.dart';

class BackupRestoreScreen extends StatefulWidget {
  const BackupRestoreScreen({super.key});

  @override
  State<BackupRestoreScreen> createState() => _BackupRestoreScreenState();
}

class _BackupRestoreScreenState extends State<BackupRestoreScreen> {
  List<File> _backupFiles = [];
  bool _loading = true;
  bool _busy = false;
  String? _backupDirPath;

  @override
  void initState() {
    super.initState();
    _loadBackups();
  }

  Future<Directory> _getBackupDir() async {
    Directory? baseDir;
    try {
      baseDir = await getExternalStorageDirectory();
    } catch (_) {
      baseDir = null;
    }
    baseDir ??= await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(baseDir.path, 'CoachingBackups'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<void> _loadBackups() async {
    setState(() => _loading = true);
    try {
      final dir = await _getBackupDir();
      final files = dir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.json'))
          .toList()
        ..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
      if (mounted) {
        setState(() {
          _backupDirPath = dir.path;
          _backupFiles = files;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        showErrorSnackBar(context, e.toString());
      }
    }
  }

  Future<void> _createBackupFile() async {
    setState(() => _busy = true);
    try {
      final jsonStr = await context.read<AuthProvider>().exportBackupJson();
      final dir = await _getBackupDir();
      final stamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
      final file = File(p.join(dir.path, 'CoachingBackup_$stamp.json'));
      await file.writeAsString(jsonStr, flush: true);

      // Also attempt saving a copy to Android Downloads if accessible
      try {
        final dlDir = Directory('/storage/emulated/0/Download');
        if (await dlDir.exists()) {
          final dlFile = File(p.join(dlDir.path, 'CoachingBackup_$stamp.json'));
          await dlFile.writeAsString(jsonStr, flush: true);
        }
      } catch (_) {}

      await _loadBackups();
      if (mounted) {
        showSuccessSnackBar(context, 'Backup saved: CoachingBackup_$stamp.json');
      }
    } catch (e) {
      if (mounted) showErrorSnackBar(context, e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copyBackupJson() async {
    setState(() => _busy = true);
    try {
      final jsonStr = await context.read<AuthProvider>().exportBackupJson();
      await Clipboard.setData(ClipboardData(text: jsonStr));
      if (mounted) {
        showSuccessSnackBar(
          context,
          'Backup copied! Paste & save it in WhatsApp, Notes, or Email.',
        );
      }
    } catch (e) {
      if (mounted) showErrorSnackBar(context, e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restoreFromJson(String jsonStr, String sourceLabel) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Restore Backup',
      message:
          'Restore from "$sourceLabel"?\n\nThis will replace current batches, students, attendance, fees, and holidays on this phone with the backup data.',
      confirmLabel: 'Restore Now',
      confirmColor: AppColors.primaryBlue,
    );
    if (!confirmed || !mounted) return;

    setState(() => _busy = true);
    try {
      final stats = await context.read<AuthProvider>().restoreBackupJson(jsonStr);
      if (!mounted) return;
      context.read<DashboardProvider>().loadSummary();
      context.read<StudentsProvider>().loadStudents();
      context.read<FeesProvider>().loadFees();
      context.read<HolidaysProvider>().loadHolidays();
      showSuccessSnackBar(
        context,
        'Restored ${stats.batches} batches, ${stats.students} students, ${stats.attendance} attendance logs',
      );
    } catch (e) {
      if (mounted) showErrorSnackBar(context, e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _openPasteRestoreDialog() {
    final ctrl = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Restore from Backup Text'),
        content: SizedBox(
          width: 440,
          child: TextField(
            controller: ctrl,
            maxLines: 8,
            decoration: const InputDecoration(
              hintText: 'Paste your CoachingBackup JSON text here...',
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              final data = await Clipboard.getData(Clipboard.kTextPlain);
              if (data?.text != null) {
                ctrl.text = data!.text!;
              }
            },
            child: const Text('Paste Clipboard'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final text = ctrl.text.trim();
              if (text.isEmpty) return;
              Navigator.of(ctx).pop();
              _restoreFromJson(text, 'Pasted Backup');
            },
            child: const Text('Restore'),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteBackupFile(File file) async {
    final name = p.basename(file.path);
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete Backup File',
      message: 'Delete "$name"?',
    );
    if (!confirmed) return;
    await file.delete();
    await _loadBackups();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Backup & Restore')),
      body: ResponsiveCenter(
        maxWidth: 860,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              color: AppColors.primaryBlue.withValues(alpha: 0.08),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Keep Your Coaching Data Safe',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Your data is stored permanently on this phone. Before switching phones or uninstalling the app, create a backup file or copy the backup text to WhatsApp/Drive.',
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        FilledButton.icon(
                          onPressed: _busy ? null : _createBackupFile,
                          icon: const Icon(Icons.save_alt_rounded),
                          label: const Text('Save Backup File'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _busy ? null : _copyBackupJson,
                          icon: const Icon(Icons.copy_all_outlined),
                          label: const Text('Copy Backup Text'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _busy ? null : _openPasteRestoreDialog,
                          icon: const Icon(Icons.restore_page_outlined),
                          label: const Text('Paste & Restore'),
                        ),
                      ],
                    ),
                    if (_backupDirPath != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        'Backup folder: $_backupDirPath',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Saved Backup Files (${_backupFiles.length})',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            if (_loading)
              const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
            else if (_backupFiles.isEmpty)
              const EmptyStateView(
                icon: Icons.folder_copy_outlined,
                title: 'No backup files yet',
                subtitle: 'Tap "Save Backup File" above to create your first backup.',
              )
            else
              ..._backupFiles.map((file) {
                final name = p.basename(file.path);
                final stat = file.statSync();
                final kb = (stat.size / 1024).toStringAsFixed(1);
                final dt = DateFormat('dd MMM yyyy, hh:mm a').format(stat.modified);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Card(
                    child: ListTile(
                      leading: const Icon(Icons.description_outlined, color: AppColors.primaryBlue),
                      title: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text('$dt · $kb KB'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextButton(
                            onPressed: _busy
                                ? null
                                : () async {
                                    final text = await file.readAsString();
                                    if (mounted) {
                                      await _restoreFromJson(text, name);
                                    }
                                  },
                            child: const Text('Restore'),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline, color: AppColors.absentRed),
                            onPressed: _busy ? null : () => _deleteBackupFile(file),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}
