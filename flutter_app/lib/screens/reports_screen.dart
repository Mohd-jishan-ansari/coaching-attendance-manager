import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../core/app_theme.dart';
import '../providers/reports_provider.dart';
import '../widgets/common_widgets.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ReportsProvider>().loadReport();
    });
  }

  Future<void> _copyAttendanceCsv(ReportsProvider prov) async {
    final buffer = StringBuffer('Student,Batch,Present,Absent,Late,Total,Percentage\n');
    for (final r in prov.attendanceSummary) {
      buffer.writeln(
        '"${r.studentName}","${r.batchName}",${r.presentDays},${r.absentDays},${r.lateDays},${r.totalDays},${r.percentage}%',
      );
    }
    await Clipboard.setData(ClipboardData(text: buffer.toString()));
    if (mounted) showSuccessSnackBar(context, 'Attendance CSV copied to clipboard');
  }

  Future<void> _copyFeesCsv(ReportsProvider prov) async {
    final buffer = StringBuffer('Student,Batch,Amount,Status,Paid Date,Mode\n');
    for (final f in prov.feeRecords) {
      buffer.writeln(
        '"${f.studentName}","${f.batchName}",${f.amount},${f.status},"${f.paidDate ?? ''}","${f.paymentMode ?? ''}"',
      );
    }
    await Clipboard.setData(ClipboardData(text: buffer.toString()));
    if (mounted) showSuccessSnackBar(context, 'Fee report CSV copied to clipboard');
  }

  @override
  Widget build(BuildContext context) {
    final prov = context.watch<ReportsProvider>();
    final period = DateFormat('MMMM yyyy').format(DateTime(prov.year, prov.month));

    return Scaffold(
      appBar: AppBar(title: const Text('Monthly Reports')),
      body: ResponsiveCenter(
        maxWidth: 960,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.chevron_left_rounded),
                    onPressed: () {
                      final dt = DateTime(prov.year, prov.month - 1);
                      prov.setPeriod(dt.month, dt.year);
                    },
                  ),
                  Expanded(
                    child: Text(
                      period,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.chevron_right_rounded),
                    onPressed: () {
                      final dt = DateTime(prov.year, prov.month + 1);
                      prov.setPeriod(dt.month, dt.year);
                    },
                  ),
                ],
              ),
            ),
            Expanded(
              child: prov.isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Expanded(
                                      child: Text(
                                        'Monthly Fee Summary',
                                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                                      ),
                                    ),
                                    TextButton.icon(
                                      onPressed: () => _copyFeesCsv(prov),
                                      icon: const Icon(Icons.copy_all_outlined, size: 18),
                                      label: const Text('Copy CSV'),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 16,
                                  runSpacing: 8,
                                  children: [
                                    Text(
                                      'Collected (${prov.feeSummary.paidCount}): Rs. ${prov.feeSummary.collectedAmount.toStringAsFixed(0)}',
                                      style: const TextStyle(
                                        color: AppColors.presentGreen,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      'Pending (${prov.feeSummary.unpaidCount}): Rs. ${prov.feeSummary.pendingAmount.toStringAsFixed(0)}',
                                      style: const TextStyle(
                                        color: AppColors.absentRed,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Attendance Summary',
                                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                              ),
                            ),
                            TextButton.icon(
                              onPressed: () => _copyAttendanceCsv(prov),
                              icon: const Icon(Icons.copy_all_outlined, size: 18),
                              label: const Text('Copy CSV'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (prov.attendanceSummary.isEmpty)
                          const EmptyStateView(
                            icon: Icons.bar_chart_outlined,
                            title: 'No attendance data',
                            subtitle: 'No active students or attendance logs for this month.',
                          )
                        else
                          ...prov.attendanceSummary.map(
                            (row) => Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Card(
                                child: ListTile(
                                  title: Text(row.studentName,
                                      style: const TextStyle(fontWeight: FontWeight.w700)),
                                  subtitle: Text(
                                    '${row.batchName} · P:${row.presentDays}  A:${row.absentDays}  L:${row.lateDays}',
                                  ),
                                  trailing: StatusChip(
                                    label: '${row.percentage}%',
                                    color: row.percentage >= 75
                                        ? AppColors.presentGreen
                                        : AppColors.lateOrange,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
