import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../core/app_theme.dart';
import '../providers/attendance_requests_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/dashboard_provider.dart';
import '../widgets/common_widgets.dart';
import 'attendance_requests_screen.dart';
import 'reports_screen.dart';

class DashboardScreen extends StatefulWidget {
  final void Function(int tabIndex) onNavigateTab;

  const DashboardScreen({super.key, required this.onNavigateTab});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<DashboardProvider>().loadSummary();
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<DashboardProvider>();
    final auth = context.watch<AuthProvider>();
    final instituteName = auth.instituteName;
    final instituteCode = auth.instituteCode;
    final livePendingCount = context.watch<AttendanceRequestsProvider>().pendingCount;
    final summary = provider.summary;
    final pendingCount =
        auth.isFirebaseMode ? livePendingCount : (summary?.pendingRequestsCount ?? 0);
    final todayFormatted = DateFormat('EEEE, d MMM yyyy').format(DateTime.now());

    return ResponsiveCenter(
      child: RefreshIndicator(
        onRefresh: provider.loadSummary,
        child: LayoutBuilder(
          builder: (ctx, constraints) {
            final isWide = constraints.maxWidth >= 760;
            final statCols = isWide ? 4 : 2;
            final actionCols = isWide ? 4 : 2;

            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  color: AppColors.primaryBlue.withValues(alpha: 0.08),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(color: AppColors.primaryBlue.withValues(alpha: 0.25)),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => showEditInstituteDialog(context),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.asset(
                              'assets/images/app_logo.png',
                              width: 40,
                              height: 40,
                              fit: BoxFit.cover,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  instituteName.isNotEmpty
                                      ? instituteName
                                      : 'Add Your Coaching / Institution Name',
                                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                        fontWeight: FontWeight.w800,
                                        color: instituteName.isNotEmpty
                                            ? null
                                            : AppColors.primaryBlue,
                                      ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  instituteName.isNotEmpty
                                      ? (instituteCode.isNotEmpty
                                          ? 'Institute Code: $instituteCode'
                                          : 'Coaching Institute')
                                      : 'Tap to set your coaching name',
                                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                                      ),
                                ),
                              ],
                            ),
                          ),
                          if (instituteCode.isNotEmpty)
                            IconButton(
                              tooltip: 'Copy Institute Code',
                              icon: const Icon(Icons.copy_rounded, color: AppColors.primaryBlue, size: 20),
                              onPressed: () async {
                                await Clipboard.setData(ClipboardData(text: instituteCode));
                                if (context.mounted) {
                                  showSuccessSnackBar(context, 'Institute Code copied: $instituteCode');
                                }
                              },
                            ),
                          IconButton(
                            tooltip: 'Edit Institution Name',
                            icon: const Icon(Icons.edit_outlined, color: AppColors.primaryBlue),
                            onPressed: () => showEditInstituteDialog(context),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (pendingCount > 0) ...[
                  const SizedBox(height: 12),
                  Card(
                    color: AppColors.lateOrange.withValues(alpha: 0.14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(color: AppColors.lateOrange.withValues(alpha: 0.55)),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const AttendanceRequestsScreen()),
                        );
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            const Icon(Icons.notifications_active_rounded,
                                color: AppColors.lateOrange, size: 26),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                '$pendingCount pending student attendance request${pendingCount == 1 ? '' : 's'} · Tap to approve',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.lateOrange,
                                ),
                              ),
                            ),
                            const Icon(Icons.chevron_right_rounded, color: AppColors.lateOrange),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            todayFormatted,
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Coaching Overview',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                                ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Refresh',
                      onPressed: provider.loadSummary,
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                if (provider.error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Card(
                      color: AppColors.absentRed.withValues(alpha: 0.1),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            const Icon(Icons.error_outline, color: AppColors.absentRed),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                provider.error!,
                                style: const TextStyle(
                                  color: AppColors.absentRed,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                if (summary?.todayHoliday != null) ...[
                  Card(
                    color: AppColors.holidayAmber.withValues(alpha: 0.14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(color: AppColors.holidayAmber.withValues(alpha: 0.5)),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          const Icon(Icons.celebration_rounded, color: AppColors.holidayAmber, size: 28),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Today is a ${summary!.todayHoliday!.type.toUpperCase()}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.holidayAmber,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  summary.todayHoliday!.title,
                                  style: const TextStyle(fontWeight: FontWeight.w600),
                                ),
                                if (summary.todayHoliday!.description != null)
                                  Text(
                                    summary.todayHoliday!.description!,
                                    style: Theme.of(context).textTheme.bodySmall,
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                ],

                if (provider.isLoading && summary == null)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 48),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (summary != null) ...[
                  GridView.builder(
                    itemCount: 4,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: statCols,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      mainAxisExtent: 120,
                    ),
                    itemBuilder: (_, idx) {
                      final cards = [
                        _StatCard(
                          label: 'Total Students',
                          value: '${summary.totalStudents}',
                          icon: Icons.groups_rounded,
                          color: AppColors.primaryBlue,
                        ),
                        _StatCard(
                          label: 'Present Today',
                          value: '${summary.presentToday}',
                          subtitle: summary.lateToday > 0 ? '+${summary.lateToday} late' : null,
                          icon: Icons.check_circle_rounded,
                          color: AppColors.presentGreen,
                        ),
                        _StatCard(
                          label: 'Absent Today',
                          value: '${summary.absentToday}',
                          icon: Icons.cancel_rounded,
                          color: AppColors.absentRed,
                        ),
                        _StatCard(
                          label: 'Unpaid Fees',
                          value: '${summary.unpaidFeeCount}',
                          subtitle: '${summary.paidFeeCount} paid this month',
                          icon: Icons.payments_rounded,
                          color: AppColors.lateOrange,
                        ),
                      ];
                      return cards[idx];
                    },
                  ),
                  const SizedBox(height: 22),
                ],

                Text(
                  'Quick Actions',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
                GridView.builder(
                  itemCount: 4,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: actionCols,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    mainAxisExtent: 76,
                  ),
                  itemBuilder: (_, idx) {
                    final actions = [
                      _QuickActionButton(
                        label: 'Mark Attendance',
                        icon: Icons.fact_check_rounded,
                        color: AppColors.primaryBlue,
                        onTap: () => widget.onNavigateTab(1),
                      ),
                      _QuickActionButton(
                        label: 'Manage Fees',
                        icon: Icons.currency_rupee_rounded,
                        color: AppColors.presentGreen,
                        onTap: () => widget.onNavigateTab(2),
                      ),
                      _QuickActionButton(
                        label: 'Students',
                        icon: Icons.person_add_alt_1_rounded,
                        color: AppColors.lateOrange,
                        onTap: () => widget.onNavigateTab(3),
                      ),
                      _QuickActionButton(
                        label: 'Holidays',
                        icon: Icons.calendar_month_rounded,
                        color: AppColors.holidayAmber,
                        onTap: () => widget.onNavigateTab(4),
                      ),
                    ];
                    return actions[idx];
                  },
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const ReportsScreen()),
                    );
                  },
                  icon: const Icon(Icons.summarize_outlined),
                  label: const Text('View Monthly Attendance & Fee Reports'),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final String? subtitle;
  final IconData icon;
  final Color color;

  const _StatCard({
    required this.label,
    required this.value,
    this.subtitle,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Icon(icon, color: color, size: 22),
              ],
            ),
            Text(
              value,
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
            ),
            Text(
              subtitle ?? ' ',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickActionButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _QuickActionButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return FilledButton.tonal(
      style: FilledButton.styleFrom(
        backgroundColor: color.withValues(alpha: 0.11),
        foregroundColor: color,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: color.withValues(alpha: 0.28)),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      ),
      onPressed: onTap,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 22),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
