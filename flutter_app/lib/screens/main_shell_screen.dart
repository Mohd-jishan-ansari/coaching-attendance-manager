import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/attendance_provider.dart';
import '../providers/attendance_requests_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/dashboard_provider.dart';
import '../providers/fees_provider.dart';
import '../providers/holidays_provider.dart';
import '../providers/students_provider.dart';
import '../widgets/ad_banner_widget.dart';
import '../widgets/common_widgets.dart';
import 'attendance_requests_screen.dart';
import 'attendance_screen.dart';
import 'backup_restore_screen.dart';
import 'dashboard_screen.dart';
import 'fees_screen.dart';
import 'holidays_screen.dart';
import 'reports_screen.dart';
import 'students_screen.dart';

class MainShellScreen extends StatefulWidget {
  const MainShellScreen({super.key});

  @override
  State<MainShellScreen> createState() => _MainShellScreenState();
}

class _MainShellScreenState extends State<MainShellScreen> {
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final auth = context.read<AuthProvider>();
      if (auth.isFirebaseMode) {
        final reqProv = context.read<AttendanceRequestsProvider>();
        reqProv.onNewPendingRequest = (req) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'New attendance request from ${req.studentName} (${req.requestedStatus.toUpperCase()})',
              ),
              behavior: SnackBarBehavior.floating,
              action: SnackBarAction(
                label: 'VIEW',
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const AttendanceRequestsScreen()),
                  );
                },
              ),
            ),
          );
        };
        reqProv.startListening();
      }
    });
  }

  void _openRequestsScreen() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const AttendanceRequestsScreen()),
    );
  }

  Future<void> _showInstituteCodeDialog() async {
    final auth = context.read<AuthProvider>();
    final code = auth.instituteCode;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Institute Code for Students'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Share this code with your students so they can sign in on the Student tab and send attendance requests:',
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
              decoration: BoxDecoration(
                color: Theme.of(ctx).colorScheme.primaryContainer.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(12),
              ),
              child: SelectableText(
                code.isNotEmpty ? code : 'Not assigned',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: 4),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Close')),
          if (code.isNotEmpty)
            FilledButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: code));
                if (ctx.mounted) Navigator.of(ctx).pop();
                if (mounted) showSuccessSnackBar(context, 'Institute Code copied: $code');
              },
              icon: const Icon(Icons.copy_rounded, size: 18),
              label: const Text('Copy Code'),
            ),
        ],
      ),
    );
  }

  Future<void> _migrateLocalPhoneData() async {
    final ok = await showConfirmDialog(
      context,
      title: 'Import Old Phone Data to Cloud',
      message:
          'This will copy your old offline batches, students, attendance, fees, and holidays from this phone into your Firebase cloud account.\n\nYour old local data will NOT be deleted.',
      confirmLabel: 'Import Now',
      confirmColor: Theme.of(context).colorScheme.primary,
    );
    if (!ok || !mounted) return;
    try {
      final stats = await context.read<AuthProvider>().migrateLocalSqliteToCloud();
      if (!mounted) return;
      context.read<DashboardProvider>().loadSummary();
      context.read<StudentsProvider>().loadStudents();
      context.read<FeesProvider>().loadFees();
      context.read<HolidaysProvider>().loadHolidays();
      showSuccessSnackBar(
        context,
        'Imported ${stats.batches} batches, ${stats.students} students, ${stats.attendance} attendance logs!',
      );
    } catch (e) {
      if (mounted) showErrorSnackBar(context, e.toString());
    }
  }

  void _switchTab(int index) {
    setState(() => _selectedIndex = index);

    if (index == 0) {
      context.read<DashboardProvider>().loadSummary();
    } else if (index == 1) {
      final studentsProv = context.read<StudentsProvider>();
      final attProv = context.read<AttendanceProvider>();
      studentsProv.loadBatches().then((_) {
        if (!mounted) return;
        if (attProv.selectedBatchId == null && studentsProv.batches.isNotEmpty) {
          attProv.setBatch(studentsProv.batches.first.id);
        } else {
          attProv.loadBatchAttendance();
        }
      });
    } else if (index == 2) {
      context.read<StudentsProvider>().loadBatches();
      context.read<FeesProvider>().loadFees();
    } else if (index == 3) {
      context.read<StudentsProvider>().loadStudents();
    } else if (index == 4) {
      context.read<HolidaysProvider>().loadHolidays();
    }
  }

  Future<void> _confirmLogout() async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Sign Out',
      message: 'Are you sure you want to sign out of the admin app?',
      confirmLabel: 'Sign Out',
    );
    if (confirmed && mounted) {
      context.read<AttendanceRequestsProvider>().stopListening();
      await context.read<AuthProvider>().logout();
    }
  }

  void _openChangePasswordDialog() {
    final formKey = GlobalKey<FormState>();
    final curCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Change Admin Password'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: curCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Current Password'),
                validator: (v) => v == null || v.isEmpty ? 'Required' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: newCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'New Password (min 6 chars)'),
                validator: (v) => v == null || v.length < 6 ? 'Minimum 6 characters' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: confirmCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Confirm New Password'),
                validator: (v) => v != newCtrl.text ? 'Passwords do not match' : null,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              try {
                await context.read<AuthProvider>().changePassword(
                      currentPassword: curCtrl.text,
                      newPassword: newCtrl.text,
                    );
                if (ctx.mounted) Navigator.of(ctx).pop();
                if (mounted) {
                  showSuccessSnackBar(context, 'Password updated successfully');
                }
              } catch (e) {
                if (mounted) showErrorSnackBar(context, e.toString());
              }
            },
            child: const Text('Update'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final pendingCount = context.watch<AttendanceRequestsProvider>().pendingCount;
    final width = MediaQuery.sizeOf(context).width;
    final useRail = width >= 720;
    final extendRail = width >= 1100;

    final titles = ['Dashboard', 'Attendance', 'Fee Manager', 'Students', 'Holidays'];

    final screens = [
      DashboardScreen(onNavigateTab: _switchTab),
      const AttendanceScreen(),
      const FeesScreen(),
      const StudentsScreen(),
      const HolidaysScreen(),
    ];

    final bodyContent = Column(
      children: [
        Expanded(
          child: IndexedStack(
            index: _selectedIndex,
            children: screens,
          ),
        ),
        const AdBannerWidget(),
      ],
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(
          titles[_selectedIndex],
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          if (auth.isFirebaseMode)
            IconButton(
              tooltip: 'Attendance Requests',
              onPressed: _openRequestsScreen,
              icon: Badge(
                isLabelVisible: pendingCount > 0,
                label: Text('$pendingCount'),
                child: const Icon(Icons.notifications_outlined),
              ),
            ),
          IconButton(
            tooltip: 'Monthly Reports',
            icon: const Icon(Icons.bar_chart_rounded),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const ReportsScreen()),
              );
            },
          ),
          IconButton(
            tooltip: auth.themeMode == ThemeMode.light ? 'Dark Mode' : 'Light Mode',
            icon: Icon(
              auth.themeMode == ThemeMode.light ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
            ),
            onPressed: auth.toggleThemeMode,
          ),
          PopupMenuButton<String>(
            tooltip: 'Admin Options',
            onSelected: (value) {
              if (value == 'institute') showEditInstituteDialog(context);
              if (value == 'code') _showInstituteCodeDialog();
              if (value == 'migrate') _migrateLocalPhoneData();
              if (value == 'backup') {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const BackupRestoreScreen()),
                );
              }
              if (value == 'password') _openChangePasswordDialog();
              if (value == 'logout') _confirmLogout();
            },
            itemBuilder: (ctx) => [
              const PopupMenuItem(
                value: 'institute',
                child: ListTile(
                  leading: Icon(Icons.apartment_outlined),
                  title: Text('Institution Name'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              if (auth.isFirebaseMode)
                const PopupMenuItem(
                  value: 'code',
                  child: ListTile(
                    leading: Icon(Icons.tag_rounded),
                    title: Text('Institute Code'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              if (auth.isFirebaseMode && auth.hasLocalSqliteData && !kIsWeb)
                const PopupMenuItem(
                  value: 'migrate',
                  child: ListTile(
                    leading: Icon(Icons.cloud_upload_outlined),
                    title: Text('Import Old Phone Data'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              if (!kIsWeb)
                const PopupMenuItem(
                  value: 'backup',
                  child: ListTile(
                    leading: Icon(Icons.backup_outlined),
                    title: Text('Backup & Restore'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              const PopupMenuItem(
                value: 'password',
                child: ListTile(
                  leading: Icon(Icons.key_outlined),
                  title: Text('Change Password'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              const PopupMenuItem(
                value: 'logout',
                child: ListTile(
                  leading: Icon(Icons.logout_rounded),
                  title: Text('Sign Out'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
        ],
      ),
      body: useRail
          ? Row(
              children: [
                NavigationRail(
                  selectedIndex: _selectedIndex,
                  onDestinationSelected: _switchTab,
                  extended: extendRail,
                  labelType: extendRail ? NavigationRailLabelType.none : NavigationRailLabelType.all,
                  destinations: const [
                    NavigationRailDestination(
                      icon: Icon(Icons.home_outlined),
                      selectedIcon: Icon(Icons.home_rounded),
                      label: Text('Home'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.fact_check_outlined),
                      selectedIcon: Icon(Icons.fact_check_rounded),
                      label: Text('Attendance'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.currency_rupee_outlined),
                      selectedIcon: Icon(Icons.currency_rupee_rounded),
                      label: Text('Fees'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.people_outline),
                      selectedIcon: Icon(Icons.people_rounded),
                      label: Text('Students'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.event_note_outlined),
                      selectedIcon: Icon(Icons.event_note_rounded),
                      label: Text('Holidays'),
                    ),
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(child: bodyContent),
              ],
            )
          : bodyContent,
      bottomNavigationBar: useRail
          ? null
          : NavigationBar(
              selectedIndex: _selectedIndex,
              onDestinationSelected: _switchTab,
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home_rounded),
                  label: 'Home',
                ),
                NavigationDestination(
                  icon: Icon(Icons.fact_check_outlined),
                  selectedIcon: Icon(Icons.fact_check_rounded),
                  label: 'Attendance',
                ),
                NavigationDestination(
                  icon: Icon(Icons.currency_rupee_outlined),
                  selectedIcon: Icon(Icons.currency_rupee_rounded),
                  label: 'Fees',
                ),
                NavigationDestination(
                  icon: Icon(Icons.people_outline),
                  selectedIcon: Icon(Icons.people_rounded),
                  label: 'Students',
                ),
                NavigationDestination(
                  icon: Icon(Icons.event_note_outlined),
                  selectedIcon: Icon(Icons.event_note_rounded),
                  label: 'Holidays',
                ),
              ],
            ),
    );
  }
}
