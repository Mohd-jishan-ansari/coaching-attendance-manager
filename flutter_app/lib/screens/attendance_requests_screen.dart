import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../core/app_theme.dart';
import '../models/models.dart';
import '../providers/attendance_requests_provider.dart';
import '../providers/dashboard_provider.dart';
import '../widgets/common_widgets.dart';

class AttendanceRequestsScreen extends StatefulWidget {
  const AttendanceRequestsScreen({super.key});

  @override
  State<AttendanceRequestsScreen> createState() => _AttendanceRequestsScreenState();
}

class _AttendanceRequestsScreenState extends State<AttendanceRequestsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AttendanceRequestsProvider>().loadRequests(status: 'pending');
    });
  }

  Future<void> _approve(AttendanceRequestModel req, {String? override}) async {
    try {
      await context.read<AttendanceRequestsProvider>().approveRequest(req, statusOverride: override);
      if (!mounted) return;
      context.read<DashboardProvider>().loadSummary();
      showSuccessSnackBar(
        context,
        'Confirmed ${req.studentName} as ${(override ?? req.requestedStatus).toUpperCase()}',
      );
    } catch (e) {
      if (mounted) showErrorSnackBar(context, e.toString());
    }
  }

  Future<void> _reject(AttendanceRequestModel req) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Reject Request',
      message:
          'Reject ${req.studentName}\'s ${req.requestedStatus.toUpperCase()} request for ${req.date}?\n\nNothing will be added to confirmed attendance.',
      confirmLabel: 'Reject',
      confirmColor: AppColors.absentRed,
    );
    if (!ok || !mounted) return;
    try {
      await context.read<AttendanceRequestsProvider>().rejectRequest(req);
      if (!mounted) return;
      context.read<DashboardProvider>().loadSummary();
      showSuccessSnackBar(context, 'Request rejected');
    } catch (e) {
      if (mounted) showErrorSnackBar(context, e.toString());
    }
  }

  Future<void> _approveAll() async {
    final prov = context.read<AttendanceRequestsProvider>();
    final count = prov.pendingCount;
    if (count == 0) return;
    final ok = await showConfirmDialog(
      context,
      title: 'Approve All Requests',
      message: 'Confirm all $count pending attendance request(s) and save them into attendance?',
      confirmLabel: 'Approve All',
      confirmColor: AppColors.presentGreen,
    );
    if (!ok || !mounted) return;
    try {
      await prov.approveAllPending();
      if (!mounted) return;
      context.read<DashboardProvider>().loadSummary();
      showSuccessSnackBar(context, 'Approved $count attendance requests');
    } catch (e) {
      if (mounted) showErrorSnackBar(context, e.toString());
    }
  }

  String _formatTime(String iso) {
    final dt = DateTime.tryParse(iso);
    if (dt == null) return '';
    return DateFormat('dd MMM, hh:mm a').format(dt.toLocal());
  }

  Color _chipColor(String status) {
    if (status == 'approved' || status == 'present') return AppColors.presentGreen;
    if (status == 'rejected' || status == 'absent') return AppColors.absentRed;
    return AppColors.lateOrange;
  }

  @override
  Widget build(BuildContext context) {
    final prov = context.watch<AttendanceRequestsProvider>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Attendance Requests'),
        actions: [
          if (prov.statusFilter == 'pending' && prov.pendingCount > 1)
            TextButton.icon(
              onPressed: _approveAll,
              icon: const Icon(Icons.done_all_rounded, color: AppColors.presentGreen),
              label: const Text('Approve All'),
            ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => prov.loadRequests(),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: ResponsiveCenter(
        maxWidth: 860,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: [
                  for (final f in [
                    ('pending', 'Pending (${prov.pendingCount})'),
                    ('approved', 'Approved'),
                    ('rejected', 'Rejected'),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(f.$2),
                        selected: prov.statusFilter == f.$1,
                        onSelected: (_) => prov.loadRequests(status: f.$1),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () => prov.loadRequests(),
                child: prov.isLoading && prov.requests.isEmpty
                    ? const Center(child: CircularProgressIndicator())
                    : prov.requests.isEmpty
                        ? EmptyStateView(
                            icon: Icons.mark_email_read_outlined,
                            title: prov.statusFilter == 'pending'
                                ? 'No pending requests'
                                : 'No ${prov.statusFilter} requests',
                            subtitle: prov.statusFilter == 'pending'
                                ? 'When students request attendance from their phone, they appear here live.'
                                : 'Reviewed student requests will appear here.',
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                            itemCount: prov.requests.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 10),
                            itemBuilder: (ctx, idx) {
                              final r = prov.requests[idx];
                              return Card(
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  r.studentName,
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.w700,
                                                    fontSize: 16,
                                                  ),
                                                ),
                                                Text(
                                                  '${r.batchName} · ${r.date}${r.requestedAt.isNotEmpty ? ' · ${_formatTime(r.requestedAt)}' : ''}',
                                                  style: Theme.of(context).textTheme.bodySmall,
                                                ),
                                              ],
                                            ),
                                          ),
                                          StatusChip(
                                            label: r.isPending
                                                ? 'REQ: ${r.requestedStatus.toUpperCase()}'
                                                : r.isApproved
                                                    ? 'CONFIRMED: ${(r.confirmedStatus ?? r.requestedStatus).toUpperCase()}'
                                                    : 'REJECTED',
                                            color: _chipColor(r.isPending
                                                ? r.requestedStatus
                                                : r.isApproved
                                                    ? (r.confirmedStatus ?? r.requestedStatus)
                                                    : 'rejected'),
                                          ),
                                        ],
                                      ),
                                      if (r.note != null && r.note!.isNotEmpty) ...[
                                        const SizedBox(height: 8),
                                        Container(
                                          width: double.infinity,
                                          padding: const EdgeInsets.all(10),
                                          decoration: BoxDecoration(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .surfaceContainerHighest
                                                .withValues(alpha: 0.45),
                                            borderRadius: BorderRadius.circular(8),
                                          ),
                                          child: Text(
                                            'Note: ${r.note}',
                                            style: Theme.of(context).textTheme.bodySmall,
                                          ),
                                        ),
                                      ],
                                      if (r.isPending) ...[
                                        const SizedBox(height: 12),
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 8,
                                          children: [
                                            FilledButton.icon(
                                              style: FilledButton.styleFrom(
                                                backgroundColor: AppColors.presentGreen,
                                              ),
                                              onPressed: () => _approve(r),
                                              icon: const Icon(Icons.check_rounded, size: 18),
                                              label: Text('Approve (${r.requestedStatus.toUpperCase()})'),
                                            ),
                                            if (r.requestedStatus == 'present')
                                              OutlinedButton.icon(
                                                style: OutlinedButton.styleFrom(
                                                  foregroundColor: AppColors.lateOrange,
                                                ),
                                                onPressed: () => _approve(r, override: 'late'),
                                                icon: const Icon(Icons.schedule_rounded, size: 18),
                                                label: const Text('Mark Late'),
                                              ),
                                            OutlinedButton.icon(
                                              style: OutlinedButton.styleFrom(
                                                foregroundColor: AppColors.absentRed,
                                              ),
                                              onPressed: () => _reject(r),
                                              icon: const Icon(Icons.close_rounded, size: 18),
                                              label: const Text('Reject'),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
